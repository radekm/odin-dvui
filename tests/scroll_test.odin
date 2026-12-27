package tests

import "../dvui"
import "core:testing"
import "core:time"

// Items with height 20 in an area which covers the whole window. Count is the number of items and wds has
// the first ones.
items_frame :: proc(wt: ^Widget_Test) {
	wt.init.info = &wt.scroll
	if dvui.scroll_area(wt.init, {expand = .Both}) {
		for i in 0 ..< wt.count {
			wd: dvui.Widget_Data
			dvui.spacer({id_extra = i, min_size_content = dvui.Size{300, 20}, data_out = &wd})
			if i < len(wt.wds) do wt.wds[i] = wd
		}
	}
}

wheel :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, ticks: f32, dir := dvui.Direction.Vertical) {
	dvui.window_add_mouse_motion(&wt.window, pos)
	dvui.window_add_mouse_wheel(&wt.window, dir, ticks)
}

@(test)
test_scroll_info :: proc(t: ^testing.T) {
	info := dvui.Scroll_Info {
		viewport_size = {100, 50},
		virtual_size  = {80, 250},
	}
	testing.expect_value(t, dvui.scroll_max(info), 200)
	testing.expect_value(t, dvui.scroll_max(info, .Horizontal), 0)
	dvui.scroll_by_pages(&info, 1)
	testing.expect_value(t, info.offset, [2]f64{0, 50})
	offset, visible := dvui.scroll_fractions(info)
	testing.expect_value(t, offset, 0.25)
	testing.expect_value(t, visible, 0.2)
	offset, visible = dvui.scroll_fractions(info, .Horizontal)
	testing.expect_value(t, offset, 0)
	testing.expect_value(t, visible, 1)

	dvui.scroll_to(&info, max(f64))
	testing.expect_value(t, info.offset.y, 200)
	dvui.scroll_to_fraction(&info, 0.5)
	testing.expect_value(t, info.offset.y, 100)
	dvui.scroll_by(&info, -1000)
	testing.expect_value(t, info.offset.y, 0)

	// Empty space outside of the content makes the visible fraction smaller.
	info.offset.y = 250
	offset, visible = dvui.scroll_fractions(info)
	testing.expect_value(t, offset, 1)
	testing.expect_value(t, visible, f32(50) / 300)
	offset, visible = dvui.scroll_fractions({})
	testing.expect_value(t, offset, 0)
	testing.expect_value(t, visible, 1)
}

// Offsets in f32 would have a step of 64 units.
@(test)
test_scroll_info_large :: proc(t: ^testing.T) {
	info := dvui.Scroll_Info {
		viewport_size = {100, 50},
		virtual_size  = {100, 1_000_000_001},
	}
	dvui.scroll_to(&info, max(f64))
	testing.expect_value(t, info.offset.y, 999_999_951)
	dvui.scroll_to_fraction(&info, 1)
	testing.expect_value(t, info.offset.y, 999_999_951)
	for _ in 0 ..< 100 do dvui.scroll_by(&info, -0.25)
	testing.expect_value(t, info.offset.y, 999_999_926)
}

@(test)
test_scroll_area_bars :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.count = 4
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.viewport_size, dvui.Size{200, 100})
	testing.expect_value(t, wt.scroll.virtual_size, dvui.Scroll_Size{200, 80})
	testing.expect_value(t, wt.wds[0].rect.w, 200)

	// The horizontal bar takes space, so the vertical one is needed too.
	wt.count = 5
	wt.init.horizontal = .Auto
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.viewport_size, dvui.Size{190, 90})
	testing.expect_value(t, wt.scroll.virtual_size, dvui.Scroll_Size{300, 100})
	testing.expect_value(t, wt.wds[4].rect, dvui.Rect{0, 80, 300, 20})

	wt.init.vertical_bar = .Auto_Overlay
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.viewport_size, dvui.Size{200, 90})
	wt.init.horizontal_bar = .Hide
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.viewport_size, dvui.Size{200, 100})
	wt.init.vertical_bar = .Show
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.viewport_size, dvui.Size{190, 100})
	wt.init.vertical = .None
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.viewport_size, dvui.Size{200, 100})

	// Size of the content does not depend on children.
	wt.init.vertical = .Given
	wt.scroll.virtual_size.h = 1000
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.virtual_size.h, 1000)
}

