package tests

import "../dvui"
import core_image "core:image"
import "core:image/bmp"
import "core:image/jpeg"
import "core:image/png"
import "core:image/qoi"
import "core:math"
import "core:slice"
import "core:testing"

@(private = "file")
PIXELS :: []dvui.Color{dvui.RED, dvui.LIME, dvui.BLUE, {200, 100, 0, 128}, dvui.WHITE, dvui.BLACK}

// Image 3x2 for frames without other input.
@(private = "file", thread_local)
g_source: dvui.Image_Source

@(private = "file", thread_local)
g_init: dvui.Image_Init

@(private = "file", thread_local)
g_opts: dvui.Options

@(private = "file")
image_frame :: proc(wt: ^Widget_Test) {
	opts := g_opts
	opts.data_out = &wt.wds[0]
	dvui.image(g_source, g_init, opts)
}

@(private = "file")
expect_pixels :: proc(wt: ^Widget_Test, texture: dvui.Texture, expected: []dvui.Color, loc := #caller_location) {
	pixels := wt.backend.textures[texture.handle]
	testing.expect_value(wt.t, len(pixels), len(expected), loc)
	for color, i in expected do testing.expect_value(wt.t, pixels[i], dvui.color_to_pma(color), loc)
}

// Pixels are arrays with 1 to 4 channels.
@(private = "file")
make_file :: proc(
	pixels: $T/[]$P,
	width, height: int,
	save: proc(output: ^[dynamic]u8, img: ^core_image.Image) -> core_image.Error,
) -> []byte {
	img := core_image.Image {
		width    = width,
		height   = height,
		channels = len(P),
		depth    = 8 * size_of(P) / len(P),
	}
	img.pixels = slice.to_dynamic(slice.to_bytes(pixels), context.temp_allocator)
	output := make([dynamic]u8, context.temp_allocator)
	assert(save(&output, &img) == nil)
	return output[:]
}

@(private = "file")
save_png :: proc(output: ^[dynamic]u8, img: ^core_image.Image) -> core_image.Error {
	return png.save_to_buffer(output, img, allocator = context.temp_allocator)
}

@(private = "file")
save_qoi :: proc(output: ^[dynamic]u8, img: ^core_image.Image) -> core_image.Error {
	return qoi.save_to_buffer(output, img, allocator = context.temp_allocator)
}

@(test)
test_image_files :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	pixels := PIXELS
	opaque := slice.clone(pixels, context.temp_allocator)
	for &c in opaque do c.a = 255
	rgb := make([][3]u8, 6, context.temp_allocator)
	for &c, i in rgb do c = opaque[i].rgb
	gray := []([1]u8){{0}, {50}, {100}, {150}, {200}, {255}}
	gray_expected: [6]dvui.Color
	for &c, i in gray_expected do c = {gray[i][0], gray[i][0], gray[i][0], 255}
	deep := make([][4]u16, 6, context.temp_allocator)
	for &c, i in deep do for k in 0 ..< 4 do c[k] = u16(pixels[i][k]) * 257

	assert(dvui.window_begin(&wt.window))
	defer dvui.window_end(&wt.window)
	expect_pixels(&wt, dvui.image_texture(make_file(pixels, 3, 2, save_png)), pixels)
	expect_pixels(&wt, dvui.image_texture(make_file(rgb, 3, 2, save_png)), opaque)
	expect_pixels(&wt, dvui.image_texture(make_file(gray, 3, 2, save_png)), gray_expected[:])
	expect_pixels(&wt, dvui.image_texture(make_file(deep, 3, 2, save_png)), pixels)

	// Formats which are not imported by the library.
	save_bmp :: proc(output: ^[dynamic]u8, img: ^core_image.Image) -> core_image.Error {
		return bmp.save_to_buffer(output, img, allocator = context.temp_allocator)
	}
	for file in ([][]byte{make_file(rgb, 3, 2, save_bmp), make_file(rgb, 3, 2, save_qoi)}) {
		testing.expect_value(t, dvui.image_size(file), dvui.Size{3, 2})
		expect_pixels(&wt, dvui.image_texture(file), opaque)
	}

	flat := make([][3]u8, 200, context.temp_allocator)
	slice.fill(flat, [3]u8{200, 100, 50})
	file := make_file(flat, 20, 10, proc(output: ^[dynamic]u8, img: ^core_image.Image) -> core_image.Error {
		return jpeg.save_to_buffer(output, img, allocator = context.temp_allocator)
	})
	testing.expect_value(t, dvui.image_size(file), dvui.Size{20, 10})
	texture, ok := dvui.image_texture(file)
	testing.expect(t, ok)
	color := wt.backend.textures[texture.handle][105]
	for expected, k in ([4]int{200, 100, 50, 255}) do testing.expect(t, abs(int(color[k]) - expected) <= 3)
}

