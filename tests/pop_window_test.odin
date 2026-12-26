package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:testing"

@(private = "file")
Pop_Test :: struct {
	using wt:   Widget_Test,
	pop:        dvui.Pop_Window_Init,
	opts:       dvui.Options,
	open:       bool,
	popped:     bool,
	rect:       dvui.Rect,
	shown:      bool, // Children were made in the last frame.
	os:         bool, // They were in a window of the operating system.
	recursive:  bool, // The window contains another one made by the same code.
	depth:      int,
	inner_ends: int,
}

@(private = "file")
pop_frame :: proc(wt: ^Widget_Test) {
	pt := container_of(wt, Pop_Test, "wt")
	pt.shown = false
	if !pt.open do return
	make :: proc(pt: ^Pop_Test) {
		init := pt.pop
		if pt.depth == 1 do init = {}
		if dvui.pop_window(init, pt.opts) {
			if pt.depth == 0 {
				pt.shown = true
				pt.os = dvui.current_window() != &pt.window
			}
			if pt.recursive && pt.depth == 0 {
				pt.depth = 1
				make(pt)
				pt.depth = 0
				pt.inner_ends += 1
			}
			if dvui.button("A", opts = {expand = .Both, data_out = &pt.wds[pt.depth]}) do pt.count += 1
		}
	}
	make(pt)
}

@(private = "file")
pop_test_init :: proc(pt: ^Pop_Test) {
	pt.open = true
	pt.pop = {
		title = "Title",
		open  = &pt.open,
	}
	pt.opts = {
		rect = dvui.Rect{20, 10, 160, 80},
	}
}

// Clicks on the button in the right top corner of the window whose content starts at y.
@(private = "file")
click_corner :: proc(w: ^dvui.Window, right, y: f32) {
	pos := dvui.Point_Physical{right - 13, y + 12}
	dvui.window_add_mouse_motion(w, pos)
	dvui.window_add_mouse_button(w, .Left, .Press, pos)
	dvui.window_add_mouse_button(w, .Left, .Release, pos)
}

@(test)
test_pop_window :: proc(t: ^testing.T) {
	pt: Pop_Test
	widget_test_begin(&pt, t)
	pop_test_init(&pt)
	w := &pt.window
	w.button_order = .Cancel_Ok
	settle(&pt, pop_frame)
	testing.expect(t, pt.shown && !pt.os)
	testing.expect_value(t, len(w.os_windows), 0)
	floating := pt.wds[0].rect_scale.r
	testing.expect_value(t, floating.x, 23)

	// The user moves it before it is changed.
	header := dvui.Point_Physical{60, 25}
	dvui.window_add_mouse_button(w, .Left, .Press, header)
	dvui.window_add_mouse_motion(w, header + {10, 5})
	dvui.window_add_mouse_button(w, .Left, .Release, header + {10, 5})
	settle(&pt, pop_frame)
	testing.expect_value(t, pt.wds[0].rect_scale.r.x, floating.x + 10)

	click_corner(w, 187, 18)
	testing.expect(t, run_frame(&pt, pop_frame))
	testing.expect(t, pt.shown && !pt.os)
	settle(&pt, pop_frame)
	testing.expect(t, pt.shown && pt.os)
	testing.expect_value(t, len(w.subwindows), 1)
	if !testing.expect_value(t, len(w.os_windows), 1) do return
	child := &w.os_windows[0].window
	backend := (^dvui_testing.Backend)(child.backend.data)
	testing.expect_value(t, backend.title, "Title")
	testing.expect_value(t, child.rect_pixels, dvui.Rect_Physical{0, 0, 160, 80})
	testing.expect_value(t, pt.wds[0].rect_scale.r.x, 0)
	mouse := dvui.Point_Physical{80, 60}
	dvui.window_add_mouse_button(child, .Left, .Press, mouse)
	dvui.window_add_mouse_button(child, .Left, .Release, mouse)
	settle(&pt, pop_frame)
	testing.expect_value(t, pt.count, 1)

	// It returns to the same place, although the other window has a different size.
	backend.pixel_size, backend.window_size = {300, 200}, {300, 200}
	settle(&pt, pop_frame)
	click_corner(child, 300, 0)
	testing.expect(t, run_frame(&pt, pop_frame))
	testing.expect(t, pt.os)
	// It is visible in the first frame.
	testing.expect(t, run_frame(&pt, pop_frame))
	testing.expect(t, pt.shown && !pt.os)
	testing.expect(t, len(pt.backend.draw_calls) > 0)
	testing.expect_value(t, len(w.os_windows), 0)
	settle(&pt, pop_frame)
	floating.x += 10
	floating.y += 5
	testing.expect_value(t, pt.wds[0].rect_scale.r, floating)
	testing.expect_value(t, w.focused_subwindow, w.subwindows[1])
}

