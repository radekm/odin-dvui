package tests

import "../dvui"
import "core:math/rand"
import "core:testing"

Color_Picker_Test :: struct {
	using wt:    Widget_Test,
	color:       dvui.Color,
	picker_init: dvui.Color_Picker_Init,
	changes:     int,
	wd:          dvui.Widget_Data,
}

color_picker_frame :: proc(wt: ^Widget_Test) {
	ct := container_of(wt, Color_Picker_Test, "wt")
	// The square is 100x100 and starts at 12, 12. Hue starts at 116, 12 or 12, 116 and it is 20 wide.
	if dvui.color_picker(&ct.color, ct.picker_init, {rect = dvui.Rect{10, 10, 0, 0}, data_out = &ct.wd}) do ct.changes += 1
}

@(deferred_in = color_picker_test_end)
color_picker_test_begin :: proc(ct: ^Color_Picker_Test, t: ^testing.T) {
	widget_test_init(ct, t)
	ct.backend.pixel_size, ct.backend.window_size = {400, 400}, {400, 400}
	settle(ct, color_picker_frame)
}

color_picker_test_end :: proc(ct: ^Color_Picker_Test, t: ^testing.T) {
	widget_test_end(ct, t, 1)
}

// Presses the first position, moves to the last one and releases there.
color_picker_drag :: proc(ct: ^Color_Picker_Test, from, to: dvui.Point_Physical) {
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, from)
	settle(ct, color_picker_frame)
	dvui.window_add_mouse_motion(&ct.window, to)
	dvui.window_add_mouse_button(&ct.window, .Left, .Release, to)
	settle(ct, color_picker_frame)
}

color_picker_key :: proc(ct: ^Color_Picker_Test, key: dvui.Key) {
	dvui.window_add_key(&ct.window, key, .Down)
	dvui.window_add_key(&ct.window, key, .Up)
	settle(ct, color_picker_frame)
}

@(test)
test_color_picker_mouse :: proc(t: ^testing.T) {
	for vertical in ([?]bool{false, true}) {
		ct := Color_Picker_Test {
			color = {0, 0, 0xff, 0x40},
			picker_init = {vertical = vertical, sliders = .None, no_hex = true},
		}
		color_picker_test_begin(&ct, t)
		testing.expect_value(t, ct.changes, 0)
		hue_at :: proc(vertical: bool, along: f32) -> dvui.Point_Physical {
			return {along, 126} if vertical else {126, along}
		}

		// The knob can be caught also outside of the square.
		color_picker_drag(&ct, {115, 9}, {62, 12})
		testing.expect_value(t, ct.color, dvui.Color{0x80, 0x80, 0xff, 0x40})
		testing.expect_value(t, ct.changes, 1)
		color_picker_drag(&ct, {62, 62}, {500, 62})
		testing.expect_value(t, ct.color, dvui.Color{0, 0, 0x80, 0x40})
		color_picker_drag(&ct, hue_at(vertical, 62), hue_at(vertical, 12 + 100.0 / 3))
		testing.expect_value(t, ct.color, dvui.Color{0, 0x80, 0, 0x40})
		// Both ends of the bar are red.
		color_picker_drag(&ct, hue_at(vertical, 20), hue_at(vertical, 500))
		testing.expect_value(t, ct.color, dvui.Color{0x80, 0, 0, 0x40})
		color_picker_drag(&ct, hue_at(vertical, 20), hue_at(vertical, 0))
		testing.expect_value(t, ct.color, dvui.Color{0x80, 0, 0, 0x40})
	}
}

@(test)
test_color_picker_keys :: proc(t: ^testing.T) {
	ct := Color_Picker_Test {
		color = dvui.RED,
		picker_init = {sliders = .None, no_hex = true},
	}
	color_picker_test_begin(&ct, t)
	color_picker_key(&ct, .Tab)
	color_picker_key(&ct, .Left)
	testing.expect_value(t, ct.color, dvui.Color{255, 13, 13, 255})
	color_picker_key(&ct, .Down)
	testing.expect_value(t, ct.color, dvui.Color{242, 12, 12, 255})
	color_picker_key(&ct, .Up)
	color_picker_key(&ct, .Right)
	color_picker_key(&ct, .Right)
	testing.expect_value(t, ct.color, dvui.RED)
	color_picker_key(&ct, .Tab)
	for _ in 0 ..< 10 do color_picker_key(&ct, .Down)
	testing.expect_value(t, ct.color, dvui.CYAN)
}

