package tests

import "../dvui"
import "core:math"
import "core:math/linalg"
import "core:math/rand"
import "core:slice"
import "core:testing"

// Header of an image 20x10 with red, translucent green and blue. One byte is one unit.
@(private = "file")
HEADER :: []byte{'r', 'V', 1, 0x40, 20, 10, 3, 255, 0, 0, 255, 0, 255, 0, 128, 0, 0, 255, 255}

@(private = "file")
make_tvg :: proc(commands: ..[]byte) -> []byte {
	parts := make([dynamic][]byte, context.temp_allocator)
	append(&parts, HEADER)
	append(&parts, ..commands)
	append(&parts, []byte{0})
	return slice.concatenate(parts[:], context.temp_allocator)
}

// Sum of premultiplied colors of all triangles at p. Textures are sampled without interpolation.
@(private = "file")
color_at :: proc(wt: ^Widget_Test, p: dvui.Point_Physical) -> (color: [4]f32) {
	for call in wt.backend.draw_calls {
		for i := 0; i < len(call.indices); i += 3 {
			corners: [3]dvui.Vertex
			for &corner, j in corners do corner = call.vertices[call.indices[i + j]]
			a, b, c := corners[0].pos, corners[1].pos, corners[2].pos
			area := linalg.cross(b - a, c - a)
			if area == 0 do continue
			weights := [3]f32{linalg.cross(b - p, c - p), linalg.cross(c - p, a - p), linalg.cross(a - p, b - p)} / area
			if min(weights[0], weights[1], weights[2]) < 0 do continue
			uv: [2]f32
			at_p: [4]f32
			for corner, j in corners {
				uv += weights[j] * corner.uv
				for k in 0 ..< 4 do at_p[k] += weights[j] * f32(corner.col[k]) / 255
			}
			if texture, ok := call.texture.?; ok {
				x := int(clamp(uv.x * f32(texture.width), 0, f32(texture.width - 1)))
				y := int(clamp(uv.y * f32(texture.height), 0, f32(texture.height - 1)))
				pixel := wt.backend.textures[texture.handle][y * texture.width + x]
				for k in 0 ..< 4 do at_p[k] *= f32(pixel[k]) / 255
			}
			color += at_p
		}
	}
	return
}

@(private = "file")
expect_color :: proc(wt: ^Widget_Test, p: dvui.Point_Physical, expected: [4]f32, loc := #caller_location) {
	actual := color_at(wt, p)
	for i in 0 ..< 4 {
		if abs(actual[i] - expected[i]) < 0.03 do continue
		testing.expectf(wt.t, false, "color at %v is %v, not %v", p, actual, expected, loc = loc)
		return
	}
}

RED :: [4]f32{1, 0, 0, 1}
GREEN :: [4]f32{0, 0.5, 0, 0.5} // The one from HEADER.
BLUE :: [4]f32{0, 0, 1, 1}
EMPTY :: [4]f32{}

