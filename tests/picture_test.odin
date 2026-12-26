package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import core_image "core:image"
import "core:image/jpeg"
import "core:image/png"
import "core:testing"
import "core:time"

@(test)
test_picture :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	backend.window_size = {100, 50}
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)

	testing.expect(t, dvui.window_begin(&window))
	dvui.clip_set({0, 0, 50, 50})
	dvui.alpha_set(0.5)
	picture := dvui.picture_begin(dvui.Rect_Physical{10.5, 20, 60, 10.5})
	testing.expect_value(t, picture.rect, dvui.Rect_Physical{10, 20, 61, 11})
	testing.expect_value(t, picture.target.width, 61)
	testing.expect_value(t, picture.target.height, 11)
	// The part which is not visible is drawn too, but it does not react to the mouse.
	testing.expect_value(t, dvui.clip_get(), picture.rect)
	testing.expect_value(t, dvui.input_clip_get(), dvui.Rect_Physical{10, 20, 40, 11})
	dvui.rect_fill({60, 20, 5, 5}, {}, dvui.WHITE)
	testing.expect_value(t, backend.draw_calls[0].vertices[0].col, dvui.Color_PMA{255, 255, 255, 255})

	inner := dvui.picture_begin(dvui.Rect_Physical{0, 20, 20, 20})
	testing.expect_value(t, dvui.input_clip_get(), dvui.Rect_Physical{10, 20, 10, 11})
	// A subwindow goes to the screen and reacts everywhere.
	if dvui.floating_widget({}, {rect = dvui.Rect{0, 0, 100, 50}, background = true, color_fill = dvui.RED}) {
		testing.expect_value(t, dvui.input_clip_get(), window.rect_pixels)
	}
	dvui.picture_end(inner)
	testing.expect_value(t, backend.target, picture.target)
	dvui.picture_end(picture)
	testing.expect_value(t, dvui.clip_get(), dvui.Rect_Physical{0, 0, 50, 50})
	testing.expect_value(t, dvui.input_clip_get(), dvui.Rect_Physical{0, 0, 50, 50})
	testing.expect_value(t, window.alpha, 0.5)

	calls := backend.draw_calls[:]
	if testing.expect_value(t, len(calls), 3) {
		testing.expect_value(t, calls[1].target, picture.target)
		testing.expect_value(t, calls[1].texture, dvui.Texture(inner.target))
		testing.expect_value(t, calls[2].target, nil)
		testing.expect_value(t, calls[2].texture, dvui.Texture(picture.target))
		testing.expect_value(t, calls[2].vertices[0].col, dvui.Color_PMA{127, 127, 127, 127})
		testing.expect_value(t, calls[2].clip, dvui.Rect_Physical{0, 0, 50, 50})
	}

	// Nothing to make a picture from.
	empty := dvui.picture_begin(dvui.Rect_Physical{})
	dvui.picture_end(empty)
	_, ok := dvui.picture_encode(empty)
	testing.expect(t, !ok)
	testing.expect_value(t, len(backend.draw_calls), 3)
	testing.expect_value(t, len(backend.textures), 2)
	dvui.window_end(&window)
	testing.expect_value(t, len(backend.textures), 0)
}

