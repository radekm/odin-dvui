# Geometry and colors

## Units

| Unit | Types | Use |
|---|---|---|
| Logical | `Point`, `Size`, `Rect` | Position relative to the parent widget. Does not depend on scaling. |
| Natural | `Point_Natural`, `Size_Natural`, `Rect_Natural` | Windows of the operating system. |
| Physical | `Point_Physical`, `Size_Physical`, `Rect_Physical` | Rendering and events. Matches pixels of the output. |

Units cannot be mixed by accident. The following code does not compile because the units differ:

```odin
dvui.rect_contains(dvui.Rect_Physical{0, 0, 10, 10}, dvui.Point{5, 5})
```

`Rect_Scale` converts between logical and physical units:

```odin
rs := dvui.Rect_Scale{r = {100, 200, 300, 400}, s = 2}
dvui.rect_to_physical(rs, {10, 20, 30, 40}) // {120, 240, 60, 80}
dvui.point_from_physical(rs, {120, 240})    // {10, 20}
```

## Points, sizes and rects

Points are arrays, so operators and `core:math/linalg` work with them:

```odin
center := (a + b) / 2
distance := linalg.length(a - b)
```

Sizes and rects are structures with procedures `size_*` and `rect_*`. Margins, borders and paddings are rects too:
`x` is left, `y` is top, `w` is right and `h` is bottom.

```odin
content := dvui.rect_inset(r, {8, 4, 8, 4})
```

## Corners

`Corner_Rect` has a separate style and size for each corner:

```odin
dvui.CORNER_RECT_DEFAULT                          // style and size from the theme
dvui.corner_rect_all(5)                           // style from the theme
dvui.corner_rect_all(5, .Round)
dvui.Corner_Rect{tl = {.Round, 5, 5}, tr = {.Chamfer, 5, 5}, br = dvui.CORNER_SQUARE, bl = dvui.CORNER_SQUARE}
```

## Colors

`Color` is an array of red, green, blue and alpha. All four values have to be given.

```odin
orange := dvui.Color{0xff, 0x80, 0x00, 0xff}
orange = dvui.color_from_hex("#ff8000")
lighter := dvui.color_lighten(orange, 10)
transparent := dvui.color_opacity(orange, 0.5)
```

- `color_from_hex` returns `MAGENTA` when the string is invalid. The second result tells whether it was valid.
- `HSV` and `HSLuv` are other color spaces. Convert with `color_to_hsv`, `hsv_to_color`, `color_to_hsluv`
  and `hsluv_to_color`.
- `Color_PMA` is a color multiplied by alpha, which rendering needs. Convert with `color_to_pma` and `color_from_pma`.

## Gradients

A gradient can be used instead of a color in drawing procedures and in `Options`:

```odin
fire := dvui.Gradient{stops = {{dvui.YELLOW, 0}, {dvui.RED, 1}}}
dvui.button("Burn", opts = {color_fill = &fire})
dvui.label("Hot", opts = {color_text = &fire})
dvui.rect_fill(rs.r, {}, &fire)
```

The gradient must exist until the end of the widget or procedure which gets it. A local variable is enough.

| `shape` | Gradient |
|---|---|
| `Gradient_Linear` | From the top to the bottom. `angle` rotates it clockwise. This is the default. |
| `Gradient_Radial` | From the center to an ellipse or a circle. |
| `Gradient_Scattered` | Colors in any points, which are mixed according to the distance from them. |

- By default the gradient covers the drawn shape. Set `anchor` to share one gradient by more shapes. It is in pixels.
- Colors for hovering and pressing are not derived from a gradient. Set `color_fill_hover` and `color_fill_press`,
  otherwise the widget does not change.
- A text has the right colors only in corners of letters and other colors are between them. More stops inside of one
  letter are not visible.
- Textures with colors are kept while the gradient is used. When its colors change in each frame, a new texture is
  made in each frame.
- `options_paint` returns the color or gradient which a widget should use. `options_color` returns only a color, which
  is the first one for a gradient.

All of this is shown in [examples/gradients](../../examples/gradients/main.odin).
