package tests

import "../dvui"
import "core:math"
import "core:testing"

mouse_move :: proc(wt: ^Widget_Test, wd: dvui.Widget_Data) {
	dvui.window_add_mouse_motion(&wt.window, dvui.rect_center(wd.rect_scale.r))
}

mouse_button :: proc(
	wt: ^Widget_Test,
	wd: dvui.Widget_Data,
	action: dvui.Mouse_Action,
	button := dvui.Mouse_Button.Left,
) {
	dvui.window_add_mouse_button(&wt.window, button, action, dvui.rect_center(wd.rect_scale.r))
}

mouse_click :: proc(wt: ^Widget_Test, wd: dvui.Widget_Data) {
	mouse_button(wt, wd, .Press)
	mouse_button(wt, wd, .Release)
}

// Modifiers are released too.
press_key :: proc(wt: ^Widget_Test, key: dvui.Key, mods: dvui.Mods = {}) {
	dvui.window_add_key(&wt.window, key, .Down, mods)
	dvui.window_add_key(&wt.window, key, .Up)
}

// Three buttons next to each other. Clicks on them add 1, 10 and 100 to count.
buttons_frame :: proc(wt: ^Widget_Test) {
	if dvui.box({dir = .Horizontal}) {
		weight := 1
		for i in 0 ..< 3 {
			if dvui.button("A", opts = {id_extra = i, data_out = &wt.wds[i]}) do wt.count += weight
			weight *= 10
		}
	}
}

@(test)
test_mouse_click :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	settle(&wt, buttons_frame)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Arrow)

	mouse_move(&wt, wt.wds[1])
	testing.expect(t, !run_frame(&wt, buttons_frame))
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Hand)
	testing.expect_value(t, wt.count, 0)

	mouse_button(&wt, wt.wds[1], .Press)
	testing.expect(t, run_frame(&wt, buttons_frame))
	testing.expect_value(t, wt.count, 0)
	testing.expect_value(t, wt.window.focused, wt.wds[1].id)
	mouse_button(&wt, wt.wds[1], .Release)
	testing.expect(t, run_frame(&wt, buttons_frame))
	testing.expect_value(t, wt.count, 10)

	// More clicks in one frame are one click when the button is the same.
	mouse_click(&wt, wt.wds[0])
	mouse_click(&wt, wt.wds[2])
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 111)
	testing.expect_value(t, wt.window.focused, wt.wds[2].id)

	// Released outside, then pressed outside.
	mouse_button(&wt, wt.wds[0], .Press)
	mouse_button(&wt, wt.wds[1], .Release)
	mouse_button(&wt, {}, .Press)
	mouse_button(&wt, wt.wds[1], .Release)
	// Other mouse buttons do not click.
	mouse_button(&wt, wt.wds[1], .Press, .Right)
	mouse_button(&wt, wt.wds[1], .Release, .Right)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 111)

	dvui.window_add_mouse_leave(&wt.window)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Arrow)
}

@(test)
test_hidden_widget_loses_capture :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		if !wt.hidden do dvui.button("A", opts = {rect = dvui.Rect{0, 0, 50, 50}, data_out = &wt.wds[0]})
		if dvui.button("B", opts = {rect = dvui.Rect{100, 0, 50, 50}, data_out = &wt.wds[1]}) do wt.count += 1
	}
	settle(&wt, frame)
	mouse_button(&wt, wt.wds[0], .Press)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.pointers[0].captured_by, wt.wds[0].id)
	wt.hidden = true
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.pointers[0].captured_by, 0)
	mouse_click(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_touch :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	settle(&wt, buttons_frame)

	// Two fingers at once.
	mouse_button(&wt, wt.wds[0], .Press, .Touch_0)
	mouse_button(&wt, wt.wds[1], .Press, .Touch_1)
	run_frame(&wt, buttons_frame)
	mouse_button(&wt, wt.wds[0], .Release, .Touch_0)
	mouse_button(&wt, wt.wds[1], .Release, .Touch_1)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 11)

	// Nothing stays hovered after the release.
	hover_frame :: proc(wt: ^Widget_Test) {
		b := dvui.button_begin(opts = {min_size_content = dvui.Size{20, 20}, data_out = &wt.wds[3]})
		dvui.button_end(b)
		wt.hidden = b.hovered
	}
	settle(&wt, hover_frame)
	mouse_button(&wt, wt.wds[3], .Press, .Touch_0)
	run_frame(&wt, hover_frame)
	testing.expect(t, wt.hidden)
	mouse_button(&wt, wt.wds[3], .Release, .Touch_0)
	run_frame(&wt, hover_frame)
	testing.expect(t, !wt.hidden)
	settle(&wt, buttons_frame)

	// Small movement is still a click, but dragging is not.
	pos := dvui.rect_center(wt.wds[0].rect_scale.r)
	for offset in ([?]f32{2, 4}) {
		dvui.window_add_mouse_button(&wt.window, .Touch_0, .Press, pos)
		dvui.window_add_mouse_motion(&wt.window, pos + {offset, 0}, .Touch_0)
		dvui.window_add_mouse_button(&wt.window, .Touch_0, .Release, pos)
		run_frame(&wt, buttons_frame)
		testing.expect_value(t, wt.count, 12)
	}
}

