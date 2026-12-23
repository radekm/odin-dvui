package tests

import "../dvui"
import "core:math"
import "core:testing"

Slider_Entry_Test :: struct($T: typeid) {
	using wt:    Widget_Test,
	value:       T,
	slider_init: dvui.Slider_Entry_Init,
	changes:     int,
	wd:          dvui.Widget_Data,
}

slider_entry_frame :: proc($T: typeid) -> proc(wt: ^Widget_Test) {
	return proc(wt: ^Widget_Test) {
		st := container_of(wt, Slider_Entry_Test(T), "wt")
		// The content is 104x16 and it starts at 10, 10.
		o := dvui.Options {
			rect     = dvui.Rect{4, 4, 116, 28},
			data_out = &st.wd,
		}
		if dvui.slider_entry(&st.value, init = st.slider_init, opts = o) do st.changes += 1
		dvui.button("Button", opts = {rect = dvui.Rect{0, 50, 80, 40}})
	}
}

@(deferred_in = slider_entry_test_end)
slider_entry_test_begin :: proc(st: ^Slider_Entry_Test($T), t: ^testing.T) {
	widget_test_init(st, t)
	settle(st, slider_entry_frame(T))
}

slider_entry_test_end :: proc(st: ^Slider_Entry_Test($T), t: ^testing.T) {
	widget_test_end(st, t, 1)
}

// Drags from one position to another, relative to the center of the knob for the lowest value.
slider_entry_drag :: proc(st: ^Slider_Entry_Test($T), from, to: f32, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_button(&st.window, button, .Press, {18 + from, 18})
	run_frame(st, slider_entry_frame(T))
	dvui.window_add_mouse_motion(&st.window, {18 + to, 18}, button if button != .Left else .None)
	run_frame(st, slider_entry_frame(T))
	dvui.window_add_mouse_button(&st.window, button, .Release, {18 + to, 18})
	settle(st, slider_entry_frame(T))
}

@(test)
test_slider_entry_dragging :: proc(t: ^testing.T) {
	st: Slider_Entry_Test(f32)
	st.slider_init = {
		min = 10,
		max = 20,
	}
	slider_entry_test_begin(&st, t)
	testing.expect_value(t, dvui.widget_rect(&st.wd, .Content), dvui.Rect{10, 10, 104, 16})
	// The track is 88 pixels long.
	slider_entry_drag(&st, 0, 44)
	expect_near(t, st.value, 15)
	testing.expect_value(t, st.changes, 2) // 10 and 15.
	slider_entry_drag(&st, 44, 500)
	expect_near(t, st.value, 20)
	slider_entry_drag(&st, 44, -500)
	expect_near(t, st.value, 10)

	// Multiples are counted from the minimum, but the maximum can be reached.
	st.slider_init.interval = 3
	slider_entry_drag(&st, 0, 40)
	expect_near(t, st.value, 16)
	slider_entry_drag(&st, 0, 87)
	expect_near(t, st.value, 19)
	slider_entry_drag(&st, 0, 90)
	expect_near(t, st.value, 20)

	// Expected values are from formulas in DVUI: (exp(0.02 * distance) - 1) * base.
	st.slider_init = {
		min = 20,
	}
	slider_entry_drag(&st, 0, 50)
	expect_near(t, st.value, 21.71828)
	slider_entry_drag(&st, 0, -5)
	expect_near(t, st.value, 20)
	st.slider_init = {
		max = 0,
	}
	slider_entry_drag(&st, 0, 38)
	expect_near(t, st.value, -0.171828)
	st.slider_init = {
		max      = 0,
		interval = 0.05,
	}
	slider_entry_drag(&st, 0, 38)
	expect_near(t, st.value, -0.15)
	st.slider_init = {}
	st.value = -300
	slider_entry_drag(&st, 10, 60)
	expect_near(t, st.value, -282.8172)
	st.value = -300
	slider_entry_drag(&st, 60, 10)
	expect_near(t, st.value, -317.1828)
}

@(test)
test_slider_entry_integers :: proc(t: ^testing.T) {
	st: Slider_Entry_Test(u8)
	st.slider_init = {
		min = 0,
		max = 10,
	}
	slider_entry_test_begin(&st, t)
	slider_entry_drag(&st, 0, 39)
	testing.expect_value(t, st.value, 4)
	st.slider_init = {}
	slider_entry_drag(&st, 80, -500)
	testing.expect_value(t, st.value, 0)
	slider_entry_drag(&st, 0, 600)
	testing.expect_value(t, st.value, 255)

	frame := slider_entry_frame(u8)
	dvui.window_add_key(&st.window, .Right, .Down)
	settle(&st, frame)
	testing.expect_value(t, st.value, 255)
	st.value = 1
	for expected in ([?]u8{0, 0}) {
		dvui.window_add_key(&st.window, .Left, .Down)
		settle(&st, frame)
		testing.expect_value(t, st.value, expected)
	}

	// Large integers do not change only by clicking.
	big: Slider_Entry_Test(i64)
	big.value = max(i64) - 1
	slider_entry_test_begin(&big, t)
	slider_entry_drag(&big, 10, 10)
	testing.expect_value(t, big.value, max(i64) - 1)
	testing.expect_value(t, big.changes, 0)
}

