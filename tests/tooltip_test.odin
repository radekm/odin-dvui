package tests

import "../dvui"
import "core:math/rand"
import "core:testing"
import "core:time"

@(private = "file")
Tooltip_Test :: struct {
	using wt: Widget_Test,
	settings: dvui.Tooltip_Init,
	opts:     dvui.Options,
	wide:     bool,
	first:    dvui.Widget_Data,
	second:   dvui.Widget_Data,
	tips:     [3]dvui.Widget_Data, // For first, second and nested one. Zero ID when it was not shown.
	inside:   dvui.Widget_Data,
	clicks:   int, // On the button inside.
}

@(private = "file", deferred_in = tooltip_test_end)
tooltip_test_begin :: proc(tt: ^Tooltip_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(tt, t, content_scale)
	tt.backend.pixel_size = {600, 400}
	tt.backend.window_size = {600, 400}
}

@(private = "file")
tooltip_test_end :: proc(tt: ^Tooltip_Test, t: ^testing.T, content_scale: f32) {
	widget_test_end(tt, t, content_scale)
}

@(private = "file")
tooltip_frame :: proc(wt: ^Widget_Test) {
	tt := container_of(wt, Tooltip_Test, "wt")
	tt.tips, tt.inside = {}, {}
	_ = dvui.button("First", opts = {rect = dvui.Rect{100, 100, 80, 30}, data_out = &tt.first})
	opts := tt.opts
	opts.data_out = &tt.tips[0]
	if dvui.floating_tooltip(tt.settings, opts) {
		if dvui.button("Inside", opts = {data_out = &tt.inside}) do tt.clicks += 1
		dvui.tooltip("Nested", {delay = 0}, {data_out = &tt.tips[2]})
		if tt.wide do dvui.spacer({min_size_content = dvui.Size{450, 10}})
	}
	_ = dvui.button("Second", opts = {rect = dvui.Rect{200, 100, 80, 30}, data_out = &tt.second})
	dvui.tooltip("Second tooltip", opts = {data_out = &tt.tips[1]})
}

// Makes more frames, so sizes are known. Time does not change except for the parameter.
@(private = "file")
tooltip_frames :: proc(tt: ^Tooltip_Test, wait: time.Duration = 0) {
	tt.backend.now += wait
	for _ in 0 ..< 8 do run_frame(tt, tooltip_frame)
}

@(private = "file")
tip_rect :: proc(tt: ^Tooltip_Test, tip: int) -> dvui.Rect_Physical {
	for s in tt.window.subwindows do if s.id == tt.tips[tip].id do return s.rect
	return {}
}

@(private = "file")
expect_tips :: proc(tt: ^Tooltip_Test, shown: [3]bool, loc := #caller_location) {
	for tip, i in tt.tips do testing.expectf(tt.t, (tip.id != 0) == shown[i], "Tooltip %v", i, loc = loc)
}

@(test)
test_tooltip_delay :: proc(t: ^testing.T) {
	tt: Tooltip_Test
	tooltip_test_begin(&tt, t)
	tooltip_frames(&tt)
	expect_tips(&tt, {})

	mouse_move(&tt, tt.first)
	tooltip_frames(&tt)
	expect_tips(&tt, {})
	assert(dvui.window_begin(&tt.window))
	tooltip_frame(&tt)
	wait := dvui.window_end(&tt.window).? or_else -1
	testing.expect(t, wait > 499 * time.Millisecond && wait < 501 * time.Millisecond)
	tooltip_frames(&tt, 490 * time.Millisecond)
	expect_tips(&tt, {})
	tooltip_frames(&tt, 20 * time.Millisecond)
	expect_tips(&tt, {0 = true})
	testing.expect(t, !run_frame(&tt, tooltip_frame))
	testing.expect_value(t, tt.window.focused, 0)

	// The next one appears immediately, also when there is a gap between widgets.
	tt.backend.now += 10 * time.Second
	dvui.window_add_mouse_motion(&tt.window, {190, 110})
	tooltip_frames(&tt)
	expect_tips(&tt, {})
	testing.expect_value(t, len(tt.window.subwindows), 1)
	mouse_move(&tt, tt.second)
	tooltip_frames(&tt, 200 * time.Millisecond)
	expect_tips(&tt, {1 = true})
	mouse_move(&tt, tt.first)
	tooltip_frames(&tt, 10 * time.Second)
	expect_tips(&tt, {0 = true})

	// But not after a long time.
	dvui.window_add_mouse_leave(&tt.window)
	tooltip_frames(&tt)
	expect_tips(&tt, {})
	testing.expect(t, !run_frame(&tt, tooltip_frame))
	mouse_move(&tt, tt.second)
	tooltip_frames(&tt, 400 * time.Millisecond)
	expect_tips(&tt, {})

	// Leaving the widget starts the delay again and no frame is planned.
	tooltip_frames(&tt, 400 * time.Millisecond)
	dvui.window_add_mouse_leave(&tt.window)
	tooltip_frames(&tt)
	testing.expect(t, !run_frame(&tt, tooltip_frame))
	mouse_move(&tt, tt.second)
	tooltip_frames(&tt, 400 * time.Millisecond)
	expect_tips(&tt, {})

	tt.window.tooltip_delay = 0
	tooltip_frames(&tt)
	expect_tips(&tt, {1 = true})
}