@(test)
test_capture_and_hovering :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	// Bits of count say which widgets are hovered.
	frame :: proc(wt: ^Widget_Test) {
		hovers :: proc(wd: ^dvui.Widget_Data) -> bool {
			for &e in dvui.events() {
				ev, ok := e.kind.(dvui.Mouse_Event)
				if ok && ev.action == .Position && dvui.event_match(&e, wd) do return true
			}
			return false
		}
		wt.count = 0
		if dvui.box({}, {rect = dvui.Rect{0, 0, 80, 100}, data_out = &wt.wds[0]}) {
			dvui.button("A", opts = {data_out = &wt.wds[1]})
			if hovers(&wt.wds[0]) do wt.count |= 1
			if hovers(&wt.wds[1]) do wt.count |= 2
		}
		dvui.button("B", opts = {rect = dvui.Rect{100, 0, 0, 0}, data_out = &wt.wds[2]})
		if hovers(&wt.wds[2]) do wt.count |= 4
	}
	settle(&wt, frame)
	mouse_move(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 3)
	mouse_button(&wt, wt.wds[1], .Press)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 3)
	// The pressed button gets events also outside. The other one does not know about the mouse.
	mouse_move(&wt, wt.wds[2])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 2)
	mouse_button(&wt, wt.wds[2], .Release)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 4)
}

@(test)
test_clipped_widget_ignores_mouse :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		previous := dvui.clip({0, 0, 50, 100})
		defer dvui.clip_set(previous)
		if dvui.button("A", opts = {rect = dvui.Rect{0, 0, 150, 40}, data_out = &wt.wds[0]}) do wt.count += 1
	}
	settle(&wt, frame)
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 0)
	mouse_click(&wt, {rect_scale = {{20, 20, 0, 0}, 1}})
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_keyboard :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	settle(&wt, buttons_frame)
	w := &wt.window

	press_key(&wt, .Enter)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 0)

	// Focus moves before the next frame, so keys pressed later go to the new widget.
	press_key(&wt, .Tab)
	testing.expect(t, run_frame(&wt, buttons_frame))
	testing.expect_value(t, w.focused, wt.wds[0].id)
	press_key(&wt, .Enter)
	run_frame(&wt, buttons_frame)
	press_key(&wt, .Space)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 2)
	dvui.window_add_key(w, .Enter, .Repeat)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 2)

	// The mouse changes focus also for keys from the same frame.
	mouse_click(&wt, wt.wds[2])
	run_frame(&wt, buttons_frame)
	mouse_click(&wt, wt.wds[0])
	press_key(&wt, .Enter)
	wt.count = 0
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 1)

	// Other binds.
	w.keybinds[.Activate] = {{key = .S, control = true, shift = false}, {}}
	wt.count = 0
	for mods in ([]dvui.Mods{{}, {.Left_Shift, .Left_Control}, {.Right_Control, .Left_Alt}}) {
		press_key(&wt, .S, mods)
		press_key(&wt, .Enter)
		press_key(&wt, .Unknown)
		run_frame(&wt, buttons_frame)
	}
	testing.expect_value(t, wt.count, 1)
}