@(test)
test_tvg_commands :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// Units have 10 pixels.
	draw :: proc(wt: ^Widget_Test, commands: ..[]byte) {
		assert(dvui.window_begin(&wt.window))
		dvui.render_icon(make_tvg(..commands), {{0, 0, 200, 100}, 1}, dvui.BLACK, {original_colors = true})
		dvui.window_end(&wt.window)
	}

	// Fills. The polygon is an arrow, rects overlap and the path has a hole.
	draw(&wt, {1, 3, 0, 1, 1, 10, 9, 19, 1, 10, 4})
	expect_color(&wt, {100.1, 60.2}, RED)
	expect_color(&wt, {100.1, 20.2}, EMPTY)
	draw(&wt, {2, 1, 2, 1, 1, 9, 5, 5, 3, 10, 6})
	expect_color(&wt, {70.1, 45.2}, BLUE)
	expect_color(&wt, {120.1, 80.2}, BLUE)
	expect_color(&wt, {30.1, 80.2}, EMPTY)
	// Square from a line, horizontal and vertical lines. The hole is from arcs. One node changes the line width.
	hole := []byte{8, 5, 4, 0, 2, 12, 5, 4, 0, 2, 8, 5}
	draw(&wt, {3, 1, 0, 3, 1, 1, 1, 0, 1, 9, 17, 7, 19, 2, 1, 6}, hole)
	expect_color(&wt, {30.1, 50.2}, RED)
	expect_color(&wt, {100.1, 50.2}, EMPTY)
	expect_color(&wt, {100.1, 65.2}, EMPTY)
	expect_color(&wt, {100.1, 75.2}, RED)
	// Bézier curves and an ellipse rotated by 90 degrees.
	draw(&wt, {3, 0, 0, 2, 1, 9, 3, 1, 1, 19, 1, 19, 9, 7, 10, 7, 1, 9, 6})
	expect_color(&wt, {100.1, 40.2}, RED)
	expect_color(&wt, {20.1, 30.2}, EMPTY)
	draw(&wt, {3, 0, 0, 1, 6, 5, 5, 0, 2, 4, 90, 14, 5, 5, 0, 2, 4, 90, 6, 5})
	expect_color(&wt, {100.1, 32.2}, RED)
	expect_color(&wt, {100.1, 28.2}, EMPTY)
	expect_color(&wt, {135.1, 50.2}, RED)

	// Lines have round ends.
	draw(&wt, {4, 1, 1, 2, 2, 2, 18, 2, 10, 4, 10, 8})
	expect_color(&wt, {100.1, 20.2}, GREEN)
	expect_color(&wt, {12.1, 20.2}, GREEN)
	expect_color(&wt, {12.1, 12.2}, EMPTY)
	expect_color(&wt, {100.1, 60.2}, GREEN)
	draw(&wt, {5, 3, 1, 1, 2, 2, 18, 2, 18, 8, 2, 8})
	expect_color(&wt, {20.1, 50.2}, GREEN)
	expect_color(&wt, {100.1, 50.2}, EMPTY)
	draw(&wt, {6, 3, 1, 1, 2, 2, 18, 2, 18, 8, 2, 8})
	expect_color(&wt, {180.1, 50.2}, GREEN)
	expect_color(&wt, {20.1, 50.2}, EMPTY)
	// Only the first path is closed.
	draw(&wt, {7, 1, 1, 1, 2, 1, 2, 2, 0, 8, 2, 0, 8, 8, 6, 12, 2, 0, 18, 2, 0, 18, 8})
	expect_color(&wt, {50.1, 50.2}, GREEN)
	expect_color(&wt, {180.1, 50.2}, GREEN)
	expect_color(&wt, {150.1, 50.2}, EMPTY)

	// Fills with outlines.
	commands := [][]byte {
		{8, 3, 0, 2, 2, 2, 2, 18, 2, 18, 8, 2, 8},
		{9, 0, 0, 2, 2, 2, 2, 16, 6},
		{10, 0, 0, 2, 2, 3, 2, 2, 1, 18, 2, 8, 1, 2, 6},
	}
	for command in commands {
		draw(&wt, command)
		expect_color(&wt, {100.1, 50.2}, RED)
		expect_color(&wt, {100.1, 85.2}, BLUE)
		expect_color(&wt, {5.1, 50.2}, EMPTY)
	}
}

