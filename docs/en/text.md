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
| `text_tooltip` | Shows a [tooltip](tooltips.md#part-of-a-text) when the mouse is over the text. |
| `text_link` | Opens a URL in a web browser after clicking. |

- Only font, colors and theme are used from `Options` of the text. `color_fill` is the background of the text.
- Widgets created before the text are placed into corners according to their gravity and the text flows around them.
- Lines end only by newlines with `no_break_lines`. Put such a text into `scroll_area` with `horizontal = .Auto`.
- The widget remembers the selection itself. Pass your own `Text_Selection` to know or to change it.
- With `no_events` the text cannot be selected and clicks go to the widget under it, for example to a cell of
  a [table](grids.md#cursor).
- Positions of the text are remembered automatically, also in `text_entry`. After a change only the lines around it are
  placed again, so a text with a million characters is not a problem. All text is still compared with the previous frame,
  but that is fast.
- After a change of the width, font or scale, lines are placed again. With 800 thousand characters it takes tens of
  milliseconds. When only the width changes, lines which are not broken stay.
- Each line is placed and drawn whole, so a very long line which is not broken is slow. For example a large file without
  newlines.
- When the text changes at more places in one frame, everything between the first and the last change is placed again.
- Text can be selected also [by a finger](#selecting-by-a-finger).

Keys are described in [input](input.md#keyboard). An example is
[examples/text_layout](../../examples/text_layout/main.odin).

## Writing text

`text_entry` lets the user write and edit text. The text is in `strings.Builder`, which is owned by the application:

```odin
name: strings.Builder

if dvui.text_entry(&name) do check(strings.to_string(name))
```

The first result says whether the user changed the text and the second one whether the user pressed Enter:

```odin
if _, enter := dvui.text_entry(&name, {placeholder = "Name"}); enter {
	add(strings.to_string(name))
	strings.builder_reset(&name)
}
```

| Field of `Text_Entry_Init` | Meaning |
|---|---|
| `placeholder` | Text shown in an empty field. |
| `multiline` | The text can have more lines. Enter writes a newline, so the second result is always `false`. |
| `break_lines` | Long lines are broken, otherwise the text scrolls horizontally. Only with `multiline`. |
| `limit` | Maximal number of bytes. |
| `password_char` | Character shown in place of all others, for example `'•'`. The password cannot be copied. |
| `selection` | Your own `Text_Selection` when the application wants to know or change the cursor and selection. |
| `allowed_characters` | Other characters are left out of written and pasted text. |
| `space_after` | Free space at the right edge, for example for a button. |
| `disabled` | The field is gray and the user cannot write or select text. More lines can still be scrolled. |

- The application can change the text between frames. It frees the memory by `strings.builder_destroy`.
- An empty builder uses `context.allocator`. A field with a fixed size is made by `strings.builder_from_bytes`.
- Text which does not fit into the limit or into the fixed size is shortened during writing and pasting.
- The default size is one line with 14 letters M. The width does not depend on the text. With `multiline` the field
  grows higher with the text, which is limited by `max_size_content`.
- Newlines are removed from text pasted into a single line.
- Characters which the user is still composing (dead keys, Chinese, Japanese) are underlined and they are not in
  the builder yet. The built-in fonts do not have Chinese and Japanese characters, so [add your own](#custom-fonts).
- Changes can be undone by words. The history is forgotten when the application changes the text without
  [`text_entry_set`](dropdowns.md#suggestions) or when the field is no longer shown, and its oldest steps
  when it exceeds 1 MB. Passwords do not have it.

A menu with texts to choose from is added by [`combo_box` or `suggestion`](dropdowns.md#combo-box).

Keys are described in [input](input.md#keyboard). An example is
[examples/text_entry](../../examples/text_entry/main.odin).

## Selecting by a finger

Both `text_layout` and `text_entry` work on a touch screen:

- Holding a finger on a word selects it. Moving the same finger then selects more words.
- Tapping moves the cursor in `text_entry` and cancels the selection in `text_layout`.
- Handles under the text move the ends of the selection or the cursor. The text scrolls when the finger is outside of
  the visible part.
- A menu next to the selection can cut, copy, paste and select everything. It shows only what can be done. Without
  a selection it is shown by holding a finger in `text_entry` or by tapping the handle of the cursor.
- Handles disappear after pressing a key, using the mouse or when the widget loses keyboard focus.

`Window.hold_duration` is how long the user must hold the finger. A `context_menu` around the text is opened by a finger
only outside of the text.

To try it without a touch screen, set `mouse_is_finger` in the SDL3 backend. Both examples have a checkbox for it.

## Writing numbers and colors

`text_entry_number` works directly with a number of any integer or float type and `text_entry_color` with `Color`:

```odin
if dvui.text_entry_number(&count, {min = 1, max = 100}) do resize_table(count)
dvui.text_entry_color(&background)
```

The results are the same as for `text_entry`, but the first one says whether the value changed. It changes during
writing, but only when the text is valid. Otherwise the value stays and the field has a red outline.
The application can find out the reason:

```odin
status: dvui.Text_Entry_Status
dvui.text_entry_number(&count, {min = 1, max = 100, status_out = &status})
if status == .Too_Big do dvui.label("At most 100")
```

| `Text_Entry_Status` | Meaning |
|---|---|
| `Valid` | The text can be used. |
| `Empty` | There is no text. After leaving the field the text is made from the value again. |
| `Invalid` | The text is not a number or a color. |
| `Too_Small`, `Too_Big` | The number is out of limits or it does not fit into its type. |

- When the application changes the value, the text changes too.
- The decimal separator is a point. A comma or a point in an integer makes the text invalid. Letters, spaces and other
  characters which do not belong to numbers cannot be written.
- `show_min_max` shows the limits in an empty field.
- Colors are written as `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`, also without `#`. Alpha is not allowed
  with `no_alpha`.

A number can also be changed by dragging with [`slider_entry`](input.md#slider-with-a-number) and a color can be chosen
by [`color_picker`](input.md#choosing-a-color). All of this is shown in
[examples/numbers](../../examples/numbers/main.odin).