// Keys with modifiers are left for shortcuts of the application.
@(test)
test_keys_with_modifiers :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	settle(&wt, buttons_frame)
	mouse_click(&wt, wt.wds[1])
	settle(&wt, buttons_frame)
	wt.count = 0
	for mods in ([]dvui.Mods{{.Left_Control}, {.Right_Alt}, {.Left_Command}}) {
		for key in ([]dvui.Key{.Enter, .Space, .Tab, .Left, .Right}) do press_key(&wt, key, mods)
		run_frame(&wt, buttons_frame)
		testing.expect_value(t, wt.count, 0)
		testing.expect_value(t, wt.window.focused, wt.wds[1].id)
	}
	press_key(&wt, .Tab, {.Left_Shift})
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.window.focused, wt.wds[0].id)

	Values :: struct {
		using wt:  Widget_Test,
		fraction:  f32,
		number:    int,
		unhandled: int,
	}
	frame :: proc(wt: ^Widget_Test) {
		v := container_of(wt, Values, "wt")
		if dvui.scroll_area({info = &v.scroll}, {max_size_content = dvui.Size{100, 80}}) {
			dvui.slider(&v.fraction, opts = {data_out = &v.wds[0]})
			dvui.slider_entry(&v.number, opts = {data_out = &v.wds[1]})
			dvui.button("Button", opts = {data_out = &v.wds[2]})
			dvui.spacer({min_size_content = dvui.Size{10, 500}})
		}
		v.unhandled = 0
		for e in dvui.events() {
			ev, is_key := e.kind.(dvui.Key_Event)
			if is_key && ev.action == .Down && !e.handled do v.unhandled += 1
		}
	}
	v := Values {
		fraction = 0.5,
		number   = 50,
	}
	widget_test_begin(&v, t)
	settle(&v, frame)
	for i in 0 ..< 3 {
		press_key(&v, .Tab)
		settle(&v, frame)
		testing.expect_value(t, v.window.focused, v.wds[i].id)
		offset := v.scroll.offset
		for mods in ([]dvui.Mods{{.Left_Control}, {.Right_Alt}, {.Left_Command}}) {
			for key in ([]dvui.Key{.Left, .Right, .Up, .Down, .Page_Down, .Enter}) do press_key(&v, key, mods)
			run_frame(&v, frame)
			testing.expect_value(t, v.unhandled, 6)
			settle(&v, frame)
			testing.expect_value(t, v.scroll.offset, offset)
		}
	}
	testing.expect_value(t, v.fraction, 0.5)
	testing.expect_value(t, v.number, 50)
}

@(test)
test_zoom :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t, content_scale = 2)
	settle(&wt, buttons_frame)
	mods := dvui.Mods{.Left_Command} when ODIN_OS == .Darwin else dvui.Mods{.Left_Control}
	press_key(&wt, .Equal, mods)
	press_key(&wt, .Plus, mods)
	testing.expect(t, run_frame(&wt, buttons_frame))
	testing.expect_value(t, wt.window.zoom, 1.2)
	settle(&wt, buttons_frame)
	expect_near(t, wt.window.rect_scale.s, 2.4)
	expect_near(t, wt.window.rect.w, 200 / 2.4, 0.01)
	expect_near(t, wt.wds[0].rect_scale.s, 2.4)
	for _ in 0 ..< 30 {
		press_key(&wt, .Minus, mods)
		run_frame(&wt, buttons_frame)
	}
	settle(&wt, buttons_frame)
	testing.expect_value(t, wt.window.zoom, 0.3)
	wt.window.zoom = 100
	settle(&wt, buttons_frame)
	testing.expect_value(t, wt.window.zoom, 5)
}

