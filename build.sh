#!/bin/sh
# Builds build/Latch.app: Rust core (static lib) + Swift shell, ad-hoc signed.
# ./build.sh test   runs every check without building the app. ./build.sh e2e moves a real test window.
set -e
cd "$(dirname "$0")"
APP=build/Latch.app
cargo test -q --manifest-path core/Cargo.toml
MACOSX_DEPLOYMENT_TARGET=13.0 cargo build --release --manifest-path core/Cargo.toml

# The C bridge is exactly the functions in core/bridge.txt. The header and the library must both match it,
# so adding a function is a decision (edit all three), never an accident.
allowed=$(sort -u core/bridge.txt)
declared=$(grep -oE 'latch_[a-z_]+\(' core/latch.h | tr -d '(' | sort -u)
exported=$(grep -oE 'pub (unsafe )?extern "C" fn latch_[a-z_]+' core/src/lib.rs | grep -oE 'latch_[a-z_]+$' | sort -u)
if [ "$declared" != "$allowed" ] || [ "$exported" != "$allowed" ]; then
  echo "C bridge changed. core/bridge.txt, core/latch.h and the library must list the same functions:"
  echo "--- bridge.txt"; echo "$allowed"; echo "--- latch.h"; echo "$declared"; echo "--- lib.rs"; echo "$exported"
  exit 1
fi

# Swift helpers (coordinates, shortcut text, links, run location).
mkdir -p build
swiftc -O -target arm64-apple-macos13.0 -import-objc-header core/latch.h -Lcore/target/release -llatch_core \
  app/Helpers.swift tests/swift/main.swift -o build/swifttests
build/swifttests
if [ "$1" = test ]; then echo "All checks passed."; exit 0; fi
# ./build.sh e2e   moves a throwaway test window with Latch's own code (needs Accessibility for this terminal).
if [ "$1" = e2e ]; then
  swiftc -O -target arm64-apple-macos13.0 tests/e2e/window/main.swift -o build/e2e-window
  swiftc -O -target arm64-apple-macos13.0 -import-objc-header core/latch.h -Lcore/target/release -llatch_core \
    app/Helpers.swift app/Windows.swift app/Toast.swift tests/e2e/main.swift -o build/e2e
  build/e2e-window >/dev/null 2>&1 & WIN=$!
  sleep 2
  status=0; build/e2e $WIN || status=$?
  kill $WIN 2>/dev/null
  exit $status
fi

mkdir -p $APP/Contents/MacOS $APP/Contents/Resources build/icon.iconset
cp Info.plist $APP/Contents/

# Icons from SVG
for s in 16 32 128 256 512; do
  swift assets/svg2png.swift assets/icon.svg build/icon.iconset/icon_${s}x${s}.png $s
  swift assets/svg2png.swift assets/icon.svg build/icon.iconset/icon_${s}x${s}@2x.png $((s*2))
done
iconutil -c icns build/icon.iconset -o $APP/Contents/Resources/AppIcon.icns
cp assets/menubar.svg $APP/Contents/Resources/

swiftc -O -target arm64-apple-macos13.0 -import-objc-header core/latch.h \
  -Lcore/target/release -llatch_core -Xlinker -dead_strip \
  app/*.swift -o $APP/Contents/MacOS/Latch
# Latch makes no network connections: it must not link or call into any networking API.
if otool -L $APP/Contents/MacOS/Latch | grep -Eiq 'CFNetwork|Network\.framework|NetworkExtension' \
   || nm -u $APP/Contents/MacOS/Latch | grep -Eq '_(socket|connect|getaddrinfo)$'; then
  echo "Latch links a networking API. It is meant to stay offline."; exit 1
fi
# Stable requirement (bundle id, not cdhash) so the Accessibility grant survives rebuilds.
codesign --force --sign - -r '=designated => identifier "io.github.aakashpadhiyar.latch"' $APP
echo "Built $APP"
# ./build.sh install → copy to /Applications (stable path for the login item)
if [ "$1" = install ]; then
  pkill -x Latch || true
  rm -rf $HOME/Applications/Latch.app && mkdir -p $HOME/Applications && mv $APP $HOME/Applications/ && echo "Installed $HOME/Applications/Latch.app (single copy)"
fi
