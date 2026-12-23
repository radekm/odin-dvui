package tests

import "../dvui"
import "core:testing"

// Rect of each part of the last ninepatch with its texture coordinates in pixels, in the order of drawing.
@(private = "file")
Part :: struct {
	r, uv: dvui.Rect,
}

@(private = "file")
drawn_parts :: proc(wt: ^Widget_Test) -> []Part {
	parts := make([dynamic]Part, context.temp_allocator)
	for call in wt.backend.draw_calls {
		texture := call.texture.? or_continue
		clear(&parts)
		size := [2]f32{f32(texture.width), f32(texture.height)}
		for i := 0; i < len(call.vertices); i += 4 {
			a, b := call.vertices[i], call.vertices[i + 2]
			d, uv, uv_d := b.pos - a.pos, a.uv * size, (b.uv - a.uv) * size
			append(&parts, Part{{a.pos.x, a.pos.y, d.x, d.y}, {uv.x, uv.y, uv_d.x, uv_d.y}})
		}
	}
	return parts[:]
}

@(private = "file")
expect_parts :: proc(wt: ^Widget_Test, expected: []Part, loc := #caller_location) {
	parts := drawn_parts(wt)
	testing.expect_value(wt.t, len(parts), len(expected), loc)
	if len(parts) != len(expected) do return
	for part, i in parts {
		for rects in ([2][2]dvui.Rect{{part.r, expected[i].r}, {part.uv, expected[i].uv}}) {
			a, b := rects[0], rects[1]
			if max(abs(a.x - b.x), abs(a.y - b.y), abs(a.w - b.w), abs(a.h - b.h)) < 0.001 do continue
			testing.expectf(wt.t, false, "part %v is %v, not %v", i, part, expected[i], loc = loc)
		}
	}
}

@(test)
test_ninepatch :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// The image has a different width and height.
	pixels: [20 * 10]dvui.Color
	ninepatch := dvui.Ninepatch {
		source = dvui.Image_Pixels{pixels[:], 20, 10},
		edge   = {4, 3, 2, 1},
	}
	draw :: proc(wt: ^Widget_Test, ninepatch: dvui.Ninepatch, rs: dvui.Rect_Scale) {
		assert(dvui.window_begin(&wt.window))
		dvui.render_ninepatch(ninepatch, rs)
		dvui.window_end(&wt.window)
	}

	draw(&wt, ninepatch, {{10, 20, 100, 50}, 1})
	expect_parts(
		&wt,
		{
			{{14, 23, 94, 46}, {4, 3, 14, 6}},
			{{14, 69, 94, 1}, {4, 9, 14, 1}},
			{{14, 20, 94, 3}, {4, 0, 14, 3}},
			{{108, 23, 2, 46}, {18, 3, 2, 6}},
			{{10, 23, 4, 46}, {0, 3, 4, 6}},
			{{108, 69, 2, 1}, {18, 9, 2, 1}},
			{{10, 69, 4, 1}, {0, 9, 4, 1}},
			{{108, 20, 2, 3}, {18, 0, 2, 3}},
			{{10, 20, 4, 3}, {0, 0, 4, 3}},
		},
	)

	// Edges have whole pixels and there are no gaps between parts.
	draw(&wt, ninepatch, {{10.4, 20, 100, 50}, 1.25})
	parts := drawn_parts(&wt)
	testing.expect_value(t, parts[0].r, dvui.Rect{15, 24, 92, 45})
	testing.expect_value(t, parts[8].r, dvui.Rect{10, 20, 5, 4})
	wt.window.snap_to_pixels = false
	draw(&wt, ninepatch, {{10, 20, 100, 50}, 1.25})
	testing.expect_value(t, drawn_parts(&wt)[8].r, dvui.Rect{10, 20, 5, 3.75})

	// There is a space only for corners, which show their outer parts.
	draw(&wt, ninepatch, {{0, 0, 3, 2}, 1})
	expect_parts(
		&wt,
		{
			{{1, 1, 2, 1}, {18, 9, 2, 1}},
			{{0, 1, 3, 1}, {0, 9, 3, 1}},
			{{1, 0, 2, 2}, {18, 0, 2, 2}},
			{{0, 0, 3, 2}, {0, 0, 3, 2}},
		},
	)

	// Without edges it is a stretched image.
	ninepatch.edge = {}
	draw(&wt, ninepatch, {{0, 0, 30, 30}, 1})
	expect_parts(&wt, {{{0, 0, 30, 30}, {0, 0, 20, 10}}})

	for rs in ([]dvui.Rect_Scale{{{}, 1}, {{0, 0, 10, 10}, 0}, {{500, 0, 10, 10}, 1}}) {
		draw(&wt, ninepatch, rs)
		testing.expect_value(t, len(wt.backend.draw_calls), 0)
	}
	draw(&wt, dvui.ninepatch_none, {{0, 0, 10, 10}, 1})
	testing.expect_value(t, len(wt.backend.draw_calls), 0)
}

