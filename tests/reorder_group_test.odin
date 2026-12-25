package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:testing"
import "core:time"

@(private = "file")
Group_Layout :: enum {
	Columns, // Each one has its own scroll_area.
	Boxes, // Columns with a label before items, which are in a box.
	Rows, // Without any minimal size.
	Scaled, // Columns, the last one is smaller.
	Floating, // The last one covers a part of others.
	Board, // Columns in one scroll_area, which does not show all of them.
}

@(private = "file")
LISTS :: 3

@(private = "file")
Group_Test :: struct {
	using wt: Widget_Test,
	layout:   Group_Layout,
	numbers:  [LISTS][dynamic]int, // Used as id_extra.
	move:     dvui.Reorder_Group_Move, // From the last frame.
	moves:    int, // How many times something was moved.
	lists:    [LISTS]dvui.Widget_Data,
	items:    [32]dvui.Widget_Data,
	handles:  [32]dvui.Widget_Data,
	dragged:  int, // Zero means none.
}

@(private = "file")
group_test_begin :: proc(gt: ^Group_Test, t: ^testing.T, layout: Group_Layout, counts: [LISTS]int) {
	widget_test_init(gt, t)
	gt.backend.pixel_size, gt.backend.window_size = {200, 100}, {200, 100}
	gt.layout = layout
	number := 0
	for count, i in counts {
		gt.numbers[i] = make([dynamic]int, context.temp_allocator)
		for _ in 0 ..< count {
			number += 1
			append(&gt.numbers[i], number)
		}
	}
}

@(private = "file")
group_frame :: proc(wt: ^Widget_Test) {
	gt := container_of(wt, Group_Test, "wt")
	gt.items, gt.handles, gt.dragged = {}, {}, 0
	make_list :: proc(gt: ^Group_Test, i: int, opts: dvui.Options) {
		make_items :: proc(gt: ^Group_Test, i: int) {
			for number in gt.numbers[i] {
				opts := dvui.Options {
					id_extra         = number,
					data_out         = &gt.items[number],
					min_size_content = dvui.Size{30, f32(8 + number % 3 * 4)},
					expand           = .Horizontal,
				}
				item := dvui.reorder_item_begin({dir = .Horizontal}, opts)
				defer dvui.reorder_item_end(item)
				if item.dragged do gt.dragged = number
				handle := dvui.Options {
					data_out         = &gt.handles[number],
					padding          = dvui.Rect{},
					min_size_content = dvui.Size{8, 8},
				}
				dvui.reorder_handle(opts = handle)
			}
		}
		opts := opts
		opts.id_extra = i
		opts.data_out = &gt.lists[i]
		if dvui.reorder_list(opts) {
			#partial switch gt.layout {
			case .Columns, .Scaled:
				if dvui.scroll_area({}, {expand = .Both}) do make_items(gt, i)
			case .Boxes:
				dvui.label("A")
				if dvui.box({}, {expand = .Horizontal}) do make_items(gt, i)
			case:
				make_items(gt, i)
			}
		}
	}
	column := dvui.Options {
		min_size_content = dvui.Size{50, 90},
		max_size_content = dvui.Size{50, 90},
		margin           = dvui.Rect{0, 0, 4, 0},
	}
	if dvui.reorder_group(&gt.move) {
		switch gt.layout {
		case .Columns, .Boxes:
			if dvui.box({dir = .Horizontal}) do for i in 0 ..< LISTS do make_list(gt, i, column)
		case .Rows:
			for i in 0 ..< LISTS do make_list(gt, i, {expand = .Horizontal})
		case .Scaled:
			if dvui.box({dir = .Horizontal}) {
				for i in 0 ..< LISTS - 1 do make_list(gt, i, column)
				if dvui.scale(0.5) do make_list(gt, LISTS - 1, column)
			}
		case .Floating:
			if dvui.box({dir = .Horizontal}) do for i in 0 ..< LISTS - 1 do make_list(gt, i, column)
			if dvui.floating_widget({}, {rect = dvui.Rect{80, 20, 0, 0}}) do make_list(gt, LISTS - 1, column)
		case .Board:
			column.min_size_content, column.max_size_content = dvui.Size{100, 90}, dvui.Size{100, 90}
			if dvui.scroll_area({info = &gt.scroll, horizontal = .Auto}, {expand = .Both}) {
				if dvui.box({dir = .Horizontal}) do for i in 0 ..< LISTS do make_list(gt, i, column)
			}
		}
	}
	if gt.move != {} {
		gt.moves += 1
		dvui.refresh()
	}
	dvui.reorder_dynamic(&gt.numbers[gt.move.from_list], &gt.numbers[gt.move.to_list], gt.move)
}

