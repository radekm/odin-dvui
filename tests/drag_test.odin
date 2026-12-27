package tests

import "../dvui"
import "core:testing"
import "core:time"

@(private = "file")
Drag_Value :: struct {
	number: int,
	name:   string,
}

// Sources are in the first row and targets in the second one.
@(private = "file")
Drag_Test :: struct {
	using wt:        Widget_Test,
	sources_below:   bool,
	source_hidden:   bool,
	source_disabled: bool,
	target_disabled: bool,
	label, button:   dvui.Widget_Data, // Sources.
	inner, outer:    dvui.Widget_Data, // Nested targets.
	number:          dvui.Widget_Data, // Target for a different type.
	over:            dvui.Widget_Data, // Target in a floating widget.
	image:           dvui.Widget_Data,
	dragging:        [2]bool, // Results of sources.
	dragged:         Maybe(Drag_Value),
	dropped:         [3]int, // On inner, outer and over.
	numbers:         int, // Dropped on number.
	clicked:         int,
}

@(private = "file")
drag_frame :: proc(wt: ^Widget_Test) {
	dt := container_of(wt, Drag_Test, "wt")
	dt.dragging, dt.image = {}, {}
	sources :: proc(dt: ^Drag_Test) {
		if dvui.box({dir = .Horizontal}) {
			if dt.source_hidden do return
			dvui.label("Label", opts = {data_out = &dt.label})
			dt.dragging[0] = dvui.drag_source(Drag_Value{1, "one"}, dt.source_disabled)
			if dt.dragging[0] {
				if dvui.drag_image({data_out = &dt.image}) do dvui.label("Image")
			}
			if dvui.button("Button", opts = {data_out = &dt.button}) do dt.clicked += 1
			dt.dragging[1] = dvui.drag_source(Drag_Value{2, "two"}, dt.source_disabled)
		}
	}
	accept :: proc(dt: ^Drag_Test, i: int) {
		value := dvui.drop_target(Drag_Value, dt.target_disabled) or_else {}
		names := [?]string{"", "one", "two"}
		testing.expect_value(dt.t, value.name, names[value.number])
		dt.dropped[i] += value.number
	}
	if !dt.sources_below do sources(dt)
	if dvui.box({dir = .Horizontal}) {
		if dvui.box({}, {data_out = &dt.outer, padding = dvui.rect_all(10)}) {
			dvui.spacer({data_out = &dt.inner, min_size_content = dvui.Size{20, 20}})
			accept(dt, 0)
		}
		accept(dt, 1)
		dvui.spacer({data_out = &dt.number, min_size_content = dvui.Size{20, 20}})
		if _, ok := dvui.drop_target(int); ok do dt.numbers += 1
	}
	if dt.sources_below do sources(dt)
	if dvui.floating_widget({}, {rect = dvui.Rect{150, 0, 40, 40}}) {
		dvui.spacer({data_out = &dt.over, min_size_content = dvui.Size{40, 40}})
		accept(dt, 2)
	}
	dt.dragged = nil
	if value, ok := dvui.dragged(Drag_Value); ok do dt.dragged = value
}

@(private = "file")
Drag_Step :: enum {
	Press,
	Move,
	Release,
}

@(private = "file")
drag_step :: proc(dt: ^Drag_Test, step: Drag_Step, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	switch step {
	case .Press:
		dvui.window_add_mouse_button(&dt.window, button, .Press, pos)
	case .Move:
		dvui.window_add_mouse_motion(&dt.window, pos, .None if button == .Left else button)
	case .Release:
		dvui.window_add_mouse_button(&dt.window, button, .Release, pos)
	}
	settle(dt, drag_frame)
}

@(private = "file")
center :: proc(wd: dvui.Widget_Data) -> dvui.Point_Physical {
	return dvui.rect_center(wd.rect_scale.r)
}