@(test)
test_tab_order :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		order := [?]Maybe(int){nil, 2, 0, 1, nil, 2}
		for tab_index, i in order {
			r := dvui.Rect{f32(i % 3) * 60, f32(i / 3) * 50, 50, 40}
			dvui.button("A", opts = {id_extra = i, rect = r, tab_index = tab_index, data_out = &wt.wds[i]})
		}
	}
	settle(&wt, frame)
	expected := [?]int{3, 1, 5, 0, 4}
	for forward in ([?]bool{true, false}) {
		for _, i in expected {
			press_key(&wt, .Tab, {} if forward else {.Right_Shift})
			run_frame(&wt, frame)
			index := expected[i if forward else len(expected) - 1 - i]
			testing.expect_value(t, wt.window.focused, wt.wds[index].id)
		}
		press_key(&wt, .Tab, {} if forward else {.Right_Shift})
		run_frame(&wt, frame)
		testing.expect_value(t, wt.window.focused, 0)
	}
	// More keys in one frame.
	for _ in 0 ..< 3 do press_key(&wt, .Tab)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.focused, wt.wds[5].id)

	// A click outside of widgets removes focus, but Tab continues from the place of the click.
	mouse_click(&wt, {rect_scale = {{115, 20, 0, 0}, 1}})
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.focused, 0)
	press_key(&wt, .Tab)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.focused, wt.wds[1].id)
}

@(test)
test_arrows :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		for i in 0 ..< 6 {
			r := dvui.Rect{10 + f32(i % 3) * 60, f32(i / 3) * 50, 50, 40}
			dvui.button("A", opts = {id_extra = i, rect = r, data_out = &wt.wds[i]})
		}
	}
	settle(&wt, frame)
	press_key(&wt, .Right)
	run_frame(&wt, frame)
	testing.expect(t, wt.window.focused == wt.wds[0].id || wt.window.focused == wt.wds[3].id)

	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	steps := [?]struct {
		key:   dvui.Key,
		index: int,
	}{{.Right, 1}, {.Down, 4}, {.Right, 5}, {.Right, 5}, {.Up, 2}, {.Left, 1}, {.Left, 0}, {.Down, 3}}
	for step in steps {
		press_key(&wt, step.key)
		run_frame(&wt, frame)
		testing.expect_value(t, wt.window.focused, wt.wds[step.index].id)
	}
}

@(test)
test_events_without_frame :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	w := &wt.window
	settle(&wt, buttons_frame)
	mouse_button(&wt, wt.wds[0], .Press)
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, w.pointers[0].captured_by, wt.wds[0].id)

	begin := w.backend.begin
	w.backend.begin = proc(_: rawptr) -> bool {return false}
	mouse_button(&wt, wt.wds[0], .Release)
	dvui.window_add_text(w, "text")
	testing.expect(t, !dvui.window_begin(w))
	testing.expect_value(t, len(w.events), 0)
	testing.expect_value(t, w.arena.total_used, 0)

	w.backend.begin = begin
	mouse_click(&wt, wt.wds[1])
	run_frame(&wt, buttons_frame)
	testing.expect_value(t, wt.count, 10)
}

@(test)
test_button_states :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		b := dvui.button_begin({grayed = wt.count > 0, disabled = wt.count > 1}, {data_out = &wt.wds[0]})
		dvui.label("A", opts = b.content_options)
		dvui.button_end(b)
		wt.hidden = b.clicked
		// Colors which were used.
		wt.wds[1].options = b.content_options
	}
	theme := &wt.window.theme
	settle(&wt, frame)
	control := theme.styles[.Control]
	testing.expect_value(t, wt.wds[1].options.color_fill, nil)
	mouse_button(&wt, wt.wds[0], .Press)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.wds[1].options.color_fill, control.fill_press.?)
	mouse_button(&wt, wt.wds[0], .Release)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.wds[1].options.color_fill, control.fill_hover.?)
	testing.expect(t, wt.hidden)

	wt.count = 1
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect(t, wt.hidden)
	testing.expect_value(t, wt.wds[1].options.color_text, dvui.Color{0x70, 0x70, 0x70, 0xff})

	wt.count = 2
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect(t, !wt.hidden)
	testing.expect_value(t, wt.window.focused, 0)
	testing.expect_value(t, len(wt.window.tab_stops), 0)
}