@(test)
test_tvg_header :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// Rect over the left half of the image. Numbers have 4 bits after the point.
	files := [][]byte {
		{'r', 'V', 1, 0x14, 32, 0, 16, 0, 1, 0x1f, 0, 2, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0},
		{
			'r', 'V', 1, 0xa4, 32, 0, 0, 0, 16, 0, 0, 0,
			1, 0, 0, 0xa0, 0x40, 0, 0, 0xc0, 0xbf, 0, 0, 0xc0, 0x7f, 0, 0, 0x80, 0x3f,
			2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0,
		},
	}
	for file in files {
		size, ok := dvui.tvg_size(file)
		testing.expect(t, ok)
		testing.expect_value(t, size, dvui.Size{32, 16})
		testing.expect(t, dvui.window_begin(&wt.window))
		dvui.render_icon(file, {{0, 0, 200, 100}, 1}, dvui.BLACK, {original_colors = true})
		dvui.window_end(&wt.window)
		expect_color(&wt, {50.1, 50.2}, RED)
		expect_color(&wt, {150.1, 50.2}, EMPTY)
	}

	// Zero is one more than the largest number.
	size, ok := dvui.tvg_size({'r', 'V', 1, 0x40, 0, 128, 0, 0})
	testing.expect(t, ok)
	testing.expect_value(t, size, dvui.Size{256, 128})
	for file in ([][]byte{{}, {'r'}, {'r', 'V', 2, 0x40, 1, 1}, {'r', 'V', 1, 0xc0, 1, 1}, {'r', 'V', 1, 0x40, 1}}) {
		_, ok = dvui.tvg_size(file)
		testing.expect(t, !ok)
	}
}

@(test)
test_icon_colors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	draw :: proc(
		wt: ^Widget_Test,
		tvg: []byte,
		init: dvui.Icon_Init,
		color: dvui.Paint = dvui.BLACK,
		rotation: f32 = 0,
	) {
		assert(dvui.window_begin(&wt.window))
		dvui.render_icon(tvg, {{0, 0, 200, 100}, 1}, color, init, rotation)
		dvui.window_end(&wt.window)
	}
	outlined := make_tvg({9, 0, 0, 2, 2, 2, 2, 16, 6})
	inside, border: dvui.Point_Physical = {100.1, 50.2}, {100.1, 80.2}
	draw(&wt, outlined, {}, dvui.LIME)
	expect_color(&wt, inside, {0, 1, 0, 1})
	expect_color(&wt, {100.1, 85.2}, {0, 1, 0, 1})
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
	draw(&wt, outlined, {stroke_color = dvui.RED}, dvui.LIME)
	expect_color(&wt, inside, {0, 1, 0, 1})
	expect_color(&wt, {100.1, 85.2}, {1, 0, 0, 1})
	draw(&wt, outlined, {original_colors = true, fill_color = dvui.TRANSPARENT})
	expect_color(&wt, inside, EMPTY)
	expect_color(&wt, border, BLUE)
	draw(&wt, outlined, {original_colors = true, stroke_width = 0})
	expect_color(&wt, {100.1, 78.2}, RED)
	expect_color(&wt, {100.1, 85.2}, EMPTY)

	// Gradient from red to blue between x 5 and 15.
	linear := make_tvg({0x42, 0, 5, 5, 15, 5, 0, 2, 0, 0, 20, 10})
	draw(&wt, linear, {original_colors = true})
	expect_color(&wt, {20.1, 50.2}, RED)
	expect_color(&wt, {100.1, 50.2}, {0.5, 0, 0.5, 1})
	expect_color(&wt, {180.1, 50.2}, BLUE)
	draw(&wt, linear, {original_colors = true}, rotation = math.PI)
	expect_color(&wt, {20.1, 50.2}, BLUE)
	// Diagonal gradient. Points on the line perpendicular to it have the same color.
	diagonal := make_tvg({0x42, 0, 0, 0, 10, 10, 0, 2, 0, 0, 20, 10})
	draw(&wt, diagonal, {original_colors = true})
	expect_color(&wt, {90.1, 10.2}, {0.5, 0, 0.5, 1})
	expect_color(&wt, {10.1, 90.2}, {0.5, 0, 0.5, 1})
	expect_color(&wt, {150.1, 90.2}, BLUE)
	// Radial gradient with the center at 10, 5 and radius 4.
	radial := make_tvg({0x82, 0, 10, 5, 10, 9, 0, 2, 0, 0, 20, 10})
	draw(&wt, radial, {original_colors = true})
	expect_color(&wt, {100.1, 50.2}, RED)
	expect_color(&wt, {120.1, 50.2}, {0.5, 0, 0.5, 1})
	expect_color(&wt, {145.1, 50.2}, BLUE)

	// Gradient instead of the color of text covers the whole icon.
	gradient := dvui.Gradient{stops = {{dvui.RED, 0}, {dvui.BLUE, 1}}}
	draw(&wt, outlined, {}, &gradient)
	expect_color(&wt, inside, {0.5, 0, 0.5, 1})
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
}

