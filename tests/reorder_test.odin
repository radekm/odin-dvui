package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:testing"
import "core:time"

@(private = "file")
Reorder_Layout :: enum {
	Vertical,
	Horizontal,
	Flexbox,
	Scroll_Inside,
	Scroll_Outside,
	Scaled,
}

@(private = "file")
Reorder_Test :: struct {
	using wt: Widget_Test,
	layout:   Reorder_Layout,
	numbers:  [dynamic]int, // Used as id_extra.
	sizes:    [32]dvui.Size,
	move:     dvui.Reorder_Move, // From the last frame.
	moves:    int, // How many times something was moved.
	disabled: bool,
	list:     dvui.Widget_Data,
	items:    [32]dvui.Widget_Data,
	handles:  [32]dvui.Widget_Data,
	buttons:  [32]dvui.Widget_Data,
	dragged:  int, // Zero means none.
	other:    dvui.Widget_Data, // Below the list.
}

@(private = "file")
reorder_test_begin :: proc(rt: ^Reorder_Test, t: ^testing.T, count: int) {
	widget_test_init(rt, t)
	rt.numbers = make([dynamic]int, context.temp_allocator)
	for i in 1 ..= count do append(&rt.numbers, i)
	rt.sizes = dvui.Size{30, 12}
}

@(private = "file")
reorder_frame :: proc(wt: ^Widget_Test) {
	rt := container_of(wt, Reorder_Test, "wt")
	rt.items, rt.handles, rt.dragged = {}, {}, 0
	make_items :: proc(rt: ^Reorder_Test) {
		for number in rt.numbers {
			size := rt.sizes[number]
			opts := dvui.Options {
				id_extra         = number,
				data_out         = &rt.items[number],
				min_size_content = size,
				expand           = .Horizontal if rt.layout != .Horizontal && rt.layout != .Flexbox else .None,
			}
			item := dvui.reorder_item_begin({dir = .Horizontal}, opts)
			defer dvui.reorder_item_end(item)
			if item.dragged do rt.dragged = number
			handle := dvui.Options {
				data_out         = &rt.handles[number],
				padding          = dvui.Rect{},
				min_size_content = dvui.Size{8, 8},
			}
			dvui.reorder_handle({disabled = rt.disabled}, handle)
			button := dvui.Options {
				data_out         = &rt.buttons[number],
				margin           = dvui.Rect{},
				padding          = dvui.Rect{},
				min_size_content = dvui.Size{8, 8},
			}
			dvui.button("", opts = button)
		}
	}
	opts := dvui.Options{data_out = &rt.list, expand = .Horizontal}
	switch rt.layout {
	case .Vertical:
		if dvui.reorder(&rt.move, opts) do make_items(rt)
	case .Horizontal:
		if dvui.reorder(&rt.move, opts) {
			if dvui.box({dir = .Horizontal}) {
				if dvui.virtual_parent() do make_items(rt)
			}
		}
	case .Flexbox:
		if dvui.reorder(&rt.move, opts) {
			if dvui.flexbox({justify_content = .Start}, {expand = .Horizontal}) do make_items(rt)
		}
	case .Scroll_Inside:
		opts.max_size_content = dvui.Size{dvui.UNLIMITED, 50}
		if dvui.reorder(&rt.move, opts) {
			if dvui.scroll_area({info = &rt.scroll}, {expand = .Both}) do make_items(rt)
		}
	case .Scroll_Outside:
		if dvui.scroll_area({info = &rt.scroll}, {expand = .Both}) {
			dvui.spacer({min_size_content = dvui.Size{1, 20}})
			if dvui.reorder(&rt.move, opts) do make_items(rt)
			dvui.spacer({min_size_content = dvui.Size{1, 200}})
		}
	case .Scaled:
		if dvui.scale(1.5, {expand = .Horizontal}) {
			if dvui.reorder(&rt.move, opts) do make_items(rt)
		}
	}
	if rt.move != {} do rt.moves += 1
	dvui.reorder_slice(rt.numbers[:], rt.move)
	if rt.layout != .Scroll_Outside do dvui.button("", opts = {data_out = &rt.other})
}

