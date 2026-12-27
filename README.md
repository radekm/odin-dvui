# Odin DVUI

An immediate mode GUI library for desktop applications and tools written in Odin. It is a port of
[DVUI](https://github.com/david-vanderson/dvui) that uses SDL3. The port is at its beginning, so far there
are only boxes, labels, texts with selection, entries for text, numbers and colors, icons, images, links, buttons,
checkboxes, radio buttons, sliders, progress bars, scroll areas, grids, plots, tabs, docking, reorderable lists, trees,
floating widgets, floating windows, more windows of the operating system, menus, dropdowns, combo boxes, popups,
tooltips, dialogs, native file dialogs, toasts, drag and drop and animations.

Documentation:

- Building: [English](docs/en/building.md), [Czech](docs/cs/building.md).
- Widgets and layout: [English](docs/en/widgets.md), [Czech](docs/cs/widgets.md).
- Input and controls: [English](docs/en/input.md), [Czech](docs/cs/input.md).
- Scrolling: [English](docs/en/scrolling.md), [Czech](docs/cs/scrolling.md).
- Grids: [English](docs/en/grids.md), [Czech](docs/cs/grids.md).
- Plots: [English](docs/en/plots.md), [Czech](docs/cs/plots.md).
- Docking: [English](docs/en/docking.md), [Czech](docs/cs/docking.md).
- Subwindows: [English](docs/en/subwindows.md), [Czech](docs/cs/subwindows.md).
- Windows of the operating system: [English](docs/en/os-windows.md), [Czech](docs/cs/os-windows.md).
- GUI over other content: [English](docs/en/overlay.md), [Czech](docs/cs/overlay.md).
- Menus: [English](docs/en/menus.md), [Czech](docs/cs/menus.md).
- Dropdowns and popups: [English](docs/en/dropdowns.md), [Czech](docs/cs/dropdowns.md).
- Tooltips: [English](docs/en/tooltips.md), [Czech](docs/cs/tooltips.md).
- Dialogs, file dialogs and toasts: [English](docs/en/dialogs.md), [Czech](docs/cs/dialogs.md).
- Icons: [English](docs/en/icons.md), [Czech](docs/cs/icons.md).
- Images and ninepatches: [English](docs/en/images.md), [Czech](docs/cs/images.md).
- Animations and timers: [English](docs/en/animations.md), [Czech](docs/cs/animations.md).
- Geometry and colors: [English](docs/en/geometry-and-colors.md), [Czech](docs/cs/geometry-and-colors.md).
- Rendering: [English](docs/en/rendering.md), [Czech](docs/cs/rendering.md).
- Text and fonts: [English](docs/en/text.md), [Czech](docs/cs/text.md).
- Debugging: [English](docs/en/debugging.md), [Czech](docs/cs/debugging.md).
- Differences from DVUI: [English](docs/en/differences-from-dvui.md), [Czech](docs/cs/differences-from-dvui.md).

## Licenses

- Odin DVUI: zlib, see [LICENSE](LICENSE).
- DVUI, which this project is derived from: MIT, see [LICENSE-DVUI](LICENSE-DVUI).
- Filling of shapes in `dvui/path_fill.odin`, derived from svg2tvg and [Skia](https://skia.org): MIT and BSD 3-Clause,
  see the beginning of the file. Programs distributed as binaries must include the notice too.
- Reading of icons in `dvui/tvg.odin`, derived from svg2tvg: MIT, see the beginning of the file.
- HSLuv conversion in `dvui/hsluv.odin`: MIT, see the beginning of the file.
- Triangles for paths in `dvui/path_triangles.odin`, derived from
  [svg2tvg](https://github.com/nat3Github/zig-lib-svg2tvg): MIT, see the beginning of the file.
- `dvui/font_cache` from [Karl2D](https://github.com/karl-zylinski/karl2d): zlib, see
  [dvui/font_cache/LICENSE](dvui/font_cache/LICENSE). It contains code from
  [Fontstash](https://github.com/memononen/fontstash), which is also under zlib.
- `dvui/opentype` from Karl2D, derived from stb_truetype: MIT, see [dvui/opentype/LICENSE](dvui/opentype/LICENSE).
- `dvui/images/raised.png` and `dvui/images/sunken.png` of the theme Windows 98 from DVUI: MIT, see
  [LICENSE-DVUI](LICENSE-DVUI). The theme is inspired by [98.css](https://github.com/jdan/98.css), but does not contain
  its code or images.
- Roboto and Roboto Mono in `dvui/fonts/`: SIL Open Font License 1.1, see
  [dvui/fonts/Roboto-OFL.txt](dvui/fonts/Roboto-OFL.txt) and
  [dvui/fonts/RobotoMono-OFL.txt](dvui/fonts/RobotoMono-OFL.txt).