@(test)
test_tooltip_press :: proc(t: ^testing.T) {
	tt: Tooltip_Test
	tooltip_test_begin(&tt, t)
	tooltip_frames(&tt)
	for button in ([?]dvui.Mouse_Button{.Left, .Right}) {
		for shown in ([?]bool{true, false}) {
			mouse_move(&tt, tt.second)
			tooltip_frames(&tt)
			if shown do tooltip_frames(&tt, time.Second)
			expect_tips(&tt, {1 = shown})
			mouse_button(&tt, tt.second, .Press, button)
			tooltip_frames(&tt)
			expect_tips(&tt, {})
			mouse_button(&tt, tt.second, .Release, button)
			tooltip_frames(&tt, time.Second)
			expect_tips(&tt, {})
			testing.expect(t, !run_frame(&tt, tooltip_frame))
			dvui.window_add_mouse_leave(&tt.window)
			tooltip_frames(&tt)
			mouse_move(&tt, tt.second)
			tooltip_frames(&tt)
			tooltip_frames(&tt, time.Second)
			expect_tips(&tt, {1 = true})
			dvui.window_add_mouse_leave(&tt.window)
			tooltip_frames(&tt)
			tooltip_frames(&tt, time.Second)
		}
	}

	// Fingers do not show it.
	mouse_button(&tt, tt.first, .Press, .Touch_0)
	tooltip_frames(&tt)
	dvui.window_add_mouse_motion(&tt.window, dvui.rect_center(tt.second.rect_scale.r), .Touch_0)
	tooltip_frames(&tt)
	tooltip_frames(&tt, time.Second)
	mouse_button(&tt, tt.second, .Release, .Touch_0)
	tooltip_frames(&tt, time.Second)
	expect_tips(&tt, {})
}

@(test)
test_tooltip_interactive :: proc(t: ^testing.T) {
	for interactive in ([?]bool{false, true}) {
		tt: Tooltip_Test
		tooltip_test_begin(&tt, t, 1.3)
		tt.settings = {
			interactive = interactive,
			delay       = 0,
		}
		tooltip_frames(&tt)
		mouse_move(&tt, tt.first)
		tooltip_frames(&tt)
		expect_tips(&tt, {0 = true})

		// Go into the tooltip by small steps.
		for y := dvui.rect_center(tt.first.rect_scale.r).y; y < dvui.rect_center(tt.inside.rect_scale.r).y; y += 0.25 {
			dvui.window_add_mouse_motion(&tt.window, {dvui.rect_center(tt.inside.rect_scale.r).x, y})
			run_frame(&tt, tooltip_frame)
			if !interactive && tt.tips[0].id == 0 do break
			if !testing.expect(t, tt.tips[0].id != 0) do return
		}
		tooltip_frames(&tt)
		expect_tips(&tt, {0 = interactive, 2 = interactive})
		if !interactive do continue

		// Pressing the button inside closes only the nested one.
		mouse_click(&tt, tt.inside)
		tooltip_frames(&tt)
		testing.expect_value(t, tt.clicks, 1)
		testing.expect_value(t, tt.window.focused, tt.inside.id)
		expect_tips(&tt, {0 = true})

		// A captured mouse keeps it.
		mouse_button(&tt, tt.inside, .Press)
		run_frame(&tt, tooltip_frame)
		dvui.window_add_mouse_motion(&tt.window, {500, 300})
		tooltip_frames(&tt)
		expect_tips(&tt, {0 = true})
		dvui.window_add_mouse_button(&tt.window, .Left, .Release, {500, 300})
		tooltip_frames(&tt)
		expect_tips(&tt, {})
		testing.expect_value(t, tt.clicks, 1)
	}
}