@(private = "file")
reorder_settle :: proc(rt: ^Reorder_Test, loc := #caller_location) {
	for _ in 0 ..< 200 {
		rt.backend.now += 20 * time.Millisecond
		if !run_frame(rt, reorder_frame) do return
	}
	testing.expectf(rt.t, false, "Layout %v, dragged item %v", rt.layout, rt.dragged)
	testing.fail_now(rt.t, "Frames do not settle", loc)
}

@(private = "file")
grab :: proc(rt: ^Reorder_Test, number: int, button := dvui.Mouse_Button.Left) -> (pos: dvui.Point_Physical) {
	pos = dvui.rect_center(rt.handles[number].rect_scale.r)
	dvui.window_add_mouse_button(&rt.window, button, .Press, pos)
	reorder_settle(rt)
	return
}

@(private = "file")
drag_to :: proc(rt: ^Reorder_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.None) {
	dvui.window_add_mouse_motion(&rt.window, pos, button)
	reorder_settle(rt)
}

@(private = "file")
drop :: proc(rt: ^Reorder_Test, button := dvui.Mouse_Button.Left) {
	pos := rt.window.pointers[0 if button == .Left else 1].pos
	dvui.window_add_mouse_button(&rt.window, button, .Release, pos)
	reorder_settle(rt)
}

@(private = "file")
expect_order :: proc(rt: ^Reorder_Test, numbers: []int, loc := #caller_location) {
	testing.expectf(rt.t, slice.equal(rt.numbers[:], numbers), "%v instead of %v", rt.numbers, numbers, loc = loc)
}

@(test)
test_reorder_slice :: proc(t: ^testing.T) {
	for from in 0 ..< 5 {
		for to in 0 ..< 5 {
			values := [5]int{0, 1, 2, 3, 4}
			expected := slice.clone_to_dynamic(values[:], context.temp_allocator)
			ordered_remove(&expected, from)
			inject_at(&expected, to, from)
			dvui.reorder_slice(values[:], {from, to})
			testing.expectf(t, slice.equal(values[:], expected[:]), "%v -> %v: %v", from, to, values)
		}
	}
	dvui.reorder_slice([]int{}, {})
}

// Dropping an item exactly where another one starts moves it there. Nothing around the list moves.
@(test)
test_reorder_all_positions :: proc(t: ^testing.T) {
	top_left :: proc(wd: dvui.Widget_Data) -> dvui.Point_Physical {return dvui.rect_top_left(wd.rect_scale.r)}
	for layout in Reorder_Layout {
		if layout == .Scroll_Inside || layout == .Scroll_Outside do continue
		for different_sizes in ([?]bool{false, true}) {
			for from in 1 ..= 5 {
				for to in 1 ..= 5 {
					rt: Reorder_Test
					reorder_test_begin(&rt, t, 5)
					defer widget_test_end(&rt, t, 1)
					rt.backend.pixel_size.h, rt.backend.window_size.h = 200, 200
					rt.layout = layout
					if different_sizes do for i in 1 ..= 5 do rt.sizes[i] = {f32(20 + i * 17 % 30), f32(8 + i * 5 % 9)}
					reorder_settle(&rt)
					before := rt.items
					list := rt.list.rect
					start := grab(&rt, from)
					testing.expect_value(t, rt.dragged, 0)
					// The free space is where the item was, so other items stay.
					drag_to(&rt, start + 4)
					testing.expect_value(t, rt.dragged, from)
					for i in 1 ..= 5 {
						offset := top_left(rt.items[i]) - top_left(before[i])
						expect_near(t, offset.x, 4 if i == from else 0)
						expect_near(t, offset.y, 4 if i == from else 0)
						testing.expect_value(t, dvui.rect_size(rt.items[i].rect), dvui.rect_size(before[i].rect))
					}
					testing.expect_value(t, rt.list.rect, list)

					// The place where the item ends up after the move.
					expected := make([dynamic]int, context.temp_allocator)
					for i in 1 ..= 5 do if i != from do append(&expected, i)
					inject_at(&expected, to - 1, from)
					model: Reorder_Test
					reorder_test_begin(&model, t, 0)
					defer widget_test_end(&model, t, 1)
					model.backend.pixel_size, model.backend.window_size = rt.backend.pixel_size, rt.backend.window_size
					model.layout, model.sizes = layout, rt.sizes
					append(&model.numbers, ..expected[:])
					reorder_settle(&model)
					drag_to(&rt, start + top_left(model.items[from]) - top_left(before[from]))
					for i in 1 ..= 5 {
						if i != from do testing.expect_value(t, rt.items[i].rect, model.items[i].rect)
					}
					expect_order(&rt, {1, 2, 3, 4, 5})
					drop(&rt)
					expect_order(&rt, expected[:])
					testing.expect_value(t, rt.moves, 0 if from == to else 1)
					testing.expect_value(t, rt.items[from].rect, model.items[from].rect)
					testing.expect_value(t, len(rt.window.subwindows), 1)
					testing.expectf(t, !testing.failed(t), "%v %v %v -> %v", layout, different_sizes, from, to)
					if testing.failed(t) do return
				}
			}
		}
	}
}