@(test)
test_image_cache :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	pixels := slice.clone(PIXELS, context.temp_allocator)
	red := slice.clone(PIXELS, context.temp_allocator)
	slice.fill(red, dvui.RED)
	get :: proc(wt: ^Widget_Test, source: dvui.Image_Source, invalidation: dvui.Image_Invalidation) -> dvui.Texture {
		assert(dvui.window_begin(&wt.window))
		defer dvui.window_end(&wt.window)
		texture, ok := dvui.image_texture(source, .Nearest, invalidation)
		testing.expect(wt.t, ok)
		return texture
	}
	source := dvui.Image_Pixels{pixels, 3, 2}

	// The same address means the same texture until it is invalidated.
	first := get(&wt, source, .Address)
	expect_pixels(&wt, first, PIXELS)
	copy(pixels, red)
	testing.expect_value(t, get(&wt, source, .Address), first)
	expect_pixels(&wt, first, PIXELS)
	assert(dvui.window_begin(&wt.window))
	dvui.image_invalidate(source)
	dvui.window_end(&wt.window)
	expect_pixels(&wt, get(&wt, source, .Address), red)
	testing.expect_value(t, len(wt.backend.textures), 1)

	// Changed content is noticed and the texture is reused when the size is the same.
	second := get(&wt, source, .Content)
	copy(pixels, PIXELS)
	testing.expect_value(t, get(&wt, source, .Content), second)
	expect_pixels(&wt, second, PIXELS)
	pixels[5] = dvui.AQUA
	get(&wt, source, .Always)
	expect_pixels(&wt, second, pixels)

	// The same memory with another shape or type is another image.
	assert(dvui.window_begin(&wt.window))
	a := dvui.image_texture(source, .Nearest)
	b := dvui.image_texture(dvui.Image_Pixels{pixels, 2, 3}, .Nearest)
	c := dvui.image_texture(dvui.Image_Pixels_PMA{transmute([]dvui.Color_PMA)pixels, 3, 2}, .Nearest)
	d := dvui.image_texture(source, .Linear)
	testing.expect(t, a != b && a != c && a != d && b != c && b != d && c != d)
	testing.expect_value(t, wt.backend.textures[c.handle][3], dvui.Color_PMA{200, 100, 0, 128})
	testing.expect_value(t, d.interpolation, dvui.Texture_Interpolation.Linear)

	// Memory reused for more images in one frame. What is already drawn must not change.
	e := dvui.image_texture(source, .Nearest, .Content)
	slice.fill(pixels, dvui.GRAY)
	f := dvui.image_texture(source, .Nearest, .Content)
	testing.expect(t, e != f)
	testing.expect_value(t, wt.backend.textures[e.handle][5], dvui.color_to_pma(dvui.AQUA))
	expect_pixels(&wt, f, pixels)
	dvui.window_end(&wt.window)

	// Textures which are not used disappear.
	for _ in 0 ..< 2 {
		assert(dvui.window_begin(&wt.window))
		dvui.window_end(&wt.window)
	}
	testing.expect_value(t, len(wt.backend.textures), 0)
	testing.expect_value(t, len(wt.window.images), 0)

	// A file changes at the same address and has another size.
	small, large := make_file(PIXELS, 3, 2, save_qoi), make_file(PIXELS, 2, 3, save_qoi)
	testing.expect_value(t, len(small), len(large))
	file := slice.clone(small, context.temp_allocator)
	testing.expect_value(t, get(&wt, file, .Content).width, 3)
	copy(file, large)
	testing.expect_value(t, get(&wt, file, .Content).width, 2)
	testing.expect_value(t, len(wt.backend.textures), 1)
}

