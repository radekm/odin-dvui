This package and `dvui/opentype` were copied from [Karl2D](https://github.com/karl-zylinski/karl2d) at commit `8caa0f9`.
They keep the names and formatting from Karl2D, so later fixes are easy to copy.

Changes made here:

- `init_font` does not copy font data.
- `get_glyph_metrics` returns the size of a glyph without drawing it into the atlas.
- `Font.embolden` makes glyphs bolder.
