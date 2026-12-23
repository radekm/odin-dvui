# Icons

Icons are vector images in the [TinyVG](https://tinyvg.tech) format (`.tvg`). They are sharp in any size. A program
usually contains them:

```odin
TRASH :: #load("trash.tvg")

dvui.icon(TRASH)
if dvui.button_icon(TRASH) do remove()
if dvui.button_label_and_icon("Delete", TRASH, {icon_first = true}) do remove()
```

| Widget | Use |
|---|---|
| `icon` | Only shows the icon. |
| `button_icon` | Button with an icon. Returns whether it was clicked. |
| `button_label_and_icon` | Button with a text and an icon on the right side, or on the left side with `icon_first`. |

All of the following is shown in [examples/icons](../../examples/icons/main.odin).

## Getting icons

Odin DVUI does not contain any icons. Files in `examples/icons` are only examples, but they can be used under the same
license as the library.

SVG files can be converted for example by [svg2tvg](https://github.com/nat3Github/zig-lib-svg2tvg) or by tools from the
[TinyVG SDK](https://github.com/TinyVG/sdk). DVUI has the Entypo set as `.tvg` files. Its license is CC BY-SA 4.0, which
requires attribution.

## Size

- Without `min_size_content` the icon is as high as a line of text.
- When the width in `min_size_content` is zero, it is computed from the height: `min_size_content = dvui.Size{h = 32}`.
- For `button_icon` it is the size of the icon without the padding of the button.
- When there is less space than the size of the icon, the whole icon is smaller and keeps its ratio. Gravity says where it
  is in the space.
- When `expand` gives the icon more space, it is stretched. Use `expand = .Ratio` to keep its ratio.
- `tvg_size` returns the size from the file.

## Colors

By default the whole icon has the color of text. In buttons it changes together with the text.

```odin
dvui.icon(TRASH, opts = {color_text = dvui.RED})

// Colors and gradients from the file.
dvui.icon(LOGO, {original_colors = true})

// Own colors or gradients of fills and strokes.
fire := dvui.Gradient{stops = {{dvui.YELLOW, 0}, {dvui.RED, 1}}}
dvui.icon(LOGO, {fill_color = &fire, stroke_color = dvui.BLACK, stroke_width = 2})
```

- `fill_color` and `stroke_color` win over `original_colors`. `TRANSPARENT` leaves fills or strokes out.
- `stroke_width` replaces widths of all lines. Its unit is the unit of the file.

## Drawing without a widget

`render_icon` draws an icon into any rect. `rs` is its position in pixels:

```odin
dvui.render_icon(TRASH, rs, dvui.RED)
```

## Speed

Triangles are computed only when the icon is new or when its height in pixels changes. It takes less than 0.1 ms for a
usual icon. A frame with 10,000 calls of `render_icon` takes about 5 ms and with 10,000 widgets `icon` about 12 ms, both
with `-o:speed` and without the backend. Triangles of icons which were not drawn in the previous frame are forgotten.

## Errors

A damaged file is not drawn and the reason is written to `context.logger` with the place where the icon was used. Files
from users are therefore safe to draw. Files which are too complex are not drawn either.

These parts of the format are not supported:

- different widths of lines in one path, the width of the whole path is used,
- the color encoding `Custom`.