@(test)
test_image_not_visible :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	g_source, g_init, g_opts = dvui.Image_Pixels{PIXELS, 3, 2}, {}, {}
	settle(&wt, image_frame)
	testing.expect_value(t, len(wt.backend.textures), 1)
	g_opts.rect = dvui.Rect{500, 0, 0, 0}
	settle(&wt, image_frame)
	run_frame(&wt, image_frame)
	run_frame(&wt, image_frame)
	testing.expect_value(t, len(wt.backend.textures), 0)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{500, 0, 3, 2})
	g_opts.rect = dvui.Rect{10, 0, 0, 0}
	settle(&wt, image_frame)
	testing.expect_value(t, len(wt.backend.draw_calls), 1)

	// Only a corner of the rotated image is visible.
	g_opts.rect = dvui.Rect{-52, 20, 0, 0}
	g_opts.min_size_content = dvui.Size{50, 50}
	settle(&wt, image_frame)
	testing.expect_value(t, len(wt.backend.draw_calls), 0)
	g_opts.rotation = math.PI / 4
	settle(&wt, image_frame)
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
}

@(test)
test_image_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	good := make_file(PIXELS, 3, 2, save_png)
	damaged := slice.clone(good, context.temp_allocator)
	damaged[len(damaged) - 20] ~= 1 // The header is correct.
	large := slice.clone(good, context.temp_allocator)
	copy(large[16:], []byte{0, 1, 0, 0, 0, 1, 0, 0}) // 65536x65536

	error_count: int
	context.logger = count_errors(&error_count)
	sources := []dvui.Image_Source {
		nil,
		[]byte{},
		[]byte{1, 2, 3},
		good[:20],
		damaged,
		large,
		dvui.Image_Pixels{PIXELS, 4, 2},
		dvui.Image_Pixels{PIXELS, -3, -2},
		dvui.Image_Pixels_PMA{{}, 0, 0},
	}
	for source, i in sources {
		for invalidation in dvui.Image_Invalidation {
			error_count = 0
			g_source, g_init, g_opts = source, {invalidation = invalidation}, {id_extra = i}
			// Each error is logged only once.
			for _ in 0 ..< 3 do run_frame(&wt, image_frame)
			testing.expectf(t, error_count == 1, "source %v with %v logged %v errors", i, invalidation, error_count)
			testing.expect_value(t, len(wt.backend.draw_calls), 0)
			testing.expect_value(t, len(wt.backend.textures), 0)
			g_source = dvui.Image_Pixels{PIXELS, 3, 2}
			for _ in 0 ..< 2 do run_frame(&wt, image_frame)
			g_source = dvui.Texture{}
			for _ in 0 ..< 2 do run_frame(&wt, image_frame)
		}
	}

	// The file is repaired at the same address.
	g_source, g_init = damaged, {invalidation = .Content}
	run_frame(&wt, image_frame)
	copy(damaged, good)
	run_frame(&wt, image_frame)
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
}

@(test)
test_texture_from_image :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	assert(dvui.window_begin(&wt.window))
	texture, ok := dvui.texture_from_image(make_file(PIXELS, 3, 2, save_png), .Nearest)
	dvui.window_end(&wt.window)
	testing.expect(t, ok)
	g_source, g_init, g_opts = texture, {}, {}
	settle(&wt, image_frame)
	run_frame(&wt, image_frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 3, 2})
	testing.expect_value(t, wt.backend.draw_calls[0].texture, texture)
	expect_pixels(&wt, texture, PIXELS)
}