// A button which stops processing events while it is pressed must not block other widgets.
@(test)
test_button_disabled_when_pressed :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		dvui.button("A", {disabled = wt.hidden}, {data_out = &wt.wds[0]})
		if dvui.button("B", opts = {data_out = &wt.wds[1]}) do wt.count += 1
	}
	settle(&wt, frame)
	mouse_button(&wt, wt.wds[0], .Press)
	run_frame(&wt, frame)
	wt.hidden = true
	run_frame(&wt, frame)
	// Other buttons do not end the capture.
	mouse_button(&wt, wt.wds[0], .Release, .Right)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.pointers[0].captured_by, wt.wds[0].id)
	mouse_button(&wt, wt.wds[0], .Release)
	testing.expect(t, run_frame(&wt, frame))
	testing.expect_value(t, wt.window.pointers[0].captured_by, 0)
	mouse_click(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_checkbox_and_radio :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		changed := dvui.checkbox(&wt.hidden, "Text", opts = {data_out = &wt.wds[0]})
		if changed do wt.text = "changed"
		for i in 0 ..< 2 {
			if dvui.radio(wt.count == i, "Text", opts = {id_extra = i, data_out = &wt.wds[1 + i]}) do wt.count = i
		}
		dvui.checkbox(&wt.hidden, opts = {data_out = &wt.wds[3]})
	}
	settle(&wt, frame)
	testing.expect(t, wt.wds[3].rect.w < wt.wds[0].rect.w)
	testing.expect_value(t, wt.text, "")
	// The center of the widget is in the text.
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect(t, wt.hidden)
	testing.expect_value(t, wt.text, "changed")
	press_key(&wt, .Space)
	run_frame(&wt, frame)
	testing.expect(t, !wt.hidden)

	for _ in 0 ..< 2 {
		mouse_click(&wt, wt.wds[2])
		run_frame(&wt, frame)
		testing.expect_value(t, wt.count, 1)
	}
	mouse_click(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 0)
}

@(test)
test_slider :: proc(t: ^testing.T) {
	Slider_Test :: struct {
		using wt: Widget_Test,
		values:   [2]f32,
		changed:  [2]bool,
	}
	st: Slider_Test
	widget_test_begin(&st, t)
	frame :: proc(wt: ^Widget_Test) {
		st := container_of(wt, Slider_Test, "wt")
		// Tracks are 100 pixels long and start at 12.
		st.changed[0] = dvui.slider(&st.values[0], opts = {rect = dvui.Rect{0, 0, 124, 24}, data_out = &st.wds[0]})
		vertical := dvui.Options{rect = dvui.Rect{150, 0, 24, 74}, data_out = &st.wds[1]}
		st.changed[1] = dvui.slider(&st.values[1], {vertical = true}, vertical)
	}
	settle(&st, frame)

	dvui.window_add_mouse_button(&st.window, .Left, .Press, {37, 12})
	testing.expect(t, run_frame(&st, frame))
	expect_near(t, st.values[0], 0.25)
	testing.expect_value(t, st.changed, [2]bool{true, false})
	dvui.window_add_mouse_motion(&st.window, {500, 90})
	run_frame(&st, frame)
	testing.expect_value(t, st.values, [2]f32{1, 0})
	dvui.window_add_mouse_button(&st.window, .Left, .Release, {500, 90})
	dvui.window_add_mouse_motion(&st.window, {50, 12})
	run_frame(&st, frame)
	testing.expect_value(t, st.values[0], 1)
	testing.expect(t, !st.changed[0])

	press_key(&st, .Left)
	dvui.window_add_key(&st.window, .Left, .Repeat)
	run_frame(&st, frame)
	expect_near(t, st.values[0], 0.9)
	testing.expect(t, st.changed[0])
	// Arrows in the other direction move focus.
	focused := st.window.focused
	press_key(&st, .Down)
	run_frame(&st, frame)
	expect_near(t, st.values[0], 0.9)
	testing.expect_value(t, st.window.focused, focused)

	dvui.window_add_mouse_button(&st.window, .Left, .Press, {162, 24.5})
	dvui.window_add_mouse_button(&st.window, .Left, .Release, {162, 24.5})
	run_frame(&st, frame)
	expect_near(t, st.values[1], 0.75)
	press_key(&st, .Up)
	run_frame(&st, frame)
	expect_near(t, st.values[1], 0.8)

	// NaN does not change by itself and does not request frames forever.
	st.values[0] = math.nan_f32()
	settle(&st, frame)
	testing.expect(t, !st.changed[0])
	dvui.window_add_mouse_button(&st.window, .Left, .Press, {37, 12})
	run_frame(&st, frame)
	expect_near(t, st.values[0], 0.25)
	testing.expect(t, st.changed[0])
}

