package tests

import "../dvui"
import "core:math"
import "core:testing"

@(private = "file")
Rect :: dvui.Rect

@(private = "file")
move :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.None) {
	dvui.window_add_mouse_motion(&wt.window, pos, button)
}

@(private = "file")
press :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_button(&wt.window, button, .Press, pos)
}

@(private = "file")
release :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_button(&wt.window, button, .Release, pos)
}

@(test)
test_floating_window_initial_rect :: proc(t: ^testing.T) {
	for content_scale in ([?]f32{1, 2}) {
		wt: Widget_Test
		widget_test_init(&wt, t, content_scale)
		defer widget_test_end(&wt, t, content_scale)
		child :: proc() {
			dvui.spacer({min_size_content = dvui.Size{20, 10}, background = true})
		}
		// Children are 6 units smaller because of margin and border.
		frame :: proc(wt: ^Widget_Test) {
			if dvui.floating_window({}, {data_out = &wt.wds[0]}) do child()
			if dvui.floating_window({}, {rect = Rect{4, 6, 0, 0}, data_out = &wt.wds[1]}) do child()
			if dvui.floating_window({}, {rect = Rect{0, 0, 40, 0}, data_out = &wt.wds[2]}) do child()
			on := dvui.Floating_Window_Init {
				center_on = Rect{10, 10, 40, 30},
			}
			if dvui.floating_window(on, {data_out = &wt.wds[3]}) {
				child()
				// Centered on the window in which it is, but not exactly over it.
				if dvui.floating_window({}, {data_out = &wt.wds[4]}) do child()
			}
		}
		// Nothing is shown before sizes are known.
		testing.expect(t, run_frame(&wt, frame))
		testing.expect_value(t, len(wt.backend.draw_calls), 0)
		settle(&wt, frame)
		testing.expect(t, len(wt.backend.draw_calls) > 0)

		s := content_scale
		size := dvui.Size{200 / s, 100 / s}
		testing.expect_value(t, wt.wds[0].rect, Rect{size.w / 2 - 13, size.h / 2 - 8, 26, 16})
		testing.expect_value(t, wt.wds[1].rect, Rect{4, 6, 26, 16})
		testing.expect_value(t, wt.wds[1].rect_scale, dvui.Rect_Scale{{4 * s, 6 * s, 26 * s, 16 * s}, s})
		testing.expect_value(t, wt.wds[2].rect, Rect{size.w / 2 - 20, size.h / 2 - 8, 40, 16})
		testing.expect_value(t, wt.wds[3].rect, Rect{17, 17, 26, 16})
		testing.expect_value(t, wt.wds[4].rect, Rect{41, 34 if s == 2 else 41, 26, 16})
		// The last one which appeared.
		testing.expect_value(t, wt.window.focused_subwindow.id, wt.wds[4].id)
	}
}

@(test)
test_floating_window_moving :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if wt.hidden do return
		if dvui.floating_window({}, {rect = Rect{20, 20, 80, 50}, data_out = &wt.wds[0]}) {
			dvui.button("A", opts = {expand = .Horizontal, margin = dvui.rect_all(15), data_out = &wt.wds[1]})
		}
	}
	expect :: proc(wt: ^Widget_Test, r: Rect, loc := #caller_location) {
		run_frame(wt, frame)
		testing.expect_value(wt.t, wt.wds[0].rect, r, loc)
	}
	settle(&wt, frame)
	move(&wt, {60, 27})
	settle(&wt, frame)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Move)

	// A small movement does not move the window.
	press(&wt, {60, 27})
	expect(&wt, {20, 20, 80, 50})
	move(&wt, {62, 28})
	expect(&wt, {20, 20, 80, 50})
	move(&wt, {70, 32})
	expect(&wt, {30, 25, 80, 50})
	// Back to the start, and still dragging. The mouse is over the button, which does not react.
	move(&wt, {61, 27})
	expect(&wt, {21, 20, 80, 50})
	move(&wt, {61, 20})
	expect(&wt, {21, 13, 80, 50})
	// The top edge and a part of the window stay visible.
	move(&wt, {60, -50})
	expect(&wt, {20, 0, 80, 50})
	move(&wt, {-500, 500})
	expect(&wt, {-32, 76, 80, 50})
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Move)
	move(&wt, {500, 27})
	expect(&wt, {152, 20, 80, 50})
	move(&wt, {60, 27})
	release(&wt, {60, 27})
	expect(&wt, {20, 20, 80, 50})
	move(&wt, {100, 80})
	expect(&wt, {20, 20, 80, 50})

	// Everything in one frame.
	press(&wt, {60, 27})
	move(&wt, {80, 37})
	release(&wt, {80, 37})
	testing.expect(t, run_frame(&wt, frame))
	expect(&wt, {40, 30, 80, 50})
	testing.expect_value(t, wt.window.pointers[0].captured_by, 0)
	// Other buttons and widgets in the window do not move it.
	press(&wt, {80, 37}, .Right)
	move(&wt, {60, 27})
	release(&wt, {60, 27}, .Right)
	mouse_button(&wt, wt.wds[1], .Press)
	move(&wt, {60, 27})
	release(&wt, {60, 27})
	expect(&wt, {40, 30, 80, 50})

	// The second finger is ignored.
	press(&wt, {80, 47}, .Touch_0)
	press(&wt, {85, 47}, .Touch_1)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.pointers[2].captured_by, 0)
	move(&wt, {100, 47}, .Touch_1)
	expect(&wt, {40, 30, 80, 50})
	release(&wt, {100, 47}, .Touch_1)
	release(&wt, {80, 47}, .Touch_0)
	settle(&wt, frame)

	// Keyboard events which belong directly to the window are harmless.
	assert(dvui.window_begin(&wt.window))
	dvui.focus_set(wt.wds[0].id)
	frame(&wt)
	dvui.window_end(&wt.window)
	press_key(&wt, .A)
	run_frame(&wt, frame)

	// Without rect in Floating_Window_Init the position is forgotten.
	wt.hidden = true
	settle(&wt, frame)
	wt.hidden = false
	settle(&wt, frame)
	expect(&wt, {20, 20, 80, 50})
}