@(test)
test_tooltip_position :: proc(t: ^testing.T) {
	for scale in ([?]f32{1, 1.25}) {
		tt: Tooltip_Test
		tooltip_test_begin(&tt, t, scale)
		tt.settings.delay = 0
		tooltip_frames(&tt)
		area := dvui.widget_rect_scale(&tt.first, .Border).r
		center := dvui.rect_center(area)
		dvui.window_add_mouse_motion(&tt.window, center)
		tooltip_frames(&tt)
		r := tip_rect(&tt, 0)
		testing.expect(t, r.w > 20 && r.h > 20)
		testing.expect(t, abs(r.x - area.x) <= 0.5 && abs(r.y - area.y - area.h) <= 0.5)

		tt.settings.position = .Right
		tooltip_frames(&tt)
		r = tip_rect(&tt, 0)
		testing.expect(t, abs(r.x - area.x - area.w) <= 0.5 && abs(r.y - area.y) <= 0.5)

		// It does not follow the mouse.
		tt.settings.position = .Mouse
		dvui.window_add_mouse_motion(&tt.window, center + 5)
		tooltip_frames(&tt)
		r = tip_rect(&tt, 0)
		testing.expect(t, abs(r.x - center.x - 10 * scale) <= 0.5 && abs(r.y + r.h - center.y + 10 * scale) <= 0.51)

		// Position from options in logical units of the whole window.
		tt.opts.rect = dvui.Rect{20, 200, 0, 0}
		tooltip_frames(&tt)
		r = tip_rect(&tt, 0)
		testing.expect_value(t, dvui.rect_top_left(r), dvui.Point_Physical{20, 200} * scale)

		// Wide tooltip is moved into the window.
		tt.opts.rect, tt.settings.position, tt.wide = nil, .Below, true
		tooltip_frames(&tt)
		r = tip_rect(&tt, 0)
		testing.expect(t, r.w >= 450 * scale && r.x + r.w <= 600)

		// The user never sees a wrong position.
		tt.window.tooltip_soon_until = 0
		dvui.window_add_mouse_leave(&tt.window)
		tooltip_frames(&tt, time.Second)
		dvui.window_add_mouse_motion(&tt.window, center)
		for _ in 0 ..< 8 {
			run_frame(&tt, tooltip_frame)
			seen := tip_rect(&tt, 0)
			testing.expect(t, dvui.rect_empty(seen) || seen == r)
		}
		testing.expect_value(t, tip_rect(&tt, 0), r)
	}
}

@(test)
test_tooltip_long_text :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.backend.pixel_size, wt.backend.window_size = {600, 400}, {600, 400}
	wt.window.tooltip_delay = 0
	wt.text = "This text is so long that it does not fit into one line and it must be broken into more of them. "
	frame :: proc(wt: ^Widget_Test) {
		wt.wds[1] = {}
		dvui.label("A", opts = {data_out = &wt.wds[0]})
		dvui.tooltip(wt.text, opts = {data_out = &wt.wds[1]})
	}
	settle(&wt, frame)
	mouse_move(&wt, wt.wds[0])
	seen: dvui.Rect_Physical
	for _ in 0 ..< 10 {
		more := run_frame(&wt, frame)
		if len(wt.window.subwindows) > 1 {
			r := wt.window.subwindows[1].rect
			testing.expect(t, dvui.rect_empty(seen) || r == seen)
			seen = r
		}
		if !more do break
	}
	testing.expect(t, wt.wds[1].id != 0)
	testing.expect(t, seen.w <= 420 && seen.h > 40)
}

@(test)
test_tooltip_of_previous_widget :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.backend.pixel_size, wt.backend.window_size = {600, 400}, {600, 400}
	wt.window.tooltip_delay = 0
	frame :: proc(wt: ^Widget_Test) {
		wt.count = -1
		show :: proc(wt: ^Widget_Test, index: int, loc := #caller_location) {
			if dvui.floating_tooltip({}, {id_extra = index}, loc) do wt.count = index
		}
		value := f32(0.5)
		if dvui.box({}, {data_out = &wt.wds[0]}) {
			dvui.label("In a box")
		}
		show(wt, 0)
		dvui.slider(&value, {disabled = true}, {data_out = &wt.wds[1]})
		if dvui.context_menu() do dvui.label("Menu")
		show(wt, 1)
		if dvui.focus_group() {
			dvui.label("Another")
			_ = dvui.button("In a group", opts = {data_out = &wt.wds[2]})
		}
		show(wt, 2)
		if dvui.floating_widget({}, {rect = dvui.Rect{300, 300, 50, 50}, data_out = &wt.wds[3]}) {}
		if dvui.box({}, {data_out = &wt.wds[4]}) {
			if dvui.text_layout() {
				dvui.text_add("Text ")
				dvui.text_tooltip("with a tooltip", "Tip")
			}
		}
	}
	settle(&wt, frame)
	for i in 0 ..< 4 {
		mouse_move(&wt, wt.wds[i])
		for _ in 0 ..< 6 do run_frame(&wt, frame)
		testing.expect_value(t, wt.count, i if i < 3 else -1)
	}
	r := wt.wds[4].rect_scale.r
	for shown in ([?]bool{false, true}) {
		dvui.window_add_mouse_motion(&wt.window, {r.x + (60 if shown else 12), r.y + 14})
		for _ in 0 ..< 6 do run_frame(&wt, frame)
		// One is the floating widget.
		testing.expect_value(t, len(wt.window.subwindows), 3 if shown else 2)
	}
}

