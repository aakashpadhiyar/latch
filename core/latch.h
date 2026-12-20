// C ABI of latch_core (Rust). Top-left-origin coordinates.
#include <stdbool.h>
#include <stdint.h>

typedef struct { double x, y, w, h; } LRect;
typedef struct { const char *name; uint32_t kind; uint32_t key; uint32_t mods; } LCommand;

enum { LATCH_GRID = 0, LATCH_DIVIDER = 1, LATCH_NEXT_DISPLAY = 2, LATCH_PREV_DISPLAY = 3, LATCH_CENTER = 4, LATCH_RESTORE = 5 };

uint32_t latch_axis(LRect screen);
uint32_t latch_count(uint32_t axis);
LCommand latch_command(uint32_t axis, uint32_t i);
bool latch_target_cells(uint32_t axis, uint32_t i, uint32_t *out);
bool latch_act_cells(uint32_t axis, uint32_t i, uint32_t j, uint32_t *out);
LRect latch_frame(uint32_t axis, uint32_t i, LRect visible);
int32_t latch_hit_test(uint32_t axis, LRect screen, double px, double py);
LRect latch_center(LRect win, LRect visible);
LRect latch_map(LRect win, LRect from, LRect to);
LRect latch_fit(LRect target, double w, double h, LRect visible);