@(test)
test_ninepatch_from_options_and_theme :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	assert(dvui.window_begin(&wt.window))
	defer dvui.window_end(&wt.window)
	a, b, c, d: dvui.Ninepatch
	none := &dvui.ninepatch_none
	theme := dvui.theme_adwaita_light
	expect_all :: proc(t: ^testing.T, o: dvui.Options, fill, hover, press: ^dvui.Ninepatch, loc := #caller_location) {
		testing.expect_value(t, dvui.options_ninepatch(o, .Fill), fill, loc)
		testing.expect_value(t, dvui.options_ninepatch(o, .Hover), hover, loc)
		testing.expect_value(t, dvui.options_ninepatch(o, .Press), press, loc)
	}
	expect_all(t, {theme = &theme}, none, none, none)
	expect_all(t, {theme = &theme, ninepatch_hover = &a}, none, &a, none)
	theme.styles[.Control].ninepatch_fill = &a
	theme.styles[.Control].ninepatch_press = &b
	expect_all(t, {theme = &theme}, none, none, none)
	expect_all(t, {theme = &theme, style = .Control}, &a, &a, &b)
	expect_all(t, {theme = &theme, style = .Control, ninepatch_fill = &c}, &c, &c, &c)
	expect_all(t, {theme = &theme, style = .Control, ninepatch_press = &d}, &a, &a, &d)
	expect_all(t, {theme = &theme, style = .Control, ninepatch_press = none}, &a, &a, none)
	expect_all(t, dvui.options_strip({theme = &theme, style = .Control, ninepatch_fill = &c}), none, none, none)
}

@(test)
test_windows_98 :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.window.theme = dvui.theme_windows_98
	button_frame :: proc(wt: ^Widget_Test) {
		if dvui.button("A", {no_focus_border = true}, {data_out = &wt.wds[0]}) do wt.count += 1
	}
	// The top left pixel of the ninepatch, which is drawn between the background and text.
	expect_corner :: proc(wt: ^Widget_Test, expected: dvui.Color, loc := #caller_location) {
		testing.expect_value(wt.t, len(wt.backend.draw_calls), 3, loc)
		texture, ok := wt.backend.draw_calls[1].texture.?
		testing.expect(wt.t, ok, loc = loc)
		testing.expect_value(wt.t, texture.interpolation, dvui.Texture_Interpolation.Nearest, loc)
		testing.expect_value(wt.t, wt.backend.textures[texture.handle][0], dvui.color_to_pma(expected), loc)
	}
	RAISED :: dvui.Color{0xcc, 0xcc, 0xcc, 0xff}
	settle(&wt, button_frame)
	expect_corner(&wt, RAISED)
	center := dvui.rect_center(wt.wds[0].rect_scale.r)
	dvui.window_add_mouse_motion(&wt.window, center)
	settle(&wt, button_frame)
	expect_corner(&wt, RAISED)
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, center)
	settle(&wt, button_frame)
	expect_corner(&wt, dvui.BLACK)
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, center)
	settle(&wt, button_frame)
	expect_corner(&wt, RAISED)
	testing.expect_value(t, wt.count, 1)
}