// Gray and black do not have any hue, so the last one is used when the color stops being gray.
@(test)
test_color_picker_keeps_hue :: proc(t: ^testing.T) {
	top_right := dvui.Point_Physical{112, 12}
	ct := Color_Picker_Test {
		color = dvui.LIME,
		picker_init = {sliders = .None, no_hex = true},
	}
	color_picker_test_begin(&ct, t)
	for gray in ([?]dvui.Color{dvui.BLACK, dvui.GRAY, dvui.WHITE}) {
		// Chosen by the application.
		ct.color = gray
		settle(&ct, color_picker_frame)
		testing.expect_value(t, ct.color, gray)
		color_picker_drag(&ct, {62, 62}, top_right)
		testing.expect_value(t, ct.color, dvui.LIME)
	}
	// Chosen by the user.
	color_picker_drag(&ct, {62, 62}, {12, 112})
	testing.expect_value(t, ct.color, dvui.BLACK)
	color_picker_drag(&ct, {62, 62}, top_right)
	testing.expect_value(t, ct.color, dvui.LIME)

	// Hue of gray can be changed even though the color stays the same.
	ct.color = dvui.GRAY
	settle(&ct, color_picker_frame)
	changes := ct.changes
	color_picker_drag(&ct, {126, 20}, {126, 12 + 200.0 / 3})
	testing.expect_value(t, ct.color, dvui.GRAY)
	testing.expect_value(t, ct.changes, changes)
	color_picker_drag(&ct, {62, 62}, top_right)
	testing.expect_value(t, ct.color, dvui.BLUE)

	// A black color keeps also saturation.
	ct.color = {0x80, 0x80, 0xff, 0xff}
	settle(&ct, color_picker_frame)
	ct.color = dvui.BLACK
	settle(&ct, color_picker_frame)
	color_picker_key(&ct, .Up)
	testing.expect_value(t, ct.color, dvui.Color{6, 6, 13, 255})
}

@(test)
test_color_picker_sliders :: proc(t: ^testing.T) {
	ct := Color_Picker_Test {
		color = {10, 20, 30, 40},
	}
	color_picker_test_begin(&ct, t)
	// The square, hue, three sliders and the text.
	for _ in 0 ..< 4 do color_picker_key(&ct, .Tab)
	color_picker_key(&ct, .Right)
	testing.expect_value(t, ct.color.rb, [2]u8{10, 30})
	testing.expect(t, ct.color.g > 20)
	testing.expect_value(t, ct.color.a, 40)
	color_picker_key(&ct, .Tab)
	color_picker_key(&ct, .Tab)
	// Transparency is neither shown nor changed.
	ct.color = {10, 20, 30, 40}
	settle(&ct, color_picker_frame)
	testing.expect_value(t, focused_text(&ct, color_picker_frame), "#0a141e")
	write :: proc(ct: ^Color_Picker_Test, text: string) {
		dvui.window_add_key(&ct.window, .A, .Down, COMMAND)
		dvui.window_add_text(&ct.window, text)
		settle(ct, color_picker_frame)
	}
	write(&ct, "#ff8000")
	testing.expect_value(t, ct.color, dvui.Color{0xff, 0x80, 0, 40})
	write(&ct, "#00000000")
	testing.expect_value(t, ct.color.a, 40)

	ct.picker_init = {
		alpha   = true,
		sliders = .HSV,
	}
	ct.color = {0, 0xff, 0, 0xff}
	settle(&ct, color_picker_frame)
	write(&ct, "#00ff0080")
	testing.expect_value(t, ct.color, dvui.Color{0, 0xff, 0, 0x80})
	// The slider with alpha is before the text.
	dvui.window_add_key(&ct.window, .Tab, .Down, SHIFT)
	settle(&ct, color_picker_frame)
	color_picker_key(&ct, .Right)
	testing.expect_value(t, ct.color, dvui.Color{0, 0xff, 0, 0x83})
	for _ in 0 ..< 2 {
		dvui.window_add_key(&ct.window, .Tab, .Down, SHIFT)
		settle(&ct, color_picker_frame)
	}
	for _ in 0 ..< 200 do dvui.window_add_key(&ct.window, .Left, .Repeat)
	settle(&ct, color_picker_frame)
	testing.expect_value(t, ct.color, dvui.Color{0xff, 0xff, 0xff, 0x83})
	color_picker_key(&ct, .Right)
	testing.expect_value(t, ct.color, dvui.Color{0xfc, 0xff, 0xfc, 0x83})
}

// Showing a color never changes it.
@(test)
test_color_picker_round_trip :: proc(t: ^testing.T) {
	ct: Color_Picker_Test
	color_picker_test_begin(&ct, t)
	for i in 0 ..< 200 {
		ct.color = transmute(dvui.Color)rand.uint32()
		ct.picker_init.sliders = dvui.Color_Picker_Sliders(i % 3)
		ct.picker_init.alpha = i % 2 == 0
		color := ct.color
		settle(&ct, color_picker_frame)
		testing.expect_value(t, ct.color, color)
		testing.expect_value(t, dvui.hsv_to_color(dvui.color_to_hsv(color)), color)
	}
	testing.expect_value(t, ct.changes, 0)
}

@(test)
test_color_picker_disabled :: proc(t: ^testing.T) {
	ct := Color_Picker_Test {
		color = dvui.RED,
		picker_init = {alpha = true},
	}
	color_picker_test_begin(&ct, t)
	color_picker_drag(&ct, {62, 62}, {62, 62})
	testing.expect(t, ct.color != dvui.RED && ct.window.focused != 0)

	ct.color, ct.changes = dvui.RED, 0
	ct.picker_init.disabled = true
	for sliders in dvui.Color_Picker_Sliders {
		ct.picker_init.sliders = sliders
		settle(&ct, color_picker_frame)
		// Goes through all its parts.
		r := ct.wd.rect
		for y := r.y + 5; y < r.y + r.h; y += 20 {
			for x := r.x + 5; x < r.x + r.w; x += 20 do color_picker_drag(&ct, {x, y}, {x + 5, y + 5})
		}
		color_picker_key(&ct, .Tab)
		color_picker_key(&ct, .Left)
		testing.expect_value(t, ct.window.focused, 0)
	}
	testing.expect_value(t, ct.color, dvui.RED)
	testing.expect_value(t, ct.changes, 0)
}