@(test)
test_scroll_by_wheel :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.window.scroll_speed = 30
	wt.count = 10
	wt.init.horizontal = .Auto
	settle(&wt, items_frame)

	wheel(&wt, {50, 50}, 1)
	testing.expect(t, run_frame(&wt, items_frame))
	testing.expect_value(t, wt.scroll.offset, [2]f64{0, 30})
	testing.expect_value(t, wt.scroll.user_scroll, dvui.Point{0, 30})
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.user_scroll, dvui.Point{})
	testing.expect_value(t, wt.wds[2].rect_scale.r.y, 10)

	wheel(&wt, {50, 50}, 100)
	wheel(&wt, {50, 50}, 0.5, .Horizontal)
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset, [2]f64{15, 110})

	// Shift changes the direction.
	dvui.window_add_key(&wt.window, .Left_Shift, .Down, {.Left_Shift})
	wheel(&wt, {50, 50}, 1)
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset, [2]f64{45, 110})

	// Outside of the area.
	wheel(&wt, {-1, 50}, -1)
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset, [2]f64{45, 110})
}

@(test)
test_scroll_bar :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.count = 10
	settle(&wt, items_frame)

	// The knob is 50 high and the bar 100. Hold the knob under its center.
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, {195, 40})
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 0)
	dvui.window_add_mouse_motion(&wt.window, {50, 50})
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 20)
	testing.expect_value(t, wt.scroll.user_scroll.y, 20)
	// The place where the knob is held is remembered.
	run_frame(&wt, items_frame)
	run_frame(&wt, items_frame)
	dvui.window_add_mouse_motion(&wt.window, {50, 65})
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 50)
	dvui.window_add_mouse_motion(&wt.window, {50, 500})
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 100)
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, {50, 500})
	dvui.window_add_mouse_motion(&wt.window, {50, 0})
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 100)

	// Clicking outside of the knob scrolls by a page and gives focus to the area.
	wt.count = 20
	settle(&wt, items_frame)
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, {195, 95})
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, {195, 95})
	settle(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 200)
	press_key(&wt, .Page_Up)
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 100)
	press_key(&wt, .Down)
	press_key(&wt, .Down)
	press_key(&wt, .Up)
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 120)

	// The wheel over the bar.
	wt.window.scroll_speed = 10
	wheel(&wt, {195, 50}, -1)
	run_frame(&wt, items_frame)
	testing.expect_value(t, wt.scroll.offset.y, 110)
}

@(test)
test_scroll_by_finger :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		if dvui.scroll_area({info = &wt.scroll}, {expand = .Both}) {
			for i in 0 ..< 10 {
				o := dvui.Options{id_extra = i, min_size_content = dvui.Size{50, 28}, expand = .Horizontal}
				if dvui.button("A", opts = o) do wt.count += 1
			}
		}
	}
	settle(&wt, frame)
	maximum := dvui.scroll_max(wt.scroll)

	next_frame :: proc(wt: ^Widget_Test) {
		wt.backend.now += 10 * time.Millisecond
		run_frame(wt, frame)
	}
	// The button loses the finger and the area gets it.
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Press, {50, 90})
	next_frame(&wt)
	dvui.window_add_mouse_motion(&wt.window, {50, 85}, .Touch_0)
	next_frame(&wt)
	testing.expect_value(t, wt.scroll.offset.y, 0)
	dvui.window_add_mouse_motion(&wt.window, {50, 75}, .Touch_0)
	next_frame(&wt)
	testing.expect_value(t, wt.scroll.offset.y, 10)
	next_frame(&wt)
	testing.expect_value(t, wt.scroll.offset.y, 10)
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Release, {50, 75})
	next_frame(&wt)
	testing.expect(t, wt.scroll.offset.y > 10)
	testing.expect(t, wt.scroll.velocity.y > 0)

	// Another touch only stops the movement.
	previous := wt.scroll.offset.y
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Press, {50, 50})
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Release, {50, 50})
	next_frame(&wt)
	testing.expect_value(t, wt.scroll.offset.y, previous)
	testing.expect_value(t, wt.scroll.velocity, dvui.Point{})
	testing.expect_value(t, wt.count, 0)
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Press, {50, 50})
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Release, {50, 50})
	next_frame(&wt)
	testing.expect_value(t, wt.count, 1)

	// It can be pulled outside of the content and then it returns.
	dvui.scroll_to(&wt.scroll, max(f64))
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Press, {50, 90})
	dvui.window_add_mouse_motion(&wt.window, {50, 80}, .Touch_0)
	dvui.window_add_mouse_motion(&wt.window, {50, 5}, .Touch_0)
	next_frame(&wt)
	testing.expect_value(t, wt.scroll.offset.y, maximum + 20)
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Release, {50, 5})
	next_frame(&wt)
	testing.expect(t, wt.scroll.offset.y > maximum && wt.scroll.offset.y < maximum + 20)
	for _ in 0 ..< 10 do next_frame(&wt)
	testing.expect_value(t, wt.scroll.offset.y, maximum)
	testing.expect(t, !run_frame(&wt, frame))
}