@(test)
test_tooltip_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	frame :: proc(wt: ^Widget_Test) {
		if !wt.hidden {
			dvui.tooltip("No widget")
		} else {
			for i in 0 ..< 2 {
				dvui.label("A", opts = {id_extra = i})
				dvui.tooltip("Forgotten id_extra")
			}
		}
	}
	for _ in 0 ..< 3 do run_frame(&wt, frame)
	// The message and one parent.
	testing.expect_value(t, errors, 2)
	wt.hidden, errors = true, 0
	for _ in 0 ..< 3 do run_frame(&wt, frame)
	testing.expect_value(t, errors, 1)
}

// Compares it with a simple model during random events.
@(test)
test_tooltip_random :: proc(t: ^testing.T) {
	tt: Tooltip_Test
	tooltip_test_begin(&tt, t)
	tt.wide = true
	state := rand.create(1)
	context.random_generator = rand.default_random_generator(&state)
	tooltip_frames(&tt)
	pos := dvui.Point_Physical{-1, -1}
	over := -1
	start, soon_until: time.Duration
	soon, dismissed, shown: bool
	for step in 0 ..< 3000 {
		tt.backend.now += time.Duration(rand.int_max(400)) * time.Millisecond
		if !shown && rand.int_max(3) == 0 do tt.settings.interactive = !tt.settings.interactive
		pressed := false
		if rand.int_max(3) == 0 {
			pos = {90 + rand.float32() * 200, 90 + rand.float32() * 80}
			dvui.window_add_mouse_motion(&tt.window, pos)
		} else if rand.int_max(6) == 0 {
			button := dvui.Mouse_Button.Right
			dvui.window_add_mouse_button(&tt.window, button, .Press, pos)
			dvui.window_add_mouse_button(&tt.window, button, .Release, pos)
			pressed = true
		}
		in_tip := over == 0 && shown && tt.settings.interactive && dvui.rect_contains(tip_rect(&tt, 0), pos)
		run_frame(&tt, tooltip_frame)
		now := tt.window.frame_time
		if shown do soon_until = now + 300 * time.Millisecond

		new_over := -1
		for wd, i in ([?]^dvui.Widget_Data{&tt.first, &tt.second}) {
			area := dvui.widget_rect_scale(wd, .Border).r
			if i == over && i == 0 && shown && tt.settings.interactive do area = dvui.rect_outset_all(area, 1)
			if dvui.rect_contains(area, pos) do new_over = i
		}
		if in_tip do new_over = 0
		if new_over != over {
			over = new_over
			start, soon, dismissed, shown = now, now < soon_until, false, false
		}
		if over != -1 && pressed && !in_tip do dismissed = true
		if dismissed || over == -1 do shown = false
		else if soon || now - start >= 500 * time.Millisecond do shown = true
		testing.expectf(t, (tt.tips[0].id != 0) == (shown && over == 0), "Step %v", step)
		testing.expectf(t, (tt.tips[1].id != 0) == (shown && over == 1), "Step %v", step)
		if testing.failed(t) do return
	}
}

@(private = "file")
tooltip_touch :: proc(tt: ^Tooltip_Test, action: dvui.Mouse_Action, pos: dvui.Point_Physical, wait: time.Duration = 0) {
	if action == .Motion do dvui.window_add_mouse_motion(&tt.window, pos, .Touch_0)
	else do dvui.window_add_mouse_button(&tt.window, .Touch_0, action, pos)
	tooltip_frames(tt)
	if wait > 0 do tooltip_frames(tt, wait)
}