@(test)
test_icon_cache :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	draw :: proc(wt: ^Widget_Test, tvg: []byte, height: f32) {
		assert(dvui.window_begin(&wt.window))
		dvui.render_icon(tvg, {{0, 0, 2 * height, height}, 1}, dvui.BLACK, {original_colors = true})
		dvui.window_end(&wt.window)
	}
	tvg := make_tvg({2, 0, 0, 0, 0, 20, 10})
	draw(&wt, tvg, 99.5)
	draw(&wt, tvg, 99.8)
	testing.expect_value(t, len(wt.window.icons), 1)
	bounds := dvui.triangles_make(wt.backend.draw_calls[0].vertices, {}).bounds
	testing.expect(t, abs(bounds.w - 199.6 - 1) < 0.01 && abs(bounds.h - 99.8 - 1) < 0.01)
	expect_color(&wt, {50.1, 50.2}, RED)

	// Another image in the same memory.
	tvg[len(HEADER) + 2] = 2
	draw(&wt, tvg, 99.8)
	expect_color(&wt, {50.1, 50.2}, BLUE)
	testing.expect_value(t, len(wt.window.icons), 1)

	draw(&wt, tvg, 50)
	draw(&wt, tvg, 50)
	testing.expect_value(t, len(wt.window.icons), 1)
	assert(dvui.window_begin(&wt.window))
	dvui.window_end(&wt.window)
	assert(dvui.window_begin(&wt.window))
	dvui.window_end(&wt.window)
	testing.expect_value(t, len(wt.window.icons), 0)
}

@(test)
test_icon_damaged :: proc(t: ^testing.T) {
	context.random_generator = rand.default_random_generator()
	rand.reset(1)
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)

	tvg := make_tvg(
		{10, 0x40, 0, 0, 0, 9, 9, 0, 1, 2, 7, 1, 1, 0, 9, 1, 1, 8, 3, 1, 1, 5, 5, 9, 9},
		{4, 0, 2, 0, 5, 5},
		{4, 1, 9, 2, 6, 7, 7, 5, 0, 1, 3, 4, 30, 9, 9, 6},
	)
	// The error is logged only once. Nothing is drawn, not even parts before the error.
	for _ in 0 ..< 3 {
		assert(dvui.window_begin(&wt.window))
		dvui.icon(tvg)
		dvui.window_end(&wt.window)
		testing.expect_value(t, len(wt.backend.draw_calls), 0)
	}
	testing.expect_value(t, errors, 1)

	good := #load("../examples/icons/landscape.tvg")
	files := [][]byte {
		#load("../examples/icons/gear.tvg"),
		#load("../examples/icons/search.tvg"),
		#load("../examples/icons/trash.tvg"),
		good,
	}
	for i in 0 ..< 3000 {
		file := slice.clone(files[i % len(files)], context.temp_allocator)
		if i < 2 * len(good) {
			// All shorter files.
			file = slice.clone(good[:i / 2], context.temp_allocator)
		} else {
			for _ in 0 ..< 1 + rand.int_max(4) do file[rand.int_max(len(file))] = u8(rand.uint32())
		}
		assert(dvui.window_begin(&wt.window))
		dvui.icon(file, {original_colors = true}, {min_size_content = dvui.Size{h = 50}})
		dvui.window_end(&wt.window)
		for call in wt.backend.draw_calls {
			for v in call.vertices do testing.expect(t, v.pos - v.pos == {})
		}
		free_all(context.temp_allocator)
	}
	// Every shorter file has an error.
	testing.expect(t, errors > len(good))
}