@(test)
test_slider_entry_keys :: proc(t: ^testing.T) {
	st: Slider_Entry_Test(f32)
	st.slider_init = {
		min      = 0,
		max      = 1,
		interval = 0.1,
	}
	slider_entry_test_begin(&st, t)
	frame := slider_entry_frame(f32)
	dvui.window_add_key(&st.window, .Tab, .Down)
	settle(&st, frame)
	expected := [?]f32{0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1, 1}
	for value in expected {
		dvui.window_add_key(&st.window, .Right, .Repeat)
		settle(&st, frame)
		testing.expect_value(t, st.value, value)
	}
	testing.expect_value(t, st.changes, 10)
	st.value = 0.25
	dvui.window_add_key(&st.window, .Left, .Down)
	settle(&st, frame)
	expect_near(t, st.value, 0.15)
	st.slider_init.interval = 0
	dvui.window_add_key(&st.window, .Left, .Down)
	settle(&st, frame)
	expect_near(t, st.value, 0.1)

	// Without a limit it is a part of the value.
	st.slider_init = {}
	st.value = 200
	dvui.window_add_key(&st.window, .Right, .Down)
	settle(&st, frame)
	expect_near(t, st.value, 210)
	st.value = 0
	dvui.window_add_key(&st.window, .Left, .Down)
	settle(&st, frame)
	expect_near(t, st.value, -0.005)
}

@(test)
test_slider_entry_writing :: proc(t: ^testing.T) {
	st: Slider_Entry_Test(f32)
	st.slider_init = {
		min      = 0,
		max      = 100,
		interval = 10,
	}
	st.value = 1.23456
	slider_entry_test_begin(&st, t)
	frame := slider_entry_frame(f32)
	key :: proc(st: ^Slider_Entry_Test(f32), key: dvui.Key, mods: dvui.Mods = {}) {
		dvui.window_add_key(&st.window, key, .Down, mods)
		dvui.window_add_key(&st.window, key, .Up, mods)
		settle(st, slider_entry_frame(f32))
	}
	writes :: proc(st: ^Slider_Entry_Test(f32)) -> bool {
		return st.backend.text_input != nil
	}

	key(&st, .Tab)
	id, rect := st.wd.id, st.wd.rect
	testing.expect_value(t, st.window.focused, id)
	testing.expect(t, !writes(&st))
	key(&st, .Enter)
	testing.expect(t, writes(&st))
	testing.expect_value(t, st.wd.id, id)
	testing.expect_value(t, st.wd.rect, rect)
	// The whole text is selected and it has all digits. Nothing changes until it is confirmed.
	key(&st, .C, COMMAND)
	testing.expect_value(t, st.backend.clipboard, "1.23456")
	dvui.window_add_text(&st.window, "42x.5")
	settle(&st, frame)
	testing.expect_value(t, st.changes, 0)
	key(&st, .Enter)
	testing.expect(t, !writes(&st))
	testing.expect_value(t, st.value, 42.5)
	testing.expect_value(t, st.changes, 1)
	testing.expect_value(t, st.window.focused, id)

	key(&st, .Enter)
	dvui.window_add_text(&st.window, "7")
	key(&st, .Escape)
	testing.expect(t, !writes(&st))
	testing.expect_value(t, st.value, 42.5)
	testing.expect_value(t, st.window.focused, id)

	// Invalid text does not change anything and others are limited.
	key(&st, .Enter)
	dvui.window_add_text(&st.window, "1,5")
	key(&st, .Enter)
	testing.expect_value(t, st.value, 42.5)
	key(&st, .Enter)
	dvui.window_add_text(&st.window, "1e60")
	key(&st, .Enter)
	testing.expect_value(t, st.value, 100)

	// Leaving confirms it too.
	dvui.window_add_mouse_button(&st.window, .Left, .Press, {20, 18})
	dvui.window_add_mouse_button(&st.window, .Left, .Release, {20, 18})
	settle(&st, frame)
	testing.expect(t, !writes(&st))
	st.window.mods = COMMAND
	dvui.window_add_mouse_button(&st.window, .Left, .Press, {60, 18})
	dvui.window_add_mouse_button(&st.window, .Left, .Release, {60, 18})
	st.changes = 0
	settle(&st, frame)
	testing.expect_value(t, st.changes, 0)
	testing.expect(t, writes(&st))
	dvui.window_add_text(&st.window, "33")
	key(&st, .Tab)
	testing.expect(t, !writes(&st))
	testing.expect_value(t, st.value, 33)
	testing.expect_value(t, st.changes, 1)
	testing.expect(t, st.window.focused != id)
}

@(test)
test_slider_entry_touch :: proc(t: ^testing.T) {
	st: Slider_Entry_Test(int)
	st.slider_init = {
		min = 0,
		max = 88,
	}
	slider_entry_test_begin(&st, t)
	slider_entry_drag(&st, 10, 30, .Touch_0)
	testing.expect_value(t, st.value, 30)
	testing.expect_value(t, st.backend.text_input, nil)
	// A tap does not change the value.
	slider_entry_drag(&st, 60, 61, .Touch_0)
	testing.expect_value(t, st.value, 30)
	testing.expect(t, st.backend.text_input != nil)
}

@(test)
test_slider_entry_nan :: proc(t: ^testing.T) {
	st: Slider_Entry_Test(f64)
	st.value = math.nan_f64()
	slider_entry_test_begin(&st, t)
	testing.expect_value(t, st.changes, 0)
	slider_entry_drag(&st, 0, 50)
	testing.expect(t, st.value > 0 && st.value < 1)
}