@(test)
test_reorder_nothing_moved :: proc(t: ^testing.T) {
	rt: Reorder_Test
	reorder_test_begin(&rt, t, 3)
	defer widget_test_end(&rt, t, 1)
	reorder_settle(&rt)
	mouse_click(&rt, rt.other)
	reorder_settle(&rt)

	// The hand moved a little during a click.
	start := grab(&rt, 1)
	drag_to(&rt, start + 2)
	testing.expect_value(t, rt.dragged, 0)
	drop(&rt)
	testing.expect_value(t, rt.window.pointers[0].captured_by, 0)

	// Outside of the list the free space returns back.
	grab(&rt, 1)
	drag_to(&rt, start + {0, 30})
	testing.expect(t, rt.items[2].rect.y == 0)
	drag_to(&rt, start + {0, 70})
	testing.expect_value(t, rt.dragged, 1)
	testing.expect(t, rt.items[2].rect.y > 0)
	drop(&rt)
	testing.expect_value(t, rt.dragged, 0)

	// Other buttons.
	grab(&rt, 1, .Right)
	drag_to(&rt, start + {0, 30})
	testing.expect_value(t, rt.dragged, 0)
	drop(&rt, .Right)
	grab(&rt, 1)
	drag_to(&rt, start + {0, 30})
	mouse_button(&rt, rt.other, .Press, .Right)
	mouse_button(&rt, rt.other, .Release, .Right)
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 1)
	drag_to(&rt, start)
	drop(&rt)

	// Everything in one frame.
	dvui.window_add_mouse_button(&rt.window, .Left, .Press, start)
	dvui.window_add_mouse_motion(&rt.window, start + {0, 30})
	dvui.window_add_mouse_button(&rt.window, .Left, .Release, start + {0, 30})
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 0)
	testing.expect_value(t, rt.window.pointers[0].captured_by, 0)

	rt.disabled = true
	reorder_settle(&rt)
	grab(&rt, 1)
	drag_to(&rt, start + {0, 30})
	testing.expect_value(t, rt.dragged, 0)
	drop(&rt)
	expect_order(&rt, {1, 2, 3})
	testing.expect_value(t, rt.moves, 0)
	rt.disabled = false
	reorder_settle(&rt)
	mouse_click(&rt, rt.other)
	reorder_settle(&rt)

	// The user moves the mouse and releases the button before the next frame.
	grab(&rt, 1)
	testing.expect_value(t, rt.backend.cursor, dvui.Cursor.Move)
	dvui.window_add_mouse_motion(&rt.window, start + {0, 30})
	dvui.window_add_mouse_button(&rt.window, .Left, .Release, start + {0, 30})
	dvui.window_add_mouse_motion(&rt.window, start)
	reorder_settle(&rt)
	expect_order(&rt, {2, 3, 1})
	testing.expect_value(t, rt.moves, 1)
	testing.expect_value(t, rt.window.focused, rt.other.id)
}

