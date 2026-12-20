#!/bin/sh
# Builds build/Latch.app: Rust core (static lib) + Swift shell, ad-hoc signed.
set -e
cd "$(dirname "$0")"
APP=build/Latch.app
cargo test -q --manifest-path core/Cargo.toml
MACOSX_DEPLOYMENT_TARGET=13.0 cargo build --release --manifest-path core/Cargo.toml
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
# Stable requirement (bundle id, not cdhash) so the Accessibility grant survives rebuilds.
codesign --force --sign - -r '=designated => identifier "io.github.aakashpadhiyar.latch"' $APP
echo "Built $APP"
# ./build.sh install → copy to /Applications (stable path for the login item)
if [ "$1" = install ]; then
  pkill -x Latch || true
  rm -rf $HOME/Applications/Latch.app && mkdir -p $HOME/Applications && mv $APP $HOME/Applications/ && echo "Installed $HOME/Applications/Latch.app (single copy)"
fi