@(private = "file")
group_settle :: proc(gt: ^Group_Test, loc := #caller_location) {
	for _ in 0 ..< 300 {
		gt.backend.now += 20 * time.Millisecond
		if !run_frame(gt, group_frame) do return
	}
	testing.expectf(gt.t, false, "Layout %v, dragged item %v of %v", gt.layout, gt.dragged, gt.numbers)
	testing.fail_now(gt.t, "Frames do not settle", loc)
}

@(private = "file")
group_grab :: proc(gt: ^Group_Test, number: int) -> (pos: dvui.Point_Physical) {
	pos = dvui.rect_center(gt.handles[number].rect_scale.r)
	dvui.window_add_mouse_button(&gt.window, .Left, .Press, pos)
	group_settle(gt)
	return
}

@(private = "file")
group_drag_to :: proc(gt: ^Group_Test, pos: dvui.Point_Physical) {
	dvui.window_add_mouse_motion(&gt.window, pos)
	group_settle(gt)
}

@(private = "file")
group_drop :: proc(gt: ^Group_Test) {
	dvui.window_add_mouse_button(&gt.window, .Left, .Release, gt.window.pointers[0].pos)
	group_settle(gt)
}

@(private = "file")
expect_lists :: proc(gt: ^Group_Test, expected: [LISTS][]int, loc := #caller_location) {
	for numbers, i in expected {
		testing.expectf(gt.t, slice.equal(gt.numbers[i][:], numbers), "%v is not %v", gt.numbers, expected, loc = loc)
	}
}

@(test)
test_reorder_dynamic :: proc(t: ^testing.T) {
	a := make([dynamic]int, context.temp_allocator)
	b := make([dynamic]int, context.temp_allocator)
	dvui.reorder_dynamic(&a, &a, {})
	append(&a, 1, 2, 3)
	dvui.reorder_dynamic(&a, &b, {0, 1, 1, 0})
	testing.expect(t, slice.equal(a[:], []int{1, 3}) && slice.equal(b[:], []int{2}))
	dvui.reorder_dynamic(&a, &b, {0, 0, 1, 1})
	testing.expect(t, slice.equal(a[:], []int{3}) && slice.equal(b[:], []int{2, 1}))
	dvui.reorder_dynamic(&b, &b, {1, 1, 1, 0})
	testing.expect(t, slice.equal(b[:], []int{1, 2}))
}