@(test)
test_progress :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		calls := &wt.backend.draw_calls
		dvui.progress(0)
		testing.expect_value(wt.t, len(calls), 1)
		dvui.progress(0.5, {vertical = true, color_bar = dvui.RED})
		testing.expect_value(wt.t, len(calls), 3)
		testing.expect_value(wt.t, calls[2].vertices[0].col, dvui.Color_PMA{0xff, 0, 0, 0xff})
	})
}

@(test)
test_alignment :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t, content_scale = 2)
	frame :: proc(wt: ^Widget_Test) {
		alignment := dvui.alignment_begin()
		defer dvui.alignment_end(&alignment)
		for width, i in ([?]f32{10, 30, f32(wt.count)}) {
			if dvui.box({dir = .Horizontal}, {id_extra = i}) {
				dvui.spacer({min_size_content = dvui.Size{width, 5}})
				dvui.alignment_spacer(&alignment)
				dvui.spacer({min_size_content = dvui.Size{5, 5}, data_out = &wt.wds[i]})
			}
		}
	}
	for width in ([?]int{20, 40, 5}) {
		wt.count = width
		settle(&wt, frame)
		for wd in wt.wds[:3] do testing.expect_value(t, wd.rect.x, f32(max(30, width)))
	}
}

@(test)
test_wake :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	dvui.window_wake(&wt.window)
	testing.expect_value(t, wt.backend.wake_count, 1)
}

// Tab continues from the place where the focused widget was.
@(test)
test_tab_after_removal :: proc(t: ^testing.T) {
	Removal_Test :: struct {
		using wt: Widget_Test,
		missing:  bit_set[0 ..< 6],
		disabled: bool, // Missing buttons are shown, but disabled.
	}
	rt: Removal_Test
	widget_test_begin(&rt, t)
	frame :: proc(wt: ^Widget_Test) {
		rt := container_of(wt, Removal_Test, "wt")
		// The order for Tab is 1, 3, 5, 0, 2, 4.
		for i in 0 ..< 6 {
			if i in rt.missing && !rt.disabled do continue
			o := dvui.Options {
				id_extra  = i,
				tab_index = 1 if i % 2 == 1 else nil,
				rect      = dvui.Rect{f32(i % 3) * 60, f32(i / 3) * 50, 50, 40},
				data_out  = &wt.wds[i],
			}
			dvui.button("A", {disabled = i in rt.missing}, o)
		}
	}
	Case :: struct {
		first, second: bit_set[0 ..< 6], // Removed one after the other.
		backward:      bool,
		expected:      int,
	}
	// Button 5 has focus.
	cases := [?]Case {
		{{5}, {}, false, 0},
		{{5}, {}, true, 3},
		{{5, 0}, {}, false, 2},
		{{5}, {0}, false, 2},
		{{5}, {3}, true, 1},
		{{5}, {0, 2}, false, 4},
		// There is nothing in the direction, so it starts from the other end.
		{{0, 2, 4, 5}, {}, false, 1},
		{{1, 3, 5}, {}, true, 4},
	}
	for disabled in ([]bool{false, true}) do for c in cases {
		rt.missing, rt.disabled = {}, disabled
		settle(&rt, frame)
		mouse_click(&rt, rt.wds[5])
		settle(&rt, frame)
		testing.expect_value(t, rt.window.focused, rt.wds[5].id)
		rt.missing = c.first
		settle(&rt, frame)
		rt.missing += c.second
		settle(&rt, frame)
		press_key(&rt, .Tab, {.Left_Shift} if c.backward else {})
		run_frame(&rt, frame)
		testing.expectf(t, rt.window.focused == rt.wds[c.expected].id, "%v, disabled: %v", c, disabled)
	}
}