@(test)
test_image_layout :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// The window is 200x100.
	expect_rect :: proc(
		wt: ^Widget_Test,
		size: dvui.Size,
		expand: dvui.Expand,
		shrink: Maybe(dvui.Image_Shrink),
		expected: dvui.Rect,
		loc := #caller_location,
	) {
		g_init = {shrink = shrink}
		g_opts = {
			expand           = expand,
			min_size_content = size,
			gravity_x        = 0.5,
			gravity_y        = 1,
		}
		settle(wt, image_frame, loc)
		testing.expect_value(wt.t, wt.wds[0].rect, expected, loc)
	}
	g_source = dvui.Image_Pixels{PIXELS, 3, 2}

	// Small images are enlarged only by expand.
	expect_rect(&wt, {40, 20}, .None, nil, {80, 80, 40, 20})
	expect_rect(&wt, {40, 20}, .None, .Cover, {80, 80, 40, 20})
	expect_rect(&wt, {40, 20}, .Both, nil, {0, 0, 200, 100})
	expect_rect(&wt, {40, 40}, .Ratio, nil, {50, 0, 100, 100})
	expect_rect(&wt, {40, 40}, .Both, .Cover, {0, -100, 200, 200})
	// Large ones depend on shrink.
	expect_rect(&wt, {400, 100}, .None, nil, {-100, 0, 400, 100})
	expect_rect(&wt, {400, 400}, .None, .Horizontal, {0, -300, 200, 400})
	expect_rect(&wt, {400, 400}, .None, .Vertical, {-100, 0, 400, 100})
	expect_rect(&wt, {400, 400}, .None, .Both, {0, 0, 200, 100})
	expect_rect(&wt, {400, 100}, .None, .Ratio, {0, 50, 200, 50})
	expect_rect(&wt, {400, 100}, .Ratio, nil, {0, 50, 200, 50})
	expect_rect(&wt, {400, 400}, .None, .Cover, {0, -100, 200, 200})
	expect_rect(&wt, {800, 200}, .Both, .Cover, {-100, 0, 400, 100})
	// The missing size is computed from the ratio of the image.
	expect_rect(&wt, {30, 0}, .None, nil, {85, 80, 30, 20})
	expect_rect(&wt, {0, 40}, .None, nil, {70, 60, 60, 40})

	// What does not fit is cropped.
	g_init, g_opts = {}, {
		rect             = dvui.Rect{10, 10, 20, 10},
		min_size_content = dvui.Size{40, 20},
	}
	settle(&wt, image_frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{10, 10, 40, 20})
	testing.expect_value(t, wt.backend.draw_calls[0].clip, dvui.Rect_Physical{10, 10, 20, 10})

	// Border and padding are around the image.
	g_init, g_opts = {uv = dvui.Rect{1, 0, -1, 1}}, {
		expand           = .Ratio,
		border           = dvui.rect_all(2),
		padding          = dvui.rect_all(3),
		margin           = dvui.rect_all(5),
		background       = true,
		min_size_content = dvui.Size{40, 40},
	}
	settle(&wt, image_frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 100, 100})
	testing.expect_value(t, dvui.widget_rect(&wt.wds[0], .Content), dvui.Rect{10, 10, 80, 80})
	calls := wt.backend.draw_calls[:]
	testing.expect_value(t, len(calls), 3)
	for v in calls[2].vertices do testing.expect_value(t, v.uv.x, 1 - (v.pos.x - 10) / 80)

	// A rotated image has only a background, which is rotated too.
	g_opts.rotation = math.PI / 2
	settle(&wt, image_frame)
	calls = wt.backend.draw_calls[:]
	testing.expect_value(t, len(calls), 2)
	testing.expect(t, calls[0].texture == nil && calls[1].texture != nil)
	for v, i in calls[0].vertices do testing.expect_value(t, v.pos, calls[1].vertices[i].pos)
}