@(test)
test_scroll_nested :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.window.scroll_speed = 10

	// The inner area is 60 high, starts at 80 and its button is at the end.
	frame :: proc(wt: ^Widget_Test) {
		wt.init.info = &wt.scroll
		if dvui.scroll_area({}, {expand = .Both, data_out = &wt.wds[0]}) {
			dvui.spacer({min_size_content = dvui.Size{50, 80}})
			if dvui.scroll_area(wt.init, {expand = .Horizontal, max_size_content = dvui.Size{100, 60}}) {
				dvui.spacer({min_size_content = dvui.Size{500, 100}, data_out = &wt.wds[1]})
				dvui.button("A", opts = {margin = dvui.Rect{}, data_out = &wt.wds[2]})
			}
			dvui.spacer({min_size_content = dvui.Size{50, 200}})
		}
	}
	settle(&wt, frame)
	inner_max := dvui.scroll_max(wt.scroll)

	// Tab scrolls both areas.
	press_key(&wt, .Tab)
	settle(&wt, frame)
	testing.expect_value(t, wt.window.focused, wt.wds[2].id)
	testing.expect_value(t, wt.scroll.offset.y, inner_max)
	r := wt.wds[2].rect_scale.r
	testing.expect_value(t, r.y + r.h, 100)

	// The wheel first scrolls the inner area.
	wheel(&wt, {50, 80}, -1)
	settle(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.y, inner_max - 10)
	testing.expect_value(t, wt.wds[2].rect_scale.r.y, r.y + 10)
	wheel(&wt, {50, 80}, 100)
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[2].rect_scale.r, r)
	wheel(&wt, {50, 80}, 1)
	settle(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.y, inner_max)
	testing.expect_value(t, wt.wds[2].rect_scale.r.y, r.y - 10)

	// Keys which the focused button does not use go to the inner area.
	press_key(&wt, .Up)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.y, inner_max - 20)

	// When the inner area scrolls only horizontally, the vertical movement of a finger scrolls the outer one.
	wt.init.vertical = .None
	wt.init.horizontal = .Auto
	wt.scroll.offset = {}
	settle(&wt, frame)
	y := wt.wds[1].rect_scale.r.y
	dvui.window_add_mouse_button(&wt.window, .Touch_0, .Press, {50, 60})
	dvui.window_add_mouse_motion(&wt.window, {48, 50}, .Touch_0)
	run_frame(&wt, frame)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.x, 2)
	testing.expect_value(t, wt.wds[1].rect_scale.r.y, y - 10)
}

