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

Measuring is only possible during a frame because sizes depend on the scale of the window.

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
