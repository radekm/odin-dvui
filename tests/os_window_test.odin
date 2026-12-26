package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:testing"
import "core:time"

@(private = "file")
Windows_Test :: struct {
	using wt:    Widget_Test,
	open:        [3]bool,
	keep_open:   bool, // The first window refuses to close.
	clicks:      [3]int,
	nested:      bool, // The last window is in the first one.
	same_id:     bool,
	shown_count: int, // In the last frame.
}

@(private = "file")
windows_frame :: proc(wt: ^Widget_Test) {
	ot := container_of(wt, Windows_Test, "wt")
	ot.shown_count = 0
	window :: proc(ot: ^Windows_Test, i: int) {
		if !ot.open[i] do return
		titles := [?]string{"First", "Second", "Third"}
		init := dvui.Os_Window_Init {
			title = titles[i],
			open  = &ot.open[i],
			size  = {80, 60} if i == 0 else {},
		}
		if dvui.os_window(init, {id_extra = 0 if ot.same_id else i, padding = dvui.rect_all(5)}) {
			ot.shown_count += 1
			if dvui.button("Button", opts = {expand = .Both, data_out = &ot.wds[i]}) do ot.clicks[i] += 1
			if i == 0 {
				if ot.nested do window(ot, 2)
				if ot.keep_open do ot.open[0] = true
			}
		}
	}
	window(ot, 0)
	window(ot, 1)
	if !ot.nested do window(ot, 2)
	dvui.button("Main", opts = {expand = .Both, data_out = &ot.wds[7]})
}

@(private = "file")
backend_of :: proc(o: ^dvui.Os_Window) -> ^dvui_testing.Backend {
	return (^dvui_testing.Backend)(o.window.backend.data)
}

@(private = "file")
click :: proc(w: ^dvui.Window) {
	dvui.window_add_mouse_button(w, .Left, .Press, {30, 30})
	dvui.window_add_mouse_button(w, .Left, .Release, {30, 30})
}

@(test)
test_os_window :: proc(t: ^testing.T) {
	ot: Windows_Test
	widget_test_begin(&ot, t)
	w := &ot.window
	settle(&ot, windows_frame)
	testing.expect_value(t, len(w.os_windows), 0)

	ot.open = {true, true, false}
	w.zoom = 2
	settle(&ot, windows_frame)
	if !testing.expect_value(t, len(w.os_windows), 2) do return
	first, second := w.os_windows[0], w.os_windows[1]
	testing.expect_value(t, backend_of(first).title, "First")
	testing.expect_value(t, backend_of(second).title, "Second")
	testing.expect_value(t, first.window.rect_pixels, dvui.Rect_Physical{0, 0, 80, 60})
	testing.expect_value(t, second.window.rect_pixels, dvui.Rect_Physical{0, 0, 640, 480})
	// The zoom comes from the main window, but then it is separate.
	testing.expect_value(t, ot.wds[0].rect_scale, dvui.Rect_Scale{{10, 10, 60, 40}, 2})
	first.window.zoom = 1
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.wds[0].rect_scale, dvui.Rect_Scale{{5, 5, 70, 50}, 1})
	testing.expect_value(t, w.zoom, 2)
	testing.expect_value(t, second.window.zoom, 2)

	// Each window has its own mouse and keyboard focus.
	click(&second.window)
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.clicks, [3]int{0, 1, 0})
	testing.expect_value(t, second.window.focused, ot.wds[1].id)
	testing.expect_value(t, first.window.focused, 0)
	testing.expect_value(t, w.focused, 0)
	testing.expect_value(t, backend_of(second).cursor, dvui.Cursor.Hand)
	testing.expect_value(t, ot.backend.cursor, dvui.Cursor.Arrow)

	w.theme = dvui.theme_dracula
	w.keybinds[.Activate][0] = {key = .X}
	dvui.window_add_key(&second.window, .X, .Down)
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.clicks, [3]int{0, 2, 0})
	testing.expect_value(t, second.window.theme.name, dvui.theme_dracula.name)

	// The other window stays.
	ot.open[0] = false
	settle(&ot, windows_frame)
	testing.expect_value(t, len(w.os_windows), 1)
	testing.expect_value(t, w.os_windows[0], second)
	testing.expect_value(t, second.window.focused, ot.wds[1].id)

	// It is a new window.
	ot.open[0] = true
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.wds[0].rect_scale.s, 2)
}

@(test)
test_os_window_close :: proc(t: ^testing.T) {
	ot: Windows_Test
	widget_test_begin(&ot, t)
	w := &ot.window
	ot.open = true
	settle(&ot, windows_frame)

	dvui.window_add_close(&w.os_windows[1].window)
	// Children are made for the last time.
	testing.expect(t, run_frame(&ot, windows_frame))
	testing.expect_value(t, ot.shown_count, 3)
	testing.expect_value(t, ot.open, [3]bool{true, false, true})
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.shown_count, 2)
	testing.expect_value(t, len(w.os_windows), 2)

	ot.keep_open = true
	first := w.os_windows[0]
	dvui.window_add_close(&first.window)
	settle(&ot, windows_frame)
	testing.expect(t, ot.open[0])
	testing.expect_value(t, w.os_windows[0], first)
	// It is not closed later.
	ot.keep_open = false
	settle(&ot, windows_frame)
	testing.expect(t, ot.open[0])

	// Without open the button does nothing.
	frame :: proc(_: ^Widget_Test) {
		if dvui.os_window() do dvui.label("Label")
	}
	settle(&ot, frame)
	if !testing.expect_value(t, len(w.os_windows), 1) do return
	dvui.window_add_close(&w.os_windows[0].window)
	settle(&ot, frame)
	testing.expect_value(t, len(w.os_windows), 1)
}

