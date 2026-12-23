# Images

`image` shows an image from a file in memory, from pixels or from a texture:

```odin
PHOTO :: #load("photo.jpg")

dvui.image(PHOTO)
dvui.image(dvui.Image_Pixels{pixels, 64, 64}, {interpolation = .Nearest})
dvui.image(texture)
```

| `Image_Source` | Content |
|---|---|
| `[]byte` | PNG or JPEG file. |
| `Image_Pixels` | Usual colors in rows from the top. |
| `Image_Pixels_PMA` | Colors premultiplied by alpha. Faster because they do not have to be converted. |
| `Texture` | Existing texture. The application still owns it. |

BMP, QOI, TGA and Netpbm files work too when the program imports their package from `core:image`, for example `import _
"core:image/bmp"`. GIF is not supported.

All of the following is shown in [examples/images](../../examples/images/main.odin).

## Size

- One pixel of the image is one logical unit unless `min_size_content` is set.
- When its width or height is zero, it is computed from the ratio of the image: `min_size_content = dvui.Size{h = 96}`.
- `image_size` returns the size of an image.
- `expand` makes the image larger, `.Ratio` keeps its ratio.
- `shrink` says what to do when there is less space than the size of the image. By default it is the same as `expand`.

| `shrink` | Image which does not fit |
|---|---|
| `.None` | Cropped. |
| `.Horizontal` | Fits the width, the height is cropped. |
| `.Vertical` | Fits the height, the width is cropped. |
| `.Both` | Fits both, the ratio is not kept. |
| `.Ratio` | Fits both, the ratio is kept. |
| `.Cover` | Fills the space, keeps the ratio and the rest is cropped. |

`expand = .Both` with `shrink = .Cover` always fills the space, like `object-fit: cover` in CSS. Gravity chooses which
part of a cropped image is visible. In a `box`, gravity between 0 and 1 in its direction places a widget over the
others, so give such an image its own box:

```odin
if dvui.box({}, {expand = .Both}) {
	dvui.image(PHOTO, {shrink = .Cover}, {expand = .Both, gravity_x = 0.5, gravity_y = 0.5})
}
```

## Look

- `uv` is the part of the image to show. The left half is `dvui.Rect{0, 0, 0.5, 1}`, the image flipped horizontally is
  `dvui.Rect{1, 0, -1, 1}`. It does not change the size of the widget.
- `corners` in options rounds corners of the whole image. They are not visible when they are cropped.
- `rotation` in options rotates the image and its background around the center. The border is not drawn then.
- `interpolation = .Nearest` keeps enlarged pixels sharp.

## Ninepatch

`Ninepatch` is an image for backgrounds of any size. It is cut into 9 parts by `edge`. Corners keep their size, edges
are stretched in one direction and the middle in both.

```odin
frame := dvui.Ninepatch {
	source = #load("frame.png", []byte),
	edge   = {3, 3, 3, 3}, // left, top, right and bottom in pixels of the image
}

if dvui.box({}, {ninepatch_fill = &frame, padding = dvui.rect_all(8)}) {
	dvui.label("Framed text")
}
```

- Every widget with a background can have a ninepatch. It is drawn over `color_fill`, inside of the border, and also
  without `background`.
- Buttons use `ninepatch_hover` under the mouse and `ninepatch_press` when they are pressed. When these are not set,
  `ninepatch_fill` is used.
- `&dvui.ninepatch_none` removes the ninepatch which comes from the theme.
- One pixel of the edge is one logical unit. On the screen, edges are rounded to whole pixels.
- `render_ninepatch` draws a ninepatch without a widget.

Options contain a pointer, so the ninepatch must exist until the end of the widget. In a theme it must exist as long as
the theme is used. [Themes](widgets.md#theme) have ninepatches for each style.

## Changes of the image

The window keeps textures of images which are visible. `invalidation` says how it finds out that the image changed:

| `invalidation` | The image is read again | Use |
|---|---|---|
| `.Address` | Only when its address, length, width or height changes. | Data which do not change. It is the default. |
| `.Content` | When any byte changes. Bytes are compared in each frame and the window keeps their copy. | Data which change sometimes. |
| `.Always` | Each time it is drawn. | Video. |

With `.Address`, call `image_invalidate(source)` after changing the data. Do not use `.Address` for temporary memory,
because another image can get the same address later.

Keys in the cache contain the whole address and size, not their hash, so different images cannot be mixed up.

## Textures

- `image_texture` returns the texture from the cache, for example for `render_texture`. Get it again in each frame.
- `texture_from_image` makes a texture which belongs to the application. The source can be freed after it. Destroy the
  texture with `texture_destroy`.

## Speed

Measured with `-o:speed` and without the backend:

| Frame | Time |
|---|---|
| 10,000 widgets `image` with one file | 7 ms |
| 10,000 widgets `image` with different pixels 32x32 | 8 ms |
| The same with `.Content` | 19 ms |
| One image 3840x2160 with `.Content` | 2 to 3 ms |
| One image 3840x2160 with `.Always` | 44 ms from `Image_Pixels`, 2 ms from `Image_Pixels_PMA` |

- The file is decoded in the first frame where the image is visible. 2048x1536 pixels take about 34 ms in PNG and 13 ms
  in JPEG.
- Images which are not visible have no texture. When they become visible again, they are decoded again. To prevent it,
  use `texture_from_image`.

## Errors

An image which is damaged or too large is not drawn. The reason is written to `context.logger` once, with the place
where the image was used. Files from users are therefore safe to show. The limit is 67 million pixels (8192x8192) and
also the largest texture supported by the renderer.