@(test)
test_tooltip_touch :: proc(t: ^testing.T) {
	SECOND :: dvui.Point_Physical{240, 115}
	FIRST :: dvui.Point_Physical{140, 115}
	tt: Tooltip_Test
	tooltip_test_begin(&tt, t)
	tooltip_frames(&tt)

	// Also when the mouse was over the widget before.
	mouse_move(&tt, tt.second)
	tooltip_frames(&tt)
	tooltip_touch(&tt, .Press, SECOND)
	expect_tips(&tt, {})
	assert(dvui.window_begin(&tt.window))
	tooltip_frame(&tt)
	wait := dvui.window_end(&tt.window).? or_else -1
	testing.expect(t, wait > 499 * time.Millisecond && wait < 501 * time.Millisecond)
	tooltip_frames(&tt, 490 * time.Millisecond)
	expect_tips(&tt, {})
	tooltip_frames(&tt, 20 * time.Millisecond)
	expect_tips(&tt, {1 = true})
	// It is above the widget.
	r := tip_rect(&tt, 1)
	testing.expect(t, r.h > 0 && r.y + r.h <= dvui.widget_rect_scale(&tt.second, .Border).r.y)

	// It stays while the finger is down and for a moment after it.
	tooltip_touch(&tt, .Motion, SECOND + {100, 50}, 10 * time.Second)
	expect_tips(&tt, {1 = true})
	tooltip_touch(&tt, .Release, SECOND + {100, 50}, 1400 * time.Millisecond)
	expect_tips(&tt, {1 = true})
	tooltip_frames(&tt, 200 * time.Millisecond)
	expect_tips(&tt, {})
	testing.expect(t, !run_frame(&tt, tooltip_frame))

	// Any touch hides it.
	tooltip_touch(&tt, .Press, SECOND, 600 * time.Millisecond)
	tooltip_touch(&tt, .Release, SECOND)
	expect_tips(&tt, {1 = true})
	tooltip_touch(&tt, .Press, {500, 300})
	expect_tips(&tt, {})
	tooltip_touch(&tt, .Release, {500, 300})

	// Moving or tapping does not show it.
	tooltip_touch(&tt, .Press, SECOND)
	tooltip_touch(&tt, .Motion, SECOND + {10, 0}, 600 * time.Millisecond)
	tooltip_touch(&tt, .Release, SECOND + {10, 0})
	expect_tips(&tt, {})

	// The interactive one stays and its widgets work.
	tt.settings.interactive = true
	tooltip_touch(&tt, .Press, FIRST, 600 * time.Millisecond)
	tooltip_touch(&tt, .Release, FIRST, 10 * time.Second)
	expect_tips(&tt, {0 = true})
	inside := dvui.rect_center(tt.inside.rect_scale.r)
	tooltip_touch(&tt, .Press, inside)
	tooltip_touch(&tt, .Release, inside)
	testing.expect_value(t, tt.clicks, 1)
	expect_tips(&tt, {0 = true})
	tooltip_touch(&tt, .Press, inside, 600 * time.Millisecond)
	tooltip_touch(&tt, .Release, inside)
	expect_tips(&tt, {0 = true, 2 = true})
	testing.expect_value(t, tt.clicks, 1)
	tooltip_touch(&tt, .Press, {500, 300})
	expect_tips(&tt, {})
}

// The finger does not click after showing the tooltip and context_menu has priority.
@(test)
test_tooltip_touch_priority :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		wt.wds[1], wt.wds[2] = {}, {}
		if dvui.box({}, {expand = .Both}) {
			if dvui.button("Button", opts = {data_out = &wt.wds[0]}) do wt.count += 1
			dvui.tooltip("Tooltip", opts = {data_out = &wt.wds[1]})
			if wt.hidden {
				if dvui.context_menu() do dvui.menu_item("Item", opts = {data_out = &wt.wds[2]})
			}
		}
	}
	for with_menu in ([?]bool{false, true}) {
		wt.hidden = with_menu
		for _ in 0 ..< 4 do run_frame(&wt, frame)
		mouse_button(&wt, wt.wds[0], .Press, .Touch_0)
		for _ in 0 ..< 4 do run_frame(&wt, frame)
		wt.backend.now += 600 * time.Millisecond
		for _ in 0 ..< 4 do run_frame(&wt, frame)
		mouse_button(&wt, wt.wds[0], .Release, .Touch_0)
		for _ in 0 ..< 4 do run_frame(&wt, frame)
		testing.expect_value(t, wt.wds[1].id != 0, !with_menu)
		testing.expect_value(t, wt.wds[2].id != 0, with_menu)
		testing.expect_value(t, wt.count, 0)
		wt.backend.now += 2 * time.Second
	}
}