@(test)
test_reorder_keeps_state :: proc(t: ^testing.T) {
	rt: Reorder_Test
	reorder_test_begin(&rt, t, 3)
	defer widget_test_end(&rt, t, 1)
	reorder_settle(&rt)
	mouse_click(&rt, rt.buttons[1])
	reorder_settle(&rt)
	item, button := rt.items[1].id, rt.buttons[1].id
	testing.expect_value(t, rt.window.focused, button)
	start := grab(&rt, 1)
	drag_to(&rt, start + {0, 30})
	testing.expect_value(t, rt.items[1].id, item)
	testing.expect_value(t, rt.buttons[1].id, button)
	testing.expect_value(t, rt.window.focused, button)
	drop(&rt)
	expect_order(&rt, {2, 3, 1})
	testing.expect_value(t, rt.items[1].id, item)
	testing.expect_value(t, rt.buttons[1].id, button)
	testing.expect_value(t, rt.window.focused, button)
	press_key(&rt, .Tab)
	reorder_settle(&rt)
	testing.expect_value(t, rt.window.focused, rt.other.id)
}

@(test)
test_reorder_finger :: proc(t: ^testing.T) {
	rt: Reorder_Test
	reorder_test_begin(&rt, t, 12)
	defer widget_test_end(&rt, t, 1)
	rt.layout = .Scroll_Inside
	reorder_settle(&rt)
	start := grab(&rt, 1, .Touch_0)
	drag_to(&rt, start + {0, 20}, .Touch_0)
	testing.expect_value(t, rt.dragged, 1)
	testing.expect_value(t, rt.scroll.offset.y, 0)
	// Another finger does not disturb it.
	other := dvui.rect_center(rt.handles[2].rect_scale.r)
	dvui.window_add_mouse_button(&rt.window, .Touch_1, .Press, other)
	reorder_settle(&rt)
	dvui.window_add_mouse_motion(&rt.window, other + {0, 10}, .Touch_1)
	reorder_settle(&rt)
	dvui.window_add_mouse_button(&rt.window, .Touch_1, .Release, other + {0, 10})
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 1)
	testing.expect_value(t, rt.moves, 0)
	drop(&rt, .Touch_0)
	testing.expect_value(t, rt.moves, 1)
	testing.expect(t, rt.numbers[0] == 2)
}

@(test)
test_reorder_changes_during_dragging :: proc(t: ^testing.T) {
	rt: Reorder_Test
	reorder_test_begin(&rt, t, 4)
	defer widget_test_end(&rt, t, 1)
	reorder_settle(&rt)
	start := grab(&rt, 2)
	drag_to(&rt, start + {0, 60 - start.y})
	testing.expect_value(t, rt.dragged, 2)
	// Items before and after the dragged one disappear, then all others.
	ordered_remove(&rt.numbers, 0)
	pop(&rt.numbers)
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 2)
	drag_to(&rt, start)
	ordered_remove(&rt.numbers, 1)
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 2)
	testing.expect_value(t, rt.list.rect.h, rt.items[2].rect.h)
	append(&rt.numbers, 5)
	reorder_settle(&rt)
	drag_to(&rt, start + {0, 10})
	drop(&rt)
	expect_order(&rt, {5, 2})

	// The dragged item disappears.
	start = grab(&rt, 5)
	drag_to(&rt, start + {0, 10})
	testing.expect_value(t, rt.dragged, 5)
	ordered_remove(&rt.numbers, 0)
	reorder_settle(&rt)
	testing.expect_value(t, rt.window.pointers[0].captured_by, 0)
	append(&rt.numbers, 5)
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 0)
	drop(&rt)
	expect_order(&rt, {2, 5})
	testing.expect_value(t, rt.moves, 1)

	// The whole list disappears.
	start = grab(&rt, 2)
	drag_to(&rt, start + {0, 10})
	testing.expect_value(t, rt.dragged, 2)
	nothing :: proc(wt: ^Widget_Test) {}
	for run_frame(&rt, nothing) {}
	reorder_settle(&rt)
	testing.expect_value(t, rt.dragged, 0)
	drop(&rt)
	expect_order(&rt, {2, 5})
}

