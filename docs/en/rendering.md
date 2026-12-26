# Rendering

## Window and backend

`dvui.Window` holds the state of rendering into one operating system window. `dvui.Backend` connects them:

| Package | Use |
|---|---|
| `dvui/sdl3` | Window and renderer from SDL3. |
| `dvui/testing` | Tests without a window. Instead of drawing it remembers what should be rendered. |

```odin
backend: dvui_sdl3.Backend
if !dvui_sdl3.init_window(&backend, {title = "Example", size = {800, 600}}) do return
defer dvui_sdl3.destroy(&backend)

window: dvui.Window
dvui.window_init(&window, dvui_sdl3.backend(&backend))
defer dvui.window_destroy(&window)
```

The application initializes SDL and reads events. The whole program is in
[examples/hello](../../examples/hello/main.odin).

- Use `dvui_sdl3.init` to attach to an existing window. The application, not Odin DVUI, clears such a window at the
  beginning of a frame and presents it at the end. See [GUI over other content](overlay.md).
- Each operating system window has its own `dvui.Window` and its own backend. Frames of different windows can be
  nested. [`os_window`](os-windows.md) makes another window with both of them by itself.

## Frame

Rendering is only possible between `window_begin` and `window_end`. Procedures find the window whose frame is running
in the current thread by themselves.

```odin
for {
	wait: Maybe(time.Duration)
	if dvui.window_begin(&window) {
		dvui.label("Hello!")
		wait = dvui.window_end(&window)
	}

	event: sdl.Event
	for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
		if event.type == .QUIT do return
		dvui_sdl3.add_event(&backend, &window, &event)
	}
}
```

- `window_end` returns how long to wait for the next frame when no event comes. `nil` means to wait only for an event.
  [Animations and timers](animations.md) need the time.