// While an item is dragged, all others are where they will be after dropping it.
@(test)
test_reorder_group_all_positions :: proc(t: ^testing.T) {
	COUNTS :: [LISTS]int{3, 2, 0}
	for layout in ([?]Group_Layout{.Columns, .Boxes, .Scaled}) {
		for number in 1 ..= 5 {
			from_list, from := 0 if number <= 3 else 1, (number - 1) % 3
			for to_list in 0 ..< LISTS {
				counts := COUNTS
				for to in 0 ..= counts[to_list] - (1 if to_list == from_list else 0) {
					gt, model: Group_Test
					group_test_begin(&gt, t, layout, counts)
					defer widget_test_end(&gt, t, 1)
					group_test_begin(&model, t, layout, counts)
					defer widget_test_end(&model, t, 1)
					group_settle(&gt)
					move := dvui.Reorder_Group_Move{from_list, from, to_list, to}
					dvui.reorder_dynamic(&model.numbers[from_list], &model.numbers[to_list], move)
					group_settle(&model)

					start := group_grab(&gt, number)
					offset := start - dvui.rect_top_left(gt.items[number].rect_scale.r)
					// Through the outside.
					group_drag_to(&gt, {195, 99})
					group_drag_to(&gt, dvui.rect_top_left(model.items[number].rect_scale.r) + offset)
					testing.expect_value(t, gt.dragged, number)
					testing.expect_value(t, gt.moves, 0)
					for i in 1 ..= 5 {
						if i != number do testing.expect_value(t, gt.items[i].rect_scale, model.items[i].rect_scale)
					}
					group_drop(&gt)
					testing.expect_value(t, gt.moves, 0 if from_list == to_list && from == to else 1)
					expect_lists(&gt, {model.numbers[0][:], model.numbers[1][:], model.numbers[2][:]})
					testing.expect_value(t, gt.items[number].rect_scale, model.items[number].rect_scale)
					if testing.failed(t) {
						testing.expectf(t, false, "Layout %v, %v", layout, move)
						return
					}
				}
			}
		}
	}
}

@(test)
test_reorder_group_outside :: proc(t: ^testing.T) {
	gt: Group_Test
	group_test_begin(&gt, t, .Columns, {3, 1, 0})
	defer widget_test_end(&gt, t, 1)
	group_settle(&gt)
	before := gt.items
	group_grab(&gt, 2)
	group_drag_to(&gt, {60, 5})
	testing.expect(t, gt.items[4].rect_scale.r.y > before[4].rect_scale.r.y)
	group_drag_to(&gt, {190, 50})
	testing.expect_value(t, gt.dragged, 2)
	for i in ([?]int{1, 3, 4}) do testing.expect_value(t, gt.items[i].rect_scale, before[i].rect_scale)
	group_drop(&gt)
	testing.expect_value(t, gt.moves, 0)
	expect_lists(&gt, {{1, 2, 3}, {4}, {}})
}

// Lists in a floating widget cover others.
@(test)
test_reorder_group_floating :: proc(t: ^testing.T) {
	gt: Group_Test
	group_test_begin(&gt, t, .Floating, {1, 1, 1})
	defer widget_test_end(&gt, t, 1)
	group_settle(&gt)
	group_grab(&gt, 1)
	group_drag_to(&gt, {60, 50})
	group_drop(&gt)
	expect_lists(&gt, {{}, {2, 1}, {3}})
	group_grab(&gt, 1)
	group_drag_to(&gt, {85, 50})
	// It is over the floating widget.
	testing.expect_value(t, gt.window.subwindows[len(gt.window.subwindows) - 1].id, gt.items[1].id)
	group_drop(&gt)
	expect_lists(&gt, {{}, {2}, {3, 1}})
	group_grab(&gt, 3)
	group_drag_to(&gt, {5, 50})
	group_drop(&gt)
	expect_lists(&gt, {{3}, {2}, {1}})
}

@(test)
test_reorder_group_scrolling :: proc(t: ^testing.T) {
	gt: Group_Test
	group_test_begin(&gt, t, .Board, {1, 1, 0})
	defer widget_test_end(&gt, t, 1)
	group_settle(&gt)
	group_grab(&gt, 1)
	group_drag_to(&gt, {190, 50})
	testing.expect_value(t, gt.scroll.offset.x, dvui.scroll_max(gt.scroll, .Horizontal))
	group_drop(&gt)
	expect_lists(&gt, {{}, {2}, {1}})
}

