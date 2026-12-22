# Odin DVUI

An immediate mode GUI library for desktop applications and tools written in Odin. It is a port of
[DVUI](https://github.com/david-vanderson/dvui) that uses SDL3. The port has just started and there are no widgets yet.

Documentation:

- Building: [English](docs/en/building.md), [Czech](docs/cs/building.md).
- Geometry and colors: [English](docs/en/geometry-and-colors.md), [Czech](docs/cs/geometry-and-colors.md).
- Rendering: [English](docs/en/rendering.md), [Czech](docs/cs/rendering.md).
- Differences from DVUI: [English](docs/en/differences-from-dvui.md), [Czech](docs/cs/differences-from-dvui.md).

## Licenses

- Odin DVUI: zlib, see [LICENSE](LICENSE).
- DVUI, which this project is derived from: MIT, see [LICENSE-DVUI](LICENSE-DVUI).
- HSLuv conversion in `dvui/hsluv.odin`: MIT, see the beginning of the file.
- Triangles for paths in `dvui/path_triangles.odin`, derived from
  [svg2tvg](https://github.com/nat3Github/zig-lib-svg2tvg): MIT, see the beginning of the file.
- Roboto and Roboto Mono in `dvui/fonts/`: SIL Open Font License 1.1, see
  [dvui/fonts/Roboto-OFL.txt](dvui/fonts/Roboto-OFL.txt) and
  [dvui/fonts/RobotoMono-OFL.txt](dvui/fonts/RobotoMono-OFL.txt).
