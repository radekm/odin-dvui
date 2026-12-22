# Differences from DVUI

Compared with DVUI `f5e47b2`. Features which have not been ported yet are not listed.

## Behavior

| Area | DVUI | Odin DVUI |
|---|---|---|
| Short hex colors | `fff` is `f0f0f0` | `fff` is `ffffff` as in CSS |
| Invalid hex color | `fromHex` logs an error and returns magenta, `tryFromHex` returns an error | `color_from_hex` returns `MAGENTA` and `false`, nothing is logged |
| HSV with a negative hue | Hue between -60 and 0 gives a wrong color | Any hue out of range gives `MAGENTA` |
| Translucent strokes that cross themselves | Color is applied once | Color is applied twice where they overlap |
| Shapes further than 32768 pixels from the origin | Not drawn | Drawn |
| Bézier curves in strokes | More lines where the curve bends more | Lines are distributed evenly |

## API

| Area | DVUI | Odin DVUI |
|---|---|---|
| Points and colors | Structures with methods | Arrays with operators and `core:math/linalg` |
| Default color | `Color{}` is opaque white | `Color{}` is transparent |
| Units of corners | Logical, natural and physical | Logical and physical |
| Moving a rect | `offset`, `offsetNeg`, `offsetPoint`, `offsetNegPoint` | `rect_offset` with a point |
| Same corners | `CornerRect.all`, `round`, `chamfer` | `corner_rect_all` with a style |
| Backend | Chosen at compile time | `Backend` struct with procedures |
| Vertex indices | `u16` or `u32` depending on a build option | `u32` |
| Current window | One for the whole program | Separate for each thread |
| Texture formats | RGBA, YUV and others | Only RGBA |
| Destroying a texture | Immediately or with `destroyLater` | `texture_destroy` always waits for the end of the frame |
| Settings of drawing procedures | Structs | Parameters with default values |