@(test)
test_pop_window_close :: proc(t: ^testing.T) {
	pt: Pop_Test
	widget_test_begin(&pt, t)
	pop_test_init(&pt)
	pt.pop.popped = &pt.popped
	pt.pop.rect = &pt.rect
	pt.popped = true
	w := &pt.window
	w.zoom = 2
	settle(&pt, pop_frame)
	testing.expect(t, pt.os)
	if !testing.expect_value(t, len(w.os_windows), 1) do return
	// It has the same size in logical units.
	child := &w.os_windows[0].window
	testing.expect_value(t, child.rect_pixels, dvui.Rect_Physical{0, 0, 320, 160})
	testing.expect_value(t, child.rect, dvui.Rect{0, 0, 160, 80})
	w.zoom = 1

	// Children are made for the last time. The window stays a window of the operating system.
	dvui.window_add_close(child)
	testing.expect(t, run_frame(&pt, pop_frame))
	testing.expect(t, pt.shown && !pt.open && pt.popped)
	settle(&pt, pop_frame)
	testing.expect_value(t, len(w.os_windows), 0)
	pt.open = true
	settle(&pt, pop_frame)
	testing.expect(t, pt.os)

	// The application changes it. The position is remembered when the window is not shown.
	pt.rect = {5, 6, 100, 70}
	pt.popped = false
	settle(&pt, pop_frame)
	testing.expect(t, !pt.os)
	testing.expect_value(t, pt.wds[0].rect_scale.r.x, 5 + 3)
	pt.open = false
	settle(&pt, pop_frame)
	pt.open = true
	settle(&pt, pop_frame)
	testing.expect_value(t, pt.rect, dvui.Rect{5, 6, 100, 70})
	testing.expect_value(t, pt.wds[0].rect_scale.r.x, 5 + 3)

	// Without open the closing button makes it floating.
	pt.pop.open = nil
	pt.popped = true
	settle(&pt, pop_frame)
	if !testing.expect_value(t, len(w.os_windows), 1) do return
	dvui.window_add_close(&w.os_windows[0].window)
	testing.expect(t, run_frame(&pt, pop_frame))
	testing.expect(t, pt.shown && pt.os)
	settle(&pt, pop_frame)
	testing.expect(t, pt.shown && !pt.os && pt.open && !pt.popped)
}

@(test)
test_pop_window_errors :: proc(t: ^testing.T) {
	pt: Pop_Test
	widget_test_begin(&pt, t)
	pop_test_init(&pt)
	pt.pop.popped = &pt.popped
	w := &pt.window
	errors: int
	context.logger = count_errors(&errors)

	// The backend does not support more windows, so the button is not there.
	window_create := w.backend.window_create
	w.backend.window_create = nil
	pt.popped = true
	w.button_order = .Cancel_Ok
	settle(&pt, pop_frame)
	testing.expect(t, pt.shown && !pt.os && pt.popped)
	click_corner(w, 177, 13)
	settle(&pt, pop_frame)
	testing.expect(t, pt.shown && !pt.os && pt.popped)
	testing.expect_value(t, errors, 0)

	// The window cannot be created. It is floating already in the same frame.
	w.backend.window_create = proc(_: rawptr, _: dvui.Os_Window_Init) -> (backend: dvui.Backend, ok: bool) {return}
	run_frame(&pt, pop_frame)
	testing.expect(t, pt.shown && !pt.os && pt.open && !pt.popped)
	settle(&pt, pop_frame)
	testing.expect_value(t, errors, 1)
	testing.expect_value(t, len(w.os_windows), 0)

	// Skipped frames do not change anything.
	w.backend.window_create = window_create
	pt.popped = true
	settle(&pt, pop_frame)
	if !testing.expect_value(t, len(w.os_windows), 1) do return
	(^dvui_testing.Backend)(w.os_windows[0].window.backend.data).broken = true
	settle(&pt, pop_frame)
	testing.expect(t, !pt.shown && pt.open && pt.popped)
	testing.expect_value(t, len(w.os_windows), 1)
	testing.expect_value(t, errors, 1)
}

// The end of the block finds the right window.
@(test)
test_pop_window_recursive :: proc(t: ^testing.T) {
	pt: Pop_Test
	widget_test_begin(&pt, t)
	pop_test_init(&pt)
	pt.pop.popped = &pt.popped
	pt.recursive = true
	for popped in ([?]bool{true, false}) {
		pt.popped = popped
		settle(&pt, pop_frame)
		testing.expect_value(t, pt.os, popped)
		testing.expect_value(t, len(pt.window.subwindows), 1 if popped else 3)
	}
	testing.expect(t, pt.inner_ends > 0)
}

// The title is in the middle when buttons are on both sides.
@(test)
test_pop_window_header :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	wt.window.button_order = .Cancel_Ok
	frame :: proc(wt: ^Widget_Test) {
		open, popped := true, false
		if dvui.floating_window({}, {data_out = &wt.wds[0]}) {
			can_close, can_pop := wt.count & 1 != 0, wt.count & 2 != 0
			dvui.window_header("Title", &open if can_close else nil, popped = &popped if can_pop else nil)
		}
	}
	widths: [4]f32
	for &width, i in widths {
		// A widget which was not shown has a new state.
		for _ in 0 ..< 2 do run_frame(&wt, proc(_: ^Widget_Test) {})
		wt.count = i
		settle(&wt, frame)
		width = wt.wds[0].rect.w
	}
	testing.expect(t, widths[1] > widths[0] + 20)
	testing.expect_value(t, widths[2], widths[1])
	testing.expect_value(t, widths[3], widths[1])
}