@(test)
test_floating_window_resizing :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	@(static) rect: Rect
	frame :: proc(wt: ^Widget_Test) {
		if dvui.floating_window({rect = &rect, no_resize = wt.hidden}, {data_out = &wt.wds[0]}) {
			// It is also in corners.
			if dvui.button("", opts = {expand = .Both, margin = Rect{}, data_out = &wt.wds[1]}) do wt.count += 1
		}
	}
	Case :: struct {
		from:     dvui.Point_Physical,
		cursor:   dvui.Cursor,
		bigger:   Rect, // After moving by {-10, -5}.
		smallest: Rect, // After moving far away.
	}
	START :: Rect{50, 30, 80, 50}
	// The bottom right corner is over the button, other places are in the margin.
	cases := [?]Case {
		{{125, 76}, .Resize_NW_SE, {50, 30, 70, 45}, {50, 30, 40, 10}},
		{{51, 31}, .Resize_NW_SE, {40, 25, 90, 55}, {90, 70, 40, 10}},
		{{51, 79}, .Resize_NE_SW, {40, 30, 90, 45}, {90, 30, 40, 10}},
		{{129, 31}, .Resize_NE_SW, {50, 25, 70, 55}, {50, 70, 40, 10}},
		{{51, 55}, .Resize_W_E, {40, 30, 90, 50}, {90, 30, 40, 50}},
		{{129, 55}, .Resize_W_E, {50, 30, 70, 50}, {50, 30, 40, 50}},
		{{90, 31}, .Resize_N_S, {50, 25, 80, 55}, {50, 70, 80, 10}},
		{{90, 79}, .Resize_N_S, {50, 30, 80, 45}, {50, 30, 80, 10}},
	}
	for c in cases {
		rect = START
		move(&wt, c.from)
		settle(&wt, frame)
		testing.expect_value(t, wt.wds[0].rect, START)
		testing.expect_value(t, wt.backend.cursor, c.cursor)
		press(&wt, c.from)
		run_frame(&wt, frame)
		testing.expect_value(t, rect, START)
		move(&wt, c.from + {-10, -5})
		run_frame(&wt, frame)
		testing.expect_value(t, rect, c.bigger)
		testing.expect_value(t, wt.wds[0].rect, c.bigger)
		testing.expect_value(t, wt.backend.cursor, c.cursor)
		far := c.from
		far.x += -300 if c.from.x > 90 else 300
		far.y += -300 if c.from.y > 55 else 300
		move(&wt, far)
		run_frame(&wt, frame)
		testing.expect_value(t, rect, c.smallest)
		move(&wt, c.from)
		release(&wt, c.from)
		settle(&wt, frame)
		testing.expect_value(t, rect, START)
	}
	testing.expect_value(t, wt.count, 0)

	// The top edge does not move the window when it cannot go higher.
	press(&wt, {90, 31})
	move(&wt, {90, -40})
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{50, 0, 80, 80})
	release(&wt, {90, -40})
	settle(&wt, frame)

	// A finger has larger edges.
	rect = START
	settle(&wt, frame)
	press(&wt, {102, 51}, .Touch_0)
	move(&wt, {112, 61}, .Touch_0)
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{50, 30, 90, 60})
	release(&wt, {112, 61}, .Touch_0)
	settle(&wt, frame)

	// Edges only move the window.
	wt.hidden = true
	rect = START
	settle(&wt, frame)
	press(&wt, {129, 79})
	move(&wt, {139, 74})
	release(&wt, {139, 74})
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{60, 25, 80, 50})
	mouse_click(&wt, wt.wds[1])
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_floating_window_auto_size :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	@(static) rect: Rect
	rect = {}
	// Text says what to do. Count is the size of the content.
	frame :: proc(wt: ^Widget_Test) {
		if wt.hidden do return
		f := dvui.floating_window_begin({rect = &rect}, {rect = Rect{10, 10, 0, 0}, data_out = &wt.wds[0]})
		dvui.spacer({min_size_content = dvui.size_all(f32(wt.count))})
		if wt.text == "fit" do dvui.floating_window_auto_size(f)
		if wt.text == "center" do dvui.floating_window_center(f)
		wt.text = ""
		dvui.floating_window_end(f)
	}
	wt.count = 30
	// It is not known until it can be shown.
	run_frame(&wt, frame)
	testing.expect_value(t, rect, Rect{})
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{10, 10, 36, 36})

	// The window keeps its size until it is requested.
	wt.count = 50
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{10, 10, 36, 36})
	wt.text = "fit"
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{10, 10, 56, 56})
	wt.count = 40
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{10, 10, 56, 56})
	wt.text = "center"
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{72, 22, 56, 56})

	// The rect is remembered and the application can change it.
	wt.hidden = true
	settle(&wt, frame)
	wt.hidden = false
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{72, 22, 56, 56})
	rect = {20, 10, 60, 0}
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{20, 10, 60, 46})

	// It is not larger than the operating system window. A smaller one moves it.
	wt.count = 1000
	wt.text = "fit"
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{20, 10, 200, 100})
	rect = {150, 70, 60, 30}
	settle(&wt, frame)
	wt.backend.pixel_size, wt.backend.window_size = {100, 50}, {100, 50}
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{52, 26, 60, 30})
	// Minimized.
	wt.backend.pixel_size, wt.backend.window_size = {}, {}
	settle(&wt, frame)
	testing.expect_value(t, rect, Rect{52, 26, 60, 30})
}