- `refresh` requests the next frame immediately. The [debug window](debugging.md#log) shows who requests it.
- `add_event` is described in [input](input.md#getting-events-to-the-window).
- `window_rect_scale` converts logical units of the whole window to pixels.
- `Window.zoom` makes everything larger or smaller, 1 is the usual size. Save it with settings of the application to keep
  the size chosen by the user.
- `frame_allocator` allocates memory which is freed automatically at the end of the frame.
- When rendering fails, the reason is written to `context.logger`.

## Triangles

`Triangles` are vertices with a color and texture coordinates. Every three indices form one triangle.

```odin
vertices := []dvui.Vertex {
	{pos = {10, 10}, col = dvui.color_to_pma(dvui.RED)},
	{pos = {10, 90}, col = dvui.color_to_pma(dvui.LIME)},
	{pos = {90, 90}, col = dvui.color_to_pma(dvui.BLUE)},
}
dvui.render_triangles(dvui.triangles_make(vertices, {0, 1, 2}))
```

## Shapes

`Path` is made of lines, arcs and Bézier curves. All its positions are in pixels.

```odin
path: dvui.Path
dvui.path_add_point(&path, {10, 50})
dvui.path_add_cubic(&path, {40, 50}, {60, 10}, {80, 90}, {100, 50})
dvui.path_stroke({path}, dvui.RED, 4, end_cap = .Round)
```

- `path_fill` fills any shape. It can be concave, have holes and consist of several paths.
- `path_fill_convex` fills a convex shape and it is much faster. The result for other shapes is wrong.
- `path_stroke` draws lines along several paths at once. Set their joins with `join`, their ends with `end_cap`, and
  connect the end to the start with `closed`. A path with a single point is a disc.
- `fade` is the width of the transition to transparent at the edges in pixels. Use 1 for smooth edges and 0 for hard
  edges. The default is 1 for strokes and 0 for fills.
- In `path_fill` the maximum of `fade` is 1. Shadows and other wide fades need `path_fill_convex`.
- With `after` the stroke is drawn at the end of the frame over everything else in the
  [subwindow](subwindows.md). In a `Texture_Target` it is drawn when rendering into it ends.
- By default a path is valid until the end of the frame. To use it longer, set the allocator of `segments`.

Paths inside other paths can be holes. It depends on `rule`:

```odin
ring := []dvui.Path{outer, inner}
dvui.path_fill(ring, dvui.BLUE, .Even_Odd, fade = 1)
```

- `.Even_Odd` alternates between filled and empty parts. Every path inside another one is a hole.
- `.Nonzero` is the default. A path is a hole only when it goes in the opposite direction than the path around it.
  Paths which only overlap are joined.

`path_fill_triangles`, `path_fill_convex_triangles` and `path_stroke_triangles` return triangles instead of rendering
them. They do not need a window. Keep their result when a complex shape is the same in every frame.

Rects have shorter procedures. `rs` is the position of the rect in pixels together with its scale:

```odin
corners := dvui.corner_rect_to_physical(dvui.corner_rect_all(5, .Round), rs.s)
dvui.render_box_shadow(rs, dvui.corner_rect_all(5, .Round), {fade = 8})
dvui.rect_fill(rs.r, corners, dvui.WHITE, fade = 1)
dvui.rect_stroke(rs.r, corners, dvui.GRAY, rs.s)
```

All shapes are in [examples/shapes](../../examples/shapes/main.odin).

## Clipping and opacity

`clip` and `alpha` apply to everything rendered after them. They return the previous value, which must be restored
in the end:

```odin
previous := dvui.clip({10, 10, 100, 50})
defer dvui.clip_set(previous)
```

`render_triangles` does not use the opacity from `alpha` because colors are already in the vertices.

## Textures

```odin
texture := dvui.texture_create(pixels, 64, 64)
dvui.render_triangles(triangles, texture)
```

`render_texture` draws a texture into a rect. It can also round its corners, rotate it, change its color or draw only
its part:

```odin
dvui.render_texture(texture, rs, corners = dvui.corner_rect_all(5, .Round), fade = 1)
```

- Pixels are `Color_PMA`. Use `colors_to_pma` to convert ordinary colors.
- Textures from image files are described in [images](images.md#textures).
- `texture_update` replaces pixels of a texture or of its part. [Subwindows](subwindows.md) are drawn at the end of the
  frame, so they show the new pixels also where they used the texture before the change.
- `texture_destroy` destroys a texture. It can still be used for rendering until the end of the frame.
- Textures belong to the window where they were created and disappear together with it.

`Texture_Target` is rendered to instead of the screen. The result can be used as a texture or read into memory:

```odin
target := dvui.target_create(200, 100)
previous := dvui.render_target_set({texture = target})
dvui.render_triangles(triangles)
dvui.render_target_set(previous)

dvui.render_triangles(other_triangles, dvui.Texture(target))
```

`target_read` returns pixels of the target. It is slow, because it waits for the renderer.

`render_target_set` does not change clipping. When the size or position of the target differs from the currently
clipped part of the window, set clipping with `clip_set`.

## Pictures of the window

Everything drawn between `picture_begin` and `picture_end` goes to a texture, which is then drawn to the screen.
`picture_encode` makes a PNG or JPEG file from it:

```odin
if dvui.box({}, {expand = .Horizontal}) {
	picture: dvui.Picture
	if saving do picture = dvui.picture_begin()
	my_plot()
	dvui.picture_end(picture)
	if saving {
		if file, ok := dvui.picture_encode(picture); ok {
			os.write_entire_file("plot.png", file)
			delete(file)
		}
	}
}
```

- The default rect is the content of the current parent, here of the box. Another one can be given in pixels.
- Widgets are complete in the picture even when a part of them is scrolled out of the view or outside of the window.
- Things drawn before `picture_begin` are not in the picture, for example the background of the box. The picture is
  transparent where nothing is drawn.
- Floating windows, menus and tooltips are not in the picture. To make a picture of a floating window, call
  `picture_begin` inside it.
- `picture_encode` must be called in the same frame. It is slow, so do not call it in every frame.
- `background` of `picture_encode` replaces transparency. JPEG cannot be transparent, its default background is white.
- The size is in pixels. The file contains also the resolution, so a picture from a high DPI screen is not shown twice
  as large.
- `target_read(picture.target)` returns pixels.
- The software renderer of SDL makes translucent parts darker.

Plots can be saved in [examples/plots](../../examples/plots/main.odin).