@(test)
test_picture_encode :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 100)
	defer dvui_testing.destroy(&backend)
	backend.window_size = {100, 50}
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)

	testing.expect(t, dvui.window_begin(&window))
	defer dvui.window_end(&window)
	picture := dvui.picture_begin(dvui.Rect_Physical{0, 0, 16, 16})
	dvui.picture_end(picture)
	// The backend does not draw anything.
	pixels := backend.textures[picture.target.handle]
	for &pixel, i in pixels do pixel = {128, 0, 0, 128} if i % 16 < 8 else {0, 0, 255, 255}

	encode_and_load :: proc(
		t: ^testing.T,
		picture: dvui.Picture,
		format: dvui.Picture_Format,
		background: Maybe(dvui.Color) = nil,
	) -> (
		file: []byte,
		img: ^core_image.Image,
	) {
		ok: bool
		file, ok = dvui.picture_encode(picture, format, background = background)
		testing.expect(t, ok)
		error: core_image.Error
		if format == .Png {
			img, error = png.load_from_bytes(file, {.return_metadata})
		} else {
			img, error = jpeg.load_from_bytes(file, {.return_metadata})
		}
		testing.expect_value(t, error, nil)
		testing.expect_value(t, img.width, 16)
		testing.expect_value(t, img.height, 16)
		return
	}
	expect_color :: proc(t: ^testing.T, img: ^core_image.Image, x: int, expected: ..int, loc := #caller_location) {
		testing.expect_value(t, img.channels, len(expected), loc)
		for channel, i in expected {
			actual := int(img.pixels[(5 * img.width + x) * img.channels + i])
			testing.expectf(t, abs(actual - channel) <= 3, "Channel %v is %v, not %v", i, actual, channel, loc = loc)
		}
	}

	file, img := encode_and_load(t, picture, .Png)
	expect_color(t, img, 2, 255, 0, 0, 128)
	expect_color(t, img, 12, 0, 0, 255, 255)
	// 144 dots per inch, because there are two pixels in one natural unit.
	has_resolution := false
	for chunk in img.metadata.(^core_image.PNG_Info).chunks {
		resolution := png.phys(chunk) or_continue
		x, y := png.phys_to_dpi(resolution)
		testing.expect(t, abs(x - 144) < 0.1 && abs(y - 144) < 0.1)
		has_resolution = true
	}
	testing.expect(t, has_resolution)
	png.destroy(img)
	delete(file)

	file, img = encode_and_load(t, picture, .Png, dvui.GREEN)
	expect_color(t, img, 2, 128, int(dvui.GREEN.g) * 127 / 255, 0, 255)
	png.destroy(img)
	delete(file)

	file, img = encode_and_load(t, picture, .Jpeg)
	expect_color(t, img, 2, 255, 127, 127)
	expect_color(t, img, 12, 0, 0, 255)
	testing.expect_value(t, string(file[6:10]), "JFIF")
	expected := [5]byte{1, 0, 144, 0, 144}
	testing.expect_value(t, (^[5]byte)(&file[13])^, expected)
	jpeg.destroy(img)
	delete(file)
}

// A picture made in each frame must not change how widgets scrolled out of the view react.
@(test)
test_picture_input :: proc(t: ^testing.T) {
	backend: dvui_testing.Backend
	dvui_testing.init(&backend, 200, 200)
	defer dvui_testing.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_testing.backend(&backend))
	defer dvui.window_destroy(&window)

	frame :: proc(t: ^testing.T, w: ^dvui.Window, backend: ^dvui_testing.Backend) -> (clicked: int) {
		backend.now += 100 * time.Millisecond
		testing.expect(t, dvui.window_begin(w))
		clicked = -1
		if dvui.scroll_area({}, {max_size_content = dvui.Size{150, 60}}) {
			if dvui.box() {
				picture := dvui.picture_begin()
				for i in 0 ..< 4 {
					options := dvui.Options {
						id_extra         = i,
						rect             = dvui.Rect{0, f32(i) * 40, 100, 40},
						min_size_content = dvui.Size{80, 20},
					}
					if dvui.button("Button", opts = options) do clicked = i
				}
				dvui.spacer({min_size_content = dvui.Size{100, 160}})
				dvui.picture_end(picture)
			}
		}
		dvui.window_end(w)
		return
	}
	for _ in 0 ..< 10 do frame(t, &window, &backend)
	click :: proc(t: ^testing.T, w: ^dvui.Window, backend: ^dvui_testing.Backend, y: f32) -> int {
		dvui.window_add_mouse_motion(w, {50, y})
		dvui.window_add_mouse_button(w, .Left, .Press, {50, y})
		dvui.window_add_mouse_button(w, .Left, .Release, {50, y})
		return frame(t, w, backend)
	}
	testing.expect_value(t, click(t, &window, &backend, 20), 0)
	testing.expect_value(t, click(t, &window, &backend, 100), -1)
	testing.expect_value(t, click(t, &window, &backend, 140), -1)
}