@(test)
test_drag_and_drop :: proc(t: ^testing.T) {
	for sources_below in ([?]bool{false, true}) {
		dt: Drag_Test
		widget_test_begin(&dt, t)
		dt.sources_below = sources_below
		settle(&dt, drag_frame)
		outer := dt.outer.rect_scale.r
		corner := dvui.rect_top_left(outer) + 3
		targets := [?]dvui.Point_Physical{center(dt.inner), corner, center(dt.over), center(dt.number)}
		for source in 0 ..< 2 {
			for target, i in targets {
				dt.dropped = {}
				start := center(dt.button if source == 1 else dt.label)
				drag_step(&dt, .Press, start)
				drag_step(&dt, .Move, start + 2)
				testing.expect_value(t, dt.dragging, [2]bool{})
				testing.expect_value(t, dt.dragged, nil)
				drag_step(&dt, .Move, target)
				testing.expect_value(t, dt.dragging, [2]bool{source == 0, source == 1})
				testing.expect_value(t, dt.dragged.?.number, source + 1)
				testing.expect_value(t, dt.backend.cursor, dvui.Cursor.Move)
				testing.expect_value(t, dt.image.id != 0, source == 0)
				testing.expect_value(t, dt.dropped, [3]int{})
				drag_step(&dt, .Release, target)
				expected: [3]int
				if i < 3 do expected[i] = source + 1
				testing.expect_value(t, dt.dropped, expected)
				testing.expect_value(t, dt.dragged, nil)
				testing.expect_value(t, dt.dragging, [2]bool{})
				testing.expect_value(t, dt.window.pointers[0].captured_by, 0)
				testing.expect_value(t, len(dt.window.subwindows), 2)
			}
		}
		testing.expect_value(t, dt.numbers, 0)
		// Dragging did not click, and the button still works.
		testing.expect_value(t, dt.clicked, 0)
		mouse_click(&dt, dt.button)
		settle(&dt, drag_frame)
		testing.expect_value(t, dt.clicked, 1)
	}
}

// The application can free the value immediately.
@(test)
test_drag_ends_by_drop :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		dvui.label("Source", opts = {data_out = &wt.wds[0]})
		dragging := dvui.drag_source(1)
		dvui.label("Target", opts = {data_out = &wt.wds[1]})
		_, dropped := dvui.drop_target(int)
		_, before := dvui.dragged(int)
		testing.expect(wt.t, !(dropped && before))
		// Another source of the same value is after the target.
		dvui.label("Source", opts = {data_out = &wt.wds[2]})
		dragging |= dvui.drag_source(1)
		if dropped {
			wt.count += 1
			testing.expect(wt.t, !dvui.drag_image())
		}
		wt.hidden = dragging
	}
	settle(&wt, frame)
	for source in ([?]int{0, 2}) {
		dvui.window_add_mouse_button(&wt.window, .Left, .Press, center(wt.wds[source]))
		dvui.window_add_mouse_motion(&wt.window, center(wt.wds[1]))
		settle(&wt, frame)
		testing.expect(t, wt.hidden)
		testing.expect_value(t, wt.count, 0)
		dvui.window_add_mouse_button(&wt.window, .Left, .Release, center(wt.wds[1]))
		_ = run_frame(&wt, frame)
		testing.expect_value(t, wt.count, 1)
		settle(&wt, frame)
		testing.expect_value(t, wt.count, 1)
		wt.count = 0
	}
}

@(test)
test_drag_disabled :: proc(t: ^testing.T) {
	dt: Drag_Test
	widget_test_begin(&dt, t)
	dt.source_disabled = true
	settle(&dt, drag_frame)
	drag_step(&dt, .Press, center(dt.label))
	drag_step(&dt, .Move, center(dt.inner))
	testing.expect_value(t, dt.dragged, nil)
	drag_step(&dt, .Release, center(dt.inner))

	dt.source_disabled, dt.target_disabled = false, true
	drag_step(&dt, .Press, center(dt.label))
	drag_step(&dt, .Move, center(dt.inner))
	testing.expect(t, dt.dragged != nil)
	drag_step(&dt, .Release, center(dt.inner))
	testing.expect_value(t, dt.dragged, nil)
	dt.target_disabled = false

	// Other buttons do not drag and do not end dragging.
	drag_step(&dt, .Press, center(dt.label), .Right)
	drag_step(&dt, .Move, center(dt.inner))
	testing.expect_value(t, dt.dragged, nil)
	drag_step(&dt, .Release, center(dt.inner), .Right)
	testing.expect_value(t, dt.dropped, [3]int{})
	drag_step(&dt, .Press, center(dt.label))
	drag_step(&dt, .Move, center(dt.inner))
	drag_step(&dt, .Press, center(dt.inner), .Right)
	drag_step(&dt, .Release, center(dt.inner), .Right)
	testing.expect(t, dt.dragged != nil)
	testing.expect_value(t, dt.dropped, [3]int{})
	drag_step(&dt, .Release, center(dt.inner))
	testing.expect_value(t, dt.dropped, [3]int{1, 0, 0})
}