@(test)
test_scroll_lock_visible :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	// Items from count to 30.
	frame :: proc(wt: ^Widget_Test) {
		wt.init.info = &wt.scroll
		if dvui.scroll_area(wt.init, {expand = .Both}) {
			for i in wt.count ..< 30 {
				o := dvui.Options{id_extra = i, min_size_content = dvui.Size{300, 20}}
				if i == 15 do o.data_out = &wt.wds[0]
				dvui.spacer(o)
			}
		}
		wt.init.lock_visible = false
	}
	wt.count = 10
	wt.init.horizontal = .Auto
	settle(&wt, frame)
	wt.scroll.offset = {30, 90}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect_scale.r.y, 10)

	for start in ([?]int{0, 5, 14}) {
		wt.count = start
		wt.init.lock_visible = true
		// Nothing jumps even in the frame with the change.
		run_frame(&wt, frame)
		testing.expect_value(t, wt.wds[0].rect_scale.r.y, 10)
		settle(&wt, frame)
		testing.expect_value(t, wt.wds[0].rect_scale.r.y, 10)
		testing.expect_value(t, wt.scroll.offset, [2]f64{30, f64(15 - start) * 20 - 10})
	}

	// It works at the end too.
	wt.count = 20
	settle(&wt, frame)
	dvui.scroll_to(&wt.scroll, max(f64))
	settle(&wt, frame)
	wt.count = 10
	wt.init.lock_visible = true
	settle(&wt, frame)
	testing.expect_value(t, wt.scroll.offset, [2]f64{30, 310})

	// Without the first visible item there is nothing to hold.
	dvui.scroll_to(&wt.scroll, 90)
	settle(&wt, frame)
	wt.count = 15
	wt.init.lock_visible = true
	testing.expect(t, run_frame(&wt, frame))
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect_scale.r.y, -90)
}

@(test)
test_scroll_expanded_child :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		if dvui.scroll_area({info = &wt.scroll}, {expand = .Both}) {
			dvui.spacer({min_size_content = dvui.Size{10, 30}})
			dvui.spacer({min_size_content = dvui.Size{10, f32(wt.count)}, expand = .Both, data_out = &wt.wds[0]})
			if wt.hidden do dvui.spacer()
		}
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 30, 200, 70})
	wt.count = 100
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 30, 190, 100})

	errors: int
	context.logger = count_errors(&errors)
	wt.hidden = true
	run_frame(&wt, frame)
	testing.expect(t, errors > 0)
}

@(test)
test_scroll_bar_alone :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.scroll = {
		viewport_size = {50, 40},
		virtual_size  = {100, 80},
	}
	frame :: proc(wt: ^Widget_Test) {
		vertical := dvui.Options{rect = dvui.Rect{150, 0, 10, 80}, data_out = &wt.wds[0]}
		dvui.scroll_bar(&wt.scroll, {vertical = true}, vertical)
		dvui.scroll_bar(&wt.scroll, opts = {rect = dvui.Rect{0, 90, 100, 10}, data_out = &wt.wds[1]})
	}
	settle(&wt, frame)
	// Knobs are 40 and 50 pixels long.
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, {155, 10})
	dvui.window_add_mouse_motion(&wt.window, {155, 30})
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, {155, 30})
	run_frame(&wt, frame)
	testing.expect_value(t, wt.scroll.offset, [2]f64{0, 20})
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, {25, 95})
	dvui.window_add_mouse_motion(&wt.window, {50, 95})
	run_frame(&wt, frame)
	testing.expect_value(t, wt.scroll.offset, [2]f64{25, 20})
}

// Areas smaller than the minimal size of their content must not need frames forever.
@(test)
test_scroll_small_areas :: proc(t: ^testing.T) {
	for with_grid in ([?]bool{false, true}) {
		wt: Widget_Test
		widget_test_begin(&wt, t)
		wt.hidden = with_grid
		frame :: proc(wt: ^Widget_Test) {
			if dvui.box({}, {rect = dvui.Rect{0, 0, 100, f32(wt.count) / 2}}) {
				if !wt.hidden {
					if dvui.scroll_area({}, {expand = .Both}) {}
				} else if dvui.grid({cols = 1, rows = 1}, {expand = .Both, border = dvui.Rect{}}) {
					if dvui.grid_header(0) do dvui.label("Header")
					if dvui.grid_cell(0, 0) do dvui.label("Cell")
				}
			}
		}
		for wt.count = 0; wt.count < 14; wt.count += 1 do settle(&wt, frame)
	}
}
