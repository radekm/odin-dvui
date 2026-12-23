# Text and fonts

## Font

`Font` says how to draw text. Create it with `font_make` and change its fields as needed:

```odin
font := dvui.font_make(size = 12, weight = .Bold)
title := font
title.size *= 1.5
title.underline = 0.1
```

- `size` is the height of the letter M in logical units. Usual font sizes in points are about 1.4 times bigger.
- `letter_spacing`, `underline` and `strike` are relative to `size`. Zero means no spacing and no line.
- `line_height_factor` is the distance between lines relative to the height of text.

These fonts are built in. Both have normal, bold, italic and bold italic variants:

| Family | Constant |
|---|---|
| Roboto | `FONT_FAMILY_DEFAULT` |
| Roboto Mono | `FONT_FAMILY_MONO` |

## Custom fonts

Add a TTF or OTF file to a window after `window_init`:

```odin
dvui.font_add(&window, "Inter", #load("Inter-Regular.ttf"))
dvui.font_add(&window, "Inter", #load("Inter-Bold.ttf"), .Bold)

font := dvui.font_make("Inter")
```

Data is not copied, so it must exist until `window_destroy`.

When a font is missing, a warning is logged and the most similar one is used: first from the same family, then Roboto.
A missing bold font is imitated by making the normal one thicker.

## Measuring

```odin
size := dvui.font_text_size(font, "First line\nSecond line")
```

`font_text_size_line` measures only one line. It can also find how much text fits into the given width:

```odin
size, end, ascent := dvui.font_text_size_line(font, text, max_width = 200)
fits := text[:end]
```

With `stop = .Nearest` it finds the character nearest to `max_width`, for example to place the cursor after a click.

Measuring is only possible during a frame because sizes depend on the scale of the parent.

## Rendering

`render_text` draws one line. `rs` is the position of the text in pixels together with its scale:

```odin
size := dvui.font_text_size(font, "Hello")
rs := dvui.rect_to_rect_scale(dvui.window_rect_scale(), {10, 10, size.w, size.h})
dvui.render_text(font, "Hello", rs, dvui.BLACK)
```

It can also draw a background and a selection or rotate the text. Everything is in
[examples/text](../../examples/text/main.odin).

- Text is not clipped to `rs`. Use `clip` for that.
- Glyphs are placed at whole pixels, so they stay sharp. Set `snap_to_pixels` of `Window` to `false` to place and scale
  them precisely.
- Set `kerning` of `Window` to `false` to turn off kerning, which moves pairs like AV closer to each other.
- Each character is drawn separately from left to right. Ligatures and scripts such as Arabic are not supported.
- A tab is as wide as 4 spaces, wherever it is.

## Longer texts

`text_layout` shows text with different fonts and colors, breaks its lines and lets the user select and copy it:

```odin
if dvui.text_layout({}, {expand = .Horizontal}) {
	if dvui.button("Close", opts = {gravity_x = 1}) do close()
	dvui.text_add("Title\n", {font = title})
	dvui.text_add("Text can contain ")
	dvui.text_link("https://odin-lang.org", "links")
	dvui.text_addf(" and %v items.", count)
}
```

| Procedure | Use |
|---|---|
| `text_add`, `text_addf` | Add text. The second one formats it like `core:fmt`. |
| `text_click` | Also returns whether the user clicked on the text. |
| `text_hover` | Also returns whether the mouse is over the text and where the text is. |
| `text_link` | Opens a URL in a web browser after clicking. |

- Only font, colors and theme are used from `Options` of the text. `color_fill` is the background of the text.
- Widgets created before the text are placed into corners according to their gravity and the text flows around them.
- Lines end only by newlines with `no_break_lines`. Put such a text into `scroll_area` with `horizontal = .Auto`.
- The widget remembers the selection itself. Pass your own `Text_Selection` to know or to change it.
- All text is processed in each frame. It is fast enough for approximately 100 thousand characters.
- Selecting by fingers does not work yet.

Keys are described in [input](input.md#keyboard). An example is
[examples/text_layout](../../examples/text_layout/main.odin).