// The height of the wrapped text is known one frame later than the width of the window.
@(test)
test_floating_window_auto_size_of_text :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.floating_window({}, {rect = Rect{0, 0, 90, 0}, data_out = &wt.wds[0]}) {
			if dvui.text_layout({}, {expand = .Horizontal, data_out = &wt.wds[1]}) {
				dvui.text_add("Several words on more lines")
			}
		}
	}
	settle(&wt, frame)
	height := wt.window.ids.states[wt.wds[1].id].min_size.?.h
	testing.expect(t, height > 40)
	testing.expect_value(t, wt.wds[0].rect, Rect{55, math.round(50 - (height + 6) / 2), 90, height + 6})
}

@(test)
test_floating_window_click_raises :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.floating_window({}, {rect = Rect{1, 0, 80, 60}, data_out = &wt.wds[0]}) {
			if dvui.button("A", opts = {margin = dvui.rect_all(15), data_out = &wt.wds[1]}) do wt.count += 1
			// Partly under the second window.
			if dvui.floating_window({above_parent = true}, {rect = Rect{20, 60, 60, 40}, data_out = &wt.wds[2]}) {
				if dvui.button("B", opts = {data_out = &wt.wds[3]}) do wt.count += 10
			}
		}
		if dvui.floating_window({}, {rect = Rect{60, 0, 80, 100}, data_out = &wt.wds[4]}) {
			if dvui.button("C", opts = {margin = dvui.rect_all(15), data_out = &wt.wds[5]}) do wt.count += 100
		}
	}
	expect :: proc(wt: ^Widget_Test, order: [3]int, focused: int, loc := #caller_location) {
		settle(wt, frame)
		for i, index in order do testing.expect_value(wt.t, wt.window.subwindows[index + 1].id, wt.wds[i].id, loc)
		testing.expect_value(wt.t, wt.window.focused, wt.wds[focused].id if focused != 0 else 0, loc)
	}
	expect(&wt, {0, 2, 4}, 0)
	// The click is not lost.
	mouse_click(&wt, wt.wds[1])
	expect(&wt, {4, 0, 2}, 1)
	testing.expect_value(t, wt.count, 1)
	mouse_click(&wt, wt.wds[5])
	expect(&wt, {0, 2, 4}, 5)
	testing.expect_value(t, wt.count, 101)
	// The window which stays above its parent brings it too.
	mouse_click(&wt, wt.wds[3])
	expect(&wt, {4, 0, 2}, 3)
	testing.expect_value(t, wt.count, 111)

	// An empty place gives focus to the window and removes it from its widget.
	press(&wt, {130, 90})
	release(&wt, {130, 90})
	expect(&wt, {0, 2, 4}, 0)
	testing.expect_value(t, wt.window.focused_subwindow.id, wt.wds[4].id)
	press_key(&wt, .Tab)
	expect(&wt, {0, 2, 4}, 5)
	// Hovering does not do anything.
	mouse_move(&wt, wt.wds[1])
	expect(&wt, {0, 2, 4}, 5)
	// Widgets in the operating system window get focus back.
	press(&wt, {190, 90})
	release(&wt, {190, 90})
	settle(&wt, frame)
	testing.expect_value(t, wt.window.focused_subwindow, wt.window.subwindows[0])
}