@(test)
test_os_window_nested :: proc(t: ^testing.T) {
	ot: Windows_Test
	widget_test_begin(&ot, t)
	w := &ot.window
	ot.open = true
	ot.nested = true
	settle(&ot, windows_frame)
	testing.expect_value(t, len(w.os_windows), 2)
	if !testing.expect_value(t, len(w.os_windows[0].window.os_windows), 1) do return
	click(&w.os_windows[0].window.os_windows[0].window)
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.clicks, [3]int{0, 0, 1})

	// When the frame of the main window is skipped, all windows forget events, but they stay.
	click(&w.os_windows[0].window.os_windows[0].window)
	ot.backend.broken = true
	testing.expect(t, !dvui.window_begin(w))
	ot.backend.broken = false
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.clicks, [3]int{0, 0, 1})
	testing.expect_value(t, len(w.os_windows[0].window.os_windows), 1)

	// Only one window skips frames.
	backend_of(w.os_windows[0]).broken = true
	settle(&ot, windows_frame)
	testing.expect_value(t, ot.shown_count, 1)
	testing.expect_value(t, len(w.os_windows), 2)
	testing.expect_value(t, len(w.os_windows[0].window.os_windows), 1)

	backend_of(w.os_windows[0]).broken = false
	ot.open[0] = false
	settle(&ot, windows_frame)
	testing.expect_value(t, len(w.os_windows), 1)
}

@(test)
test_os_window_errors :: proc(t: ^testing.T) {
	ot: Windows_Test
	widget_test_begin(&ot, t)
	w := &ot.window
	errors: int
	context.logger = count_errors(&errors)

	ot.open = true
	ot.same_id = true
	settle(&ot, windows_frame)
	testing.expect_value(t, errors, 1)
	testing.expect_value(t, len(w.os_windows), 1)
	testing.expect_value(t, ot.shown_count, 1)

	// A window which cannot be created is not tried again in each frame.
	ot.same_id = false
	ot.open = false
	settle(&ot, windows_frame)
	errors = 0
	w.backend.window_create = nil
	ot.open = {true, false, false}
	settle(&ot, windows_frame)
	testing.expect_value(t, errors, 1)
	testing.expect_value(t, ot.open[0], false)
	testing.expect_value(t, len(w.os_windows), 0)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.os_window() do wt.count += 1
	}
	settle(&ot, frame)
	testing.expect_value(t, errors, 2)
	testing.expect_value(t, ot.count, 0)
}

// The main window waits for all windows.
@(test)
test_os_window_wait :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.os_window() {
			id := dvui.id_get()
			if wt.count == 1 {
				wt.count = 2
				dvui.timer_start(id, 300 * time.Millisecond)
			}
			if dvui.timer_done(id) do wt.count = 3
		}
	}
	next :: proc(wt: ^Widget_Test) -> Maybe(time.Duration) {
		assert(dvui.window_begin(&wt.window))
		frame(wt)
		// Each frame moves the time at least by a nanosecond.
		wt.backend.now += time.Microsecond
		return dvui.window_end(&wt.window)
	}
	expect_wait :: proc(t: ^testing.T, wait: Maybe(time.Duration), expected: time.Duration, loc := #caller_location) {
		testing.expect(t, abs((wait.? or_else 0) - expected) < 100 * time.Microsecond, loc = loc)
	}
	settle(&wt, frame)
	testing.expect_value(t, next(&wt), nil)
	wt.count = 1
	expect_wait(t, next(&wt), 300 * time.Millisecond)
	wt.backend.now += 100 * time.Millisecond
	expect_wait(t, next(&wt), 200 * time.Millisecond)
	wt.backend.now += 200 * time.Millisecond
	next(&wt)
	testing.expect_value(t, wt.count, 3)
}

@(test)
test_os_window_fonts :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	w := &wt.window
	frame :: proc(_: ^Widget_Test) {
		if dvui.os_window() do dvui.label("Text", opts = {font = dvui.font_make("Custom")})
	}
	expect_same :: proc(t: ^testing.T, w: ^dvui.Window, count: int, loc := #caller_location) {
		if !testing.expect_value(t, len(w.os_windows), 1, loc) do return
		child := &w.os_windows[0].window
		testing.expect_value(t, len(child.fonts.sources), count, loc)
		for a in w.fonts.sources {
			found := false
			for b in child.fonts.sources {
				if a.family != b.family || a.weight != b.weight || a.style != b.style do continue
				found = true
				testing.expect_value(t, raw_data(a.font.data), raw_data(b.font.data), loc)
			}
			testing.expect(t, found, loc = loc)
		}
	}
	testing.expect(t, dvui.font_add(w, "Custom", #load("../dvui/fonts/Roboto-Bold.ttf")))
	settle(&wt, frame)
	expect_same(t, w, 9)
	// Replaced and added while the window exists.
	testing.expect(t, dvui.font_add(w, "Custom", #load("../dvui/fonts/RobotoMono-Bold.ttf")))
	testing.expect(t, dvui.font_add(w, "Other", #load("../dvui/fonts/Roboto-Bold.ttf"), .Bold, .Italic))
	settle(&wt, frame)
	expect_same(t, w, 10)
}