@(test)
test_reorder_group_errors :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	context.logger = count_errors(&wt.count)
	run_frame(&wt, proc(wt: ^Widget_Test) {
		if dvui.reorder_list() {
			if dvui.reorder_item() do dvui.reorder_handle()
		}
	})
	testing.expect(t, wt.count > 0)
}

// Items and whole columns can be moved at once.
@(test)
test_reorder_nested :: proc(t: ^testing.T) {
	Nested_Test :: struct {
		using wt: Widget_Test,
		columns:  dvui.Reorder_Move,
		cards:    dvui.Reorder_Group_Move,
		handles:  [2][2]dvui.Widget_Data, // Of a column and its card.
	}
	nt: Nested_Test
	widget_test_begin(&nt, t)
	frame :: proc(wt: ^Widget_Test) {
		nt := container_of(wt, Nested_Test, "wt")
		columns: dvui.Reorder_Move
		cards: dvui.Reorder_Group_Move
		if dvui.reorder_group(&cards) {
			if dvui.reorder(&columns) {
				if dvui.box({dir = .Horizontal}) {
					for i in 0 ..< 2 {
						if dvui.reorder_item({}, {id_extra = i}) {
							dvui.reorder_handle(opts = {data_out = &nt.handles[i][0]})
							if dvui.reorder_list({min_size_content = dvui.Size{60, 60}}) {
								if dvui.reorder_item() do dvui.reorder_handle(opts = {data_out = &nt.handles[i][1]})
							}
						}
					}
				}
			}
		}
		if columns != {} do nt.columns = columns
		if cards != {} do nt.cards = cards
	}
	settle(&nt, frame)
	for kind in 0 ..< 2 {
		mouse_button(&nt, nt.handles[0][kind], .Press)
		settle(&nt, frame)
		dvui.window_add_mouse_motion(&nt.window, dvui.rect_center(nt.handles[1][kind].rect_scale.r))
		settle(&nt, frame)
		dvui.window_add_mouse_button(&nt.window, .Left, .Release, nt.window.pointers[0].pos)
		settle(&nt, frame)
		if kind == 0 {
			testing.expect_value(t, nt.columns, dvui.Reorder_Move{0, 1})
			testing.expect_value(t, nt.cards, dvui.Reorder_Group_Move{})
		}
	}
	testing.expect_value(t, nt.columns, dvui.Reorder_Move{0, 1})
	testing.expect_value(t, nt.cards, dvui.Reorder_Group_Move{0, 0, 1, 0})
}

// The user does random things. No item can be lost and frames must settle.
@(test)
test_reorder_group_random :: proc(t: ^testing.T) {
	for _ in 0 ..< 100 {
		gt: Group_Test
		counts := [LISTS]int{rand.int_max(7), rand.int_max(7), rand.int_max(7)}
		total := counts[0] + counts[1] + counts[2]
		if total == 0 do continue
		group_test_begin(&gt, t, rand.choice_enum(Group_Layout), counts)
		defer widget_test_end(&gt, t, 1)
		group_settle(&gt)
		for _ in 0 ..< 30 {
			moves := gt.moves
			dragged := gt.dragged
			switch rand.int_max(4) {
			case 0:
				group_grab(&gt, 1 + rand.int_max(total))
			case 1, 2:
				group_drag_to(&gt, {rand.float32_range(-20, 220), rand.float32_range(-20, 120)})
				rects := gt.items
				run_frame(&gt, group_frame)
				for r, i in rects do testing.expect_value(t, gt.items[i].rect, r.rect)
			case 3:
				group_drop(&gt)
				testing.expect_value(t, gt.dragged, 0)
			}
			if dragged == 0 do testing.expect_value(t, gt.moves, moves)
			found: [32]int
			for numbers in gt.numbers do for number in numbers do found[number] += 1
			for count, i in found do testing.expect_value(t, count, 1 if i >= 1 && i <= total else 0)
			if testing.failed(t) {
				testing.expectf(t, false, "Layout %v", gt.layout)
				return
			}
		}
	}
}