@(test)
test_drag_source_disappears :: proc(t: ^testing.T) {
	dt: Drag_Test
	widget_test_begin(&dt, t)
	settle(&dt, drag_frame)
	drag_step(&dt, .Press, center(dt.label))
	drag_step(&dt, .Move, center(dt.number))
	dt.source_hidden = true
	settle(&dt, drag_frame)
	testing.expect_value(t, dt.dragged.?.number, 1)
	drag_step(&dt, .Move, center(dt.inner))
	drag_step(&dt, .Release, center(dt.inner))
	testing.expect_value(t, dt.dropped, [3]int{1, 0, 0})
	testing.expect_value(t, dt.dragged, nil)
}

@(test)
test_drag_finger :: proc(t: ^testing.T) {
	dt: Drag_Test
	widget_test_begin(&dt, t)
	settle(&dt, drag_frame)
	for source, i in ([?]^dvui.Widget_Data{&dt.label, &dt.button}) {
		// Moving immediately does nothing.
		start := center(source^)
		dvui.window_add_mouse_button(&dt.window, .Touch_0, .Press, start)
		run_frame(&dt, drag_frame)
		dvui.window_add_mouse_motion(&dt.window, center(dt.inner), .Touch_0)
		run_frame(&dt, drag_frame)
		dt.backend.now += time.Second
		settle(&dt, drag_frame)
		testing.expect_value(t, dt.dragged, nil)
		drag_step(&dt, .Release, center(dt.inner), .Touch_0)

		dt.dropped = {}
		dvui.window_add_mouse_button(&dt.window, .Touch_0, .Press, start)
		run_frame(&dt, drag_frame)
		testing.expect_value(t, dt.dragged, nil)
		dt.backend.now += time.Second
		settle(&dt, drag_frame)
		testing.expect_value(t, dt.dragged.?.number, i + 1)
		// Another finger cannot start or end it.
		drag_step(&dt, .Press, center(dt.label), .Touch_1)
		drag_step(&dt, .Move, center(dt.outer), .Touch_1)
		drag_step(&dt, .Release, center(dt.outer), .Touch_1)
		testing.expect_value(t, dt.dragged.?.number, i + 1)
		drag_step(&dt, .Move, center(dt.inner), .Touch_0)
		drag_step(&dt, .Release, center(dt.inner), .Touch_0)
		testing.expect_value(t, dt.dropped, [3]int{i + 1, 0, 0})
		testing.expect_value(t, dt.dragged, nil)
	}
	testing.expect_value(t, dt.clicked, 0)
}

@(test)
test_drag_scrolls :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.scroll_area({info = &wt.scroll}, {expand = .Both}) {
			for i in 0 ..< 20 {
				dvui.spacer({id_extra = i, min_size_content = dvui.Size{100, 20}, data_out = &wt.wds[0] if i == 1 else nil})
				dvui.drag_source(i)
				if dropped, ok := dvui.drop_target(int); ok do wt.count = dropped * 100 + i
			}
		}
	}
	scroll_frames :: proc(wt: ^Widget_Test, frame: proc(wt: ^Widget_Test)) {
		for _ in 0 ..< 1000 {
			wt.backend.now += 20 * time.Millisecond
			if !run_frame(wt, frame) do return
		}
		testing.fail_now(wt.t, "Frames do not settle")
	}
	scroll_frames(&wt, frame)
	mouse_button(&wt, wt.wds[0], .Press)
	dvui.window_add_mouse_motion(&wt.window, {10, 50})
	scroll_frames(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.y, 0)
	dvui.window_add_mouse_motion(&wt.window, {10, 90})
	scroll_frames(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.y, dvui.scroll_max(wt.scroll))
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, {10, 90})
	scroll_frames(&wt, frame)
	testing.expect_value(t, wt.count, 119)
}

@(test)
test_drag_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	context.logger = count_errors(&wt.count)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		testing.expect(wt.t, !dvui.drag_source(1))
	})
	testing.expect(t, wt.count > 0)
	wt.count = 0
	run_frame(&wt, proc(wt: ^Widget_Test) {
		_, dropped := dvui.drop_target(int)
		testing.expect(wt.t, !dropped)
	})
	testing.expect(t, wt.count > 0)
}