@(test)
test_label_click :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.label_click("A", opts = {data_out = &wt.wds[0]}) do wt.count += 1
		dvui.link("https://example.com", opts = {data_out = &wt.wds[1]})
		dvui.link("http://example.com/b", "B", opts = {data_out = &wt.wds[2]})
		// Labels are not clickable.
		dvui.label("C", opts = {data_out = &wt.wds[3]})
	}
	settle(&wt, frame)
	urls := &wt.backend.opened_urls

	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
	testing.expect_value(t, wt.window.focused, wt.wds[0].id)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Hand)
	press_key(&wt, .Enter)
	press_key(&wt, .Tab)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 2)
	testing.expect_value(t, wt.window.focused, wt.wds[1].id)

	// Links also react to the middle button.
	for button in ([?]dvui.Mouse_Button{.Middle, .Right}) {
		for wd in wt.wds[:3] {
			mouse_button(&wt, wd, .Press, button)
			mouse_button(&wt, wd, .Release, button)
			run_frame(&wt, frame)
		}
	}
	testing.expect_value(t, wt.count, 2)
	if testing.expect_value(t, len(urls), 2) {
		testing.expect_value(t, urls[0], "https://example.com")
		testing.expect_value(t, urls[1], "http://example.com/b")
	}

	mouse_click(&wt, wt.wds[3])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.focused, 0)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Arrow)
}

@(test)
test_url_open :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		for url in ([?]string{"http://a", "HTTPS://a/b?c://d"}) do testing.expect(wt.t, dvui.url_open(url))
		invalid := [?]string{"", "a", "http", "http://", "http:///a", "file:///etc/passwd", "://a", "xhttp://a", "mailto:a@b"}
		for url in invalid do testing.expectf(wt.t, !dvui.url_open(url), "%q was opened", url)
	})
	testing.expect_value(t, len(wt.backend.opened_urls), 2)
	testing.expect_value(t, errors, 9)
}

@(test)
test_mouse_is_finger :: proc(t: ^testing.T) {
	frame :: proc(wt: ^Widget_Test) {
		if dvui.button("A", opts = {data_out = &wt.wds[0]}) do wt.count += 1
		if wt.hidden do return
		if dvui.os_window({size = {100, 50}}) {
			if dvui.button("B", opts = {data_out = &wt.wds[1]}) do wt.count += 10
		}
	}
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.hidden = true
	w := &wt.window
	settle(&wt, frame)
	r := wt.wds[0].rect_scale.r
	pos := dvui.Point_Physical{r.x + r.w / 2, r.y + r.h / 2}
	// The setting changes while the button is pressed.
	dvui.window_add_mouse_button(w, .Left, .Press, pos)
	settle(&wt, frame)
	w.mouse_is_finger = true
	dvui.window_add_mouse_button(w, .Left, .Release, pos)
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 1)
	dvui.window_add_mouse_button(w, .Left, .Press, pos)
	testing.expect_value(t, w.last_pointer, dvui.Mouse_Button.Touch_9)
	run_frame(&wt, frame)
	w.mouse_is_finger = false
	dvui.window_add_mouse_button(w, .Left, .Release, pos)
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 2)
	for pointer in w.pointers do testing.expect(t, pointer.buttons == {} && pointer.captured_by == 0)

	// It cannot hover.
	w.mouse_is_finger = true
	testing.expect(t, !dvui.window_add_mouse_motion(w, pos))
	testing.expect_value(t, len(w.events), 0)

	// Windows made by os_window have the same setting.
	wt.hidden = false
	settle(&wt, frame)
	child := &w.os_windows[0].window
	r = wt.wds[1].rect_scale.r
	pos = {r.x + r.w / 2, r.y + r.h / 2}
	dvui.window_add_mouse_button(child, .Left, .Press, pos)
	testing.expect_value(t, child.last_pointer, dvui.Mouse_Button.Touch_9)
	dvui.window_add_mouse_button(child, .Left, .Release, pos)
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 12)
}