@(test)
test_window_header :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	@(static) open: bool
	open = true
	frame :: proc(wt: ^Widget_Test) {
		if !open do return
		if dvui.floating_window({}, {rect = Rect{20, 10, 160, 80}, data_out = &wt.wds[0]}) {
			dvui.window_header("Title", &open, wt.text)
			if dvui.button("A", opts = {data_out = &wt.wds[1]}) do wt.count += 1
		}
	}
	// The window is 160 wide and the button is in the header, whose height is the same as its width.
	for order in dvui.Button_Order {
		wt.window.button_order = order
		open = true
		settle(&wt, frame)
		x: f32 = 23 + 13 if order == .Cancel_Ok else 177 - 13
		move(&wt, {x, 25})
		settle(&wt, frame)
		testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Hand)
		move(&wt, {200 - x, 25})
		settle(&wt, frame)
		testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Move)
		press(&wt, {x, 25})
		release(&wt, {x, 25})
		settle(&wt, frame)
		testing.expect(t, !open)
		testing.expect_value(t, len(wt.window.subwindows), 1)
	}

	open = true
	wt.text = "Text"
	settle(&wt, frame)
	mouse_click(&wt, wt.wds[1])
	settle(&wt, frame)
	testing.expect_value(t, wt.window.focused, wt.wds[1].id)
	// Only the header moves the window. It does not remove focus from the button.
	press(&wt, {120, 70})
	move(&wt, {130, 80})
	release(&wt, {130, 80})
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, Rect{20, 10, 160, 80})
	testing.expect_value(t, wt.window.focused, 0)
	mouse_click(&wt, wt.wds[1])
	settle(&wt, frame)
	press(&wt, {100, 25})
	move(&wt, {90, 20})
	release(&wt, {90, 20})
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, Rect{10, 5, 160, 80})
	testing.expect_value(t, wt.window.focused, wt.wds[1].id)
}

// The window is as wide as needed for the button and the title in the middle.
@(test)
test_window_header_min_size :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	@(static) open: bool
	open = true
	frame :: proc(wt: ^Widget_Test) {
		if dvui.floating_window({}, {data_out = &wt.wds[0]}) {
			dvui.window_header("Title", &open if wt.hidden else nil)
		}
	}
	title := proc(wt: ^Widget_Test) -> f32 {
		assert(dvui.window_begin(&wt.window))
		defer dvui.window_end(&wt.window)
		return dvui.font_text_size(wt.window.theme.font_heading, "Title").w + 12
	}(&wt)
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect.w, title + 6)
	wt.hidden = true
	wt.window.button_order = .Cancel_Ok
	both := [dvui.Button_Order]f32{}
	for order in dvui.Button_Order {
		wt.window.button_order = order
		// A widget which was not shown has a new state.
		run_frame(&wt, proc(_: ^Widget_Test) {})
		run_frame(&wt, proc(_: ^Widget_Test) {})
		settle(&wt, frame)
		both[order] = wt.wds[0].rect.w - 6 - title
	}
	testing.expect(t, both[.Ok_Cancel] > 20)
	testing.expect(t, abs(both[.Cancel_Ok] - 2 * both[.Ok_Cancel]) < 0.01)
}

@(test)
test_floating_window_modal :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.button("A", opts = {rect = Rect{0, 0, 40, 40}, data_out = &wt.wds[0]}) do wt.count += 1
		if wt.hidden do return
		if dvui.floating_window({modal = true}) {
			if dvui.button("B", opts = {data_out = &wt.wds[1]}) do wt.count += 10
		}
	}
	settle(&wt, frame)
	dimmed := false
	for call in wt.backend.draw_calls {
		bounds := dvui.triangles_make(call.vertices, call.indices).bounds
		if bounds == {0, 0, 200, 100} && call.vertices[0].col.a == 80 do dimmed = true
	}
	testing.expect(t, dimmed)
	mouse_click(&wt, wt.wds[0])
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 0)
	mouse_click(&wt, wt.wds[1])
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 10)
	wt.hidden = true
	settle(&wt, frame)
	mouse_click(&wt, wt.wds[0])
	settle(&wt, frame)
	testing.expect_value(t, wt.count, 11)
}