@(test)
test_icon_widgets :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.text = string(make_tvg({2, 0, 0, 0, 0, 20, 10}))
	frame :: proc(wt: ^Widget_Test) {
		tvg := transmute([]byte)wt.text
		if dvui.box({dir = .Horizontal}) {
			dvui.icon(tvg, opts = {data_out = &wt.wds[0]})
			dvui.icon(tvg, opts = {min_size_content = dvui.Size{h = 8}, data_out = &wt.wds[1]})
			dvui.icon(tvg, opts = {min_size_content = dvui.Size{5, 8}, data_out = &wt.wds[2]})
		}
		size := dvui.Size{h = 10}
		red := dvui.Options{min_size_content = size, color_text = dvui.RED, data_out = &wt.wds[3]}
		if dvui.button_icon(tvg, opts = red) do wt.count += 1
		init := dvui.Button_Label_And_Icon_Init{icon_first = wt.hidden}
		if dvui.button_label_and_icon("A", tvg, init, {data_out = &wt.wds[4]}) do wt.count += 10
	}
	settle(&wt, frame)
	height := wt.wds[0].rect.h
	testing.expect(t, height > 5)
	testing.expect_value(t, wt.wds[0].rect.w, 2 * height)
	testing.expect_value(t, wt.wds[1].rect.w, 16)
	testing.expect_value(t, wt.wds[2].rect.w, 5)
	// Margin 4 and padding 4 on each side.
	testing.expect_value(t, wt.wds[3].rect.w, 20 + 16)
	testing.expect_value(t, wt.wds[3].rect.h, 10 + 16)

	icon_x :: proc(wt: ^Widget_Test) -> f32 {
		r := dvui.widget_rect_scale(&wt.wds[4], .Content).r
		for call in wt.backend.draw_calls {
			bounds := dvui.triangles_make(call.vertices, {}).bounds
			is_icon := call.texture == nil && bounds.y > r.y - 1 && bounds.h < r.h + 2 && bounds.w < r.w
			if is_icon do return bounds.x - r.x
		}
		return -1
	}
	testing.expect(t, icon_x(&wt) > 2)
	wt.hidden = true
	settle(&wt, frame)
	testing.expect(t, abs(icon_x(&wt)) < 1)

	mouse_click(&wt, wt.wds[3])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
	mouse_click(&wt, wt.wds[4])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 11)
}

@(test)
test_icon_ratio :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// A rectangle over the whole image 20x10.
	wt.text = string(make_tvg({2, 0, 0, 0, 0, 20, 10}))
	Case :: struct {
		space:    dvui.Size,
		opts:     dvui.Options,
		expected: dvui.Rect_Physical,
	}
	// The size of the icon is 40x20.
	cases := [?]Case {
		{{100, 50}, {}, {0, 0, 40, 20}},
		{{20, 50}, {}, {0, 0, 20, 10}},
		{{20, 50}, {gravity_y = 1}, {0, 40, 20, 10}},
		{{100, 10}, {expand = .Horizontal, gravity_x = 0.5}, {40, 0, 20, 10}},
		{{20, 50}, {expand = .Both, gravity_y = 0.5}, {0, 20, 20, 10}},
		{{100, 30}, {expand = .Both}, {0, 0, 100, 30}},
		{{60, 50}, {expand = .Ratio}, {0, 0, 60, 30}},
		{{20, 50}, {expand = .Ratio}, {0, 0, 20, 10}},
	}
	for c, i in cases {
		assert(dvui.window_begin(&wt.window))
		o := dvui.Options{id_extra = i, rect = dvui.Rect{0, 0, c.space.w, c.space.h}}
		if dvui.box({dir = .Horizontal}, o) {
			size := dvui.Options{min_size_content = dvui.Size{40, 20}}
			dvui.icon(transmute([]byte)wt.text, {}, dvui.options_override(size, c.opts))
		}
		dvui.window_end(&wt.window)
		b := dvui.triangles_make(wt.backend.draw_calls[0].vertices, {}).bounds
		// Edges have a fade of half a pixel.
		near := abs(b.x - c.expected.x) < 1 && abs(b.y - c.expected.y) < 1
		near &&= abs(b.w - c.expected.w) < 2 && abs(b.h - c.expected.h) < 2
		testing.expectf(t, near, "case %v: %v is not %v", i, b, c.expected)
	}
}