@(test)
test_reorder_scrolling :: proc(t: ^testing.T) {
	for layout in ([?]Reorder_Layout{.Scroll_Inside, .Scroll_Outside}) {
		rt: Reorder_Test
		reorder_test_begin(&rt, t, 12)
		defer widget_test_end(&rt, t, 1)
		rt.layout = layout
		reorder_settle(&rt)
		edge := f32(51 if layout == .Scroll_Inside else 101)
		grab(&rt, 1)
		drag_to(&rt, {5, edge})
		if layout == .Scroll_Inside {
			testing.expect_value(t, rt.scroll.offset.y, dvui.scroll_max(rt.scroll))
		} else {
			// Only the end of the list is needed.
			end := rt.list.rect_scale.r.y + rt.list.rect_scale.r.h
			testing.expectf(t, end < 101 && end > 90, "The list ends at %v", end)
		}
		drop(&rt)
		expect_order(&rt, {2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1})
		grab(&rt, 1)
		drag_to(&rt, {5, 0})
		testing.expectf(t, rt.scroll.offset.y <= 20, "The offset is %v", rt.scroll.offset.y)
		drop(&rt)
		expect_order(&rt, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12})
	}
}

@(test)
test_reorder_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	context.logger = count_errors(&wt.count)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		if dvui.reorder_item() do dvui.reorder_handle()
	})
	testing.expect(t, wt.count > 0)
	wt.count = 0
	run_frame(&wt, proc(wt: ^Widget_Test) {
		dvui.reorder_handle()
	})
	testing.expect(t, wt.count > 0)
}

// The user does random things. The list must always contain the same items and frames must settle.
@(test)
test_reorder_random :: proc(t: ^testing.T) {
	for _ in 0 ..< 100 {
		rt: Reorder_Test
		reorder_test_begin(&rt, t, 1 + rand.int_max(12))
		defer widget_test_end(&rt, t, 1)
		rt.layout = rand.choice_enum(Reorder_Layout)
		for &size in rt.sizes do size = {rand.float32_range(16, 120), rand.float32_range(8, 40)}
		reorder_settle(&rt)
		for _ in 0 ..< 30 {
			pos := dvui.Point_Physical{rand.float32_range(-20, 220), rand.float32_range(-20, 120)}
			before := slice.clone(rt.numbers[:], context.temp_allocator)
			dragged := rt.dragged
			switch rand.int_max(4) {
			case 0:
				grab(&rt, rand.choice(rt.numbers[:]))
			case 1, 2:
				drag_to(&rt, pos)
				// The same frame again gives the same result.
				rects := rt.items
				run_frame(&rt, reorder_frame)
				for r, i in rects do testing.expect_value(t, rt.items[i].rect, r.rect)
			case 3:
				drop(&rt)
				testing.expect_value(t, rt.dragged, 0)
			}
			// Only the dragged item can move.
			after := slice.clone_to_dynamic(rt.numbers[:], context.temp_allocator)
			rest := slice.clone_to_dynamic(before, context.temp_allocator)
			if dragged != 0 {
				i, _ := slice.linear_search(after[:], dragged)
				j, _ := slice.linear_search(rest[:], dragged)
				ordered_remove(&after, i)
				ordered_remove(&rest, j)
			}
			testing.expect(t, slice.equal(after[:], rest[:]))
			if testing.failed(t) {
				testing.expectf(t, false, "Layout %v", rt.layout)
				return
			}
		}
	}
}
