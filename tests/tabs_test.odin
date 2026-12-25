package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:testing"
import "core:time"

@(private = "file")
Tabs_Test :: struct {
	using wt:  Widget_Test,
	settings:  dvui.Tabs_Init,
	numbers:   [dynamic]int, // Used as id_extra.
	active:    int,
	chosen:    int, // How many times something was chosen.
	disabled:  bit_set[0 ..< 32],
	fixed:     bool, // Tabs have no cross.
	keep_open: bool, // The application ignores closing.
	closed:    int, // How many times the user wanted to close something.
	outer:     dvui.Scroll_Info,
	above:     f32, // Height of the space above tabs.
	tabs:      [32]dvui.Widget_Data,
	other:     dvui.Widget_Data,
	area:      dvui.Widget_Data,
	dialog:    bool,
	dialog_wd: dvui.Widget_Data,
}

@(private = "file")
tabs_test_begin :: proc(tt: ^Tabs_Test, t: ^testing.T, count: int) {
	widget_test_init(tt, t)
	tt.numbers = make([dynamic]int, context.temp_allocator)
	for i in 1 ..= count do append(&tt.numbers, i)
	tt.active = 1
}

@(private = "file")
tabs_frame :: proc(wt: ^Widget_Test) {
	tt := container_of(wt, Tabs_Test, "wt")
	tt.tabs = {}
	if dvui.scroll_area({info = &tt.outer}, {expand = .Both}) {
		dvui.spacer({min_size_content = dvui.Size{10, tt.above}})
		opts := dvui.Options {
			expand           = .None if tt.settings.vertical else .Horizontal,
			max_size_content = dvui.Size{dvui.UNLIMITED, 60} if tt.settings.vertical else nil,
			data_out         = &tt.area,
		}
		if dvui.tabs(tt.settings, opts) {
			closed := -1
			for number, i in tt.numbers {
				open := true
				init := dvui.Tab_Init{nil if tt.fixed else &open, number in tt.disabled}
				o := dvui.Options{id_extra = number, data_out = &tt.tabs[number]}
				if dvui.tab(tt.active == number, "Tab", init, o) {
					tt.active = number
					tt.chosen += 1
				}
				if open do continue
				tt.closed += 1
				if !tt.keep_open do closed = i
			}
			if closed != -1 {
				was_active := tt.numbers[closed] == tt.active
				ordered_remove(&tt.numbers, closed)
				if was_active do tt.active = tt.numbers[min(closed, len(tt.numbers) - 1)] if len(tt.numbers) > 0 else 0
			}
		}
		dvui.button("Other", opts = {data_out = &tt.other})
	}
	if tt.dialog {
		if dvui.floating_widget({}, {rect = dvui.Rect{150, 50, 50, 50}}) {
			dvui.button("", opts = {data_out = &tt.dialog_wd})
		}
	}
}

// Scrolling back from the space outside of the content takes time.
@(private = "file")
tabs_settle :: proc(tt: ^Tabs_Test, loc := #caller_location) {
	for _ in 0 ..< 20 {
		tt.backend.now += 20 * time.Millisecond
		if !run_frame(tt, tabs_frame) do return
	}
	testing.fail_now(tt.t, "Frames do not settle", loc)
}

@(private = "file")
border_rect :: proc(wd: ^dvui.Widget_Data) -> dvui.Rect_Physical {
	return dvui.widget_rect_scale(wd, .Border).r
}

@(private = "file")
cross_pos :: proc(tt: ^Tabs_Test, number: int) -> dvui.Point_Physical {
	r := border_rect(&tt.tabs[number])
	return {r.x + r.w - 12, r.y + r.h / 2}
}

@(private = "file")
click_at :: proc(tt: ^Tabs_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_button(&tt.window, button, .Press, pos)
	dvui.window_add_mouse_button(&tt.window, button, .Release, pos)
	tabs_settle(tt)
}

@(private = "file")
tabs_key :: proc(tt: ^Tabs_Test, key: dvui.Key, mods: dvui.Mods = {}) {
	press_key(tt, key, mods)
	tabs_settle(tt)
}

@(private = "file")
expect_tabs :: proc(tt: ^Tabs_Test, numbers: []int, active, focused: int, loc := #caller_location) {
	testing.expectf(tt.t, slice.equal(tt.numbers[:], numbers), "%v instead of %v", tt.numbers, numbers, loc = loc)
	testing.expect_value(tt.t, tt.active, active, loc)
	actual := 0
	for wd, i in tt.tabs do if wd.id != 0 && wd.id == tt.window.focused do actual = i
	testing.expect_value(tt.t, actual, focused, loc)
}

@(test)
test_tabs_layout :: proc(t: ^testing.T) {
	tt: Tabs_Test
	tabs_test_begin(&tt, t, 3)
	defer widget_test_end(&tt, t, 1)
	tt.fixed = true
	tabs_settle(&tt)
	area := tt.area.rect_scale.r
	testing.expect_value(t, area.w, 200)
	bottom :: proc(r: dvui.Rect_Physical) -> f32 {return r.y + r.h}
	right :: proc(r: dvui.Rect_Physical) -> f32 {return r.x + r.w}
	// The active tab covers the line, others are above it.
	testing.expect_value(t, bottom(border_rect(&tt.tabs[1])), bottom(area))
	testing.expect_value(t, bottom(border_rect(&tt.tabs[2])), bottom(area) - 1)
	testing.expect_value(t, border_rect(&tt.tabs[2]).x, right(border_rect(&tt.tabs[1])) + 4)
	testing.expect_value(t, border_rect(&tt.tabs[1]).x, 2)

	tt.settings.vertical = true
	tt.active = 2
	tabs_settle(&tt)
	area = tt.area.rect_scale.r
	testing.expect_value(t, right(border_rect(&tt.tabs[2])), right(area))
	testing.expect_value(t, right(border_rect(&tt.tabs[1])), right(area) - 1)
	testing.expect_value(t, border_rect(&tt.tabs[2]).y, bottom(border_rect(&tt.tabs[1])) + 4)
}

@(test)
test_tabs_choosing :: proc(t: ^testing.T) {
	tt: Tabs_Test
	tabs_test_begin(&tt, t, 4)
	defer widget_test_end(&tt, t, 1)
	tt.fixed = true
	all := []int{1, 2, 3, 4}
	for vertical in ([?]bool{false, true}) {
		tt.settings.vertical = vertical
		tt.disabled = {}
		tt.active = 1
		tt.chosen = 0
		next := dvui.Key.Down if vertical else dvui.Key.Right
		previous := dvui.Key.Up if vertical else dvui.Key.Left
		tabs_settle(&tt)
		click_at(&tt, dvui.rect_center(border_rect(&tt.tabs[2])))
		expect_tabs(&tt, all, 2, 2)
		testing.expect_value(t, tt.chosen, 1)
		// Arrows choose tabs and stop at the last one.
		tabs_key(&tt, next)
		expect_tabs(&tt, all, 3, 3)
		tabs_key(&tt, next)
		tabs_key(&tt, next)
		expect_tabs(&tt, all, 4, 4)
		testing.expect_value(t, tt.chosen, 3)
		tt.disabled = {3}
		tabs_settle(&tt)
		tabs_key(&tt, previous)
		expect_tabs(&tt, all, 2, 2)

		// All tabs are one stop for Tab, which goes to the active one.
		tabs_key(&tt, .Tab)
		testing.expect_value(t, tt.window.focused, tt.other.id)
		tt.active = 1
		tabs_settle(&tt)
		tabs_key(&tt, .Tab, {.Left_Shift})
		expect_tabs(&tt, all, 1, 1)
		testing.expect_value(t, tt.chosen, 4)

		// A disabled one and closing without a cross do nothing.
		click_at(&tt, dvui.rect_center(border_rect(&tt.tabs[3])))
		click_at(&tt, dvui.rect_center(border_rect(&tt.tabs[2])), .Middle)
		testing.expect_value(t, tt.active, 1)
		tabs_key(&tt, .Tab)
		tabs_key(&tt, .Delete)
		testing.expect_value(t, tt.chosen, 4)
		testing.expect_value(t, tt.closed, 0)
	}
}

@(test)
test_tabs_closing :: proc(t: ^testing.T) {
	tt: Tabs_Test
	tabs_test_begin(&tt, t, 3)
	defer widget_test_end(&tt, t, 1)
	tabs_settle(&tt)
	mouse_click(&tt, tt.other)
	tabs_settle(&tt)

	// Closing does not choose the tab and does not change focus.
	click_at(&tt, cross_pos(&tt, 2))
	expect_tabs(&tt, {1, 3}, 1, 0)
	testing.expect_value(t, tt.window.focused, tt.other.id)
	click_at(&tt, dvui.rect_center(border_rect(&tt.tabs[1])), .Middle)
	expect_tabs(&tt, {3}, 3, 0)
	testing.expect_value(t, tt.window.focused, tt.other.id)
	testing.expect_value(t, tt.chosen, 0)

	// The user can change his mind.
	for button in ([?]dvui.Mouse_Button{.Left, .Middle}) {
		dvui.window_add_mouse_button(&tt.window, button, .Press, cross_pos(&tt, 3))
		tabs_settle(&tt)
		mouse_button(&tt, tt.other, .Release, button)
		tabs_settle(&tt)
		testing.expect_value(t, tt.window.pointers[0].captured_by, 0)
	}
	expect_tabs(&tt, {3}, 3, 0)
	testing.expect_value(t, tt.closed, 2)

	tt.disabled = {3}
	tabs_settle(&tt)
	click_at(&tt, cross_pos(&tt, 3))
	click_at(&tt, cross_pos(&tt, 3), .Middle)
	expect_tabs(&tt, {3}, 3, 0)
	testing.expect_value(t, tt.closed, 2)
}

@(test)
test_tabs_focus_after_closing :: proc(t: ^testing.T) {
	tt: Tabs_Test
	tabs_test_begin(&tt, t, 5)
	defer widget_test_end(&tt, t, 1)
	tabs_settle(&tt)
	click_at(&tt, dvui.rect_center(border_rect(&tt.tabs[2])))
	tabs_key(&tt, .Delete, {.Left_Control})
	expect_tabs(&tt, {1, 2, 3, 4, 5}, 2, 2)
	tabs_key(&tt, .Delete)
	expect_tabs(&tt, {1, 3, 4, 5}, 3, 3)
	tabs_key(&tt, .Right)
	expect_tabs(&tt, {1, 3, 4, 5}, 4, 4)

	// The application asks before closing.
	tt.keep_open = true
	tabs_key(&tt, .Delete)
	testing.expect_value(t, tt.closed, 2)
	expect_tabs(&tt, {1, 3, 4, 5}, 4, 4)
	tt.dialog = true
	tabs_settle(&tt)
	mouse_click(&tt, tt.dialog_wd)
	tabs_settle(&tt)
	ordered_remove(&tt.numbers, 2)
	tt.active = 5
	tabs_settle(&tt)
	// The dialog keeps focus until it is closed.
	testing.expect_value(t, tt.window.focused, tt.dialog_wd.id)
	tt.dialog = false
	tabs_settle(&tt)
	expect_tabs(&tt, {1, 3, 5}, 5, 5)

	// The application gave focus to another widget.
	mouse_click(&tt, tt.other)
	tabs_settle(&tt)
	ordered_remove(&tt.numbers, 2)
	tt.active = 1
	tabs_settle(&tt)
	testing.expect_value(t, tt.window.focused, tt.other.id)

	tt.keep_open = false
	click_at(&tt, dvui.rect_center(border_rect(&tt.tabs[1])))
	tabs_key(&tt, .Delete)
	tabs_key(&tt, .Delete)
	expect_tabs(&tt, {}, 0, 0)
}

@(test)
test_tabs_scrolling :: proc(t: ^testing.T) {
	tt: Tabs_Test
	tabs_test_begin(&tt, t, 12)
	defer widget_test_end(&tt, t, 1)
	is_shown :: proc(tt: ^Tabs_Test, number: int) -> bool {
		r, area := border_rect(&tt.tabs[number]), tt.area.rect_scale.r
		if tt.settings.vertical do return r.y >= area.y - 0.01 && r.y + r.h <= area.y + area.h + 0.01
		return r.x >= area.x - 0.01 && r.x + r.w <= area.x + area.w + 0.01
	}
	for vertical in ([?]bool{false, true}) {
		tt.settings.vertical = vertical
		tt.above = 0
		tt.active = 12
		tabs_settle(&tt)
		testing.expect(t, is_shown(&tt, 12))
		testing.expect(t, !is_shown(&tt, 1))
		tt.active = 1
		tabs_settle(&tt)
		testing.expect(t, is_shown(&tt, 1))

		// A new one.
		append(&tt.numbers, 13)
		tt.active = 13
		tabs_settle(&tt)
		testing.expect(t, is_shown(&tt, 13))
		pop(&tt.numbers)
		tt.active = 1
		tabs_settle(&tt)

		// Choosing a tab which is only partially visible scrolls only as much as needed.
		partial := 0
		area := tt.area.rect_scale.r
		for number in tt.numbers {
			if is_shown(&tt, number) do continue
			partial = number
			break
		}
		r := border_rect(&tt.tabs[partial])
		visible := area.y + area.h - r.y if vertical else area.x + area.w - r.x
		testing.expectf(t, visible > 2, "Change sizes in the test, %v is visible", visible)
		click_at(&tt, {r.x + 8, r.y + 1} if vertical else {r.x + 1, r.y + r.h - 2})
		testing.expect_value(t, tt.active, partial)
		testing.expect(t, is_shown(&tt, partial))
		r = border_rect(&tt.tabs[partial])
		end := (area.y + area.h) - (r.y + r.h) if vertical else (area.x + area.w) - (r.x + r.w)
		testing.expectf(t, end < 5, "%v is left", end)

		// The user can scroll away and the area around does not move.
		tt.above = 300
		tt.active = 1
		tabs_settle(&tt)
		testing.expect_value(t, tt.outer.offset, dvui.Point{})
		tt.active = 12
		tabs_settle(&tt)
		testing.expect_value(t, tt.outer.offset, dvui.Point{})
	}
	tt.above = 0
	tt.settings.vertical = false
	tabs_settle(&tt)
	mouse_move(&tt, tt.tabs[12])
	dvui.window_add_mouse_wheel(&tt.window, .Horizontal, -20)
	tabs_settle(&tt)
	testing.expect(t, is_shown(&tt, 1))
	testing.expect(t, !is_shown(&tt, 12))
}

@(test)
test_tabs_custom_content :: proc(t: ^testing.T) {
	Custom_Test :: struct {
		using wt: Widget_Test,
		tabs:     int,
		buttons:  int,
	}
	ct: Custom_Test
	widget_test_begin(&ct, t)
	frame :: proc(wt: ^Widget_Test) {
		ct := container_of(wt, Custom_Test, "wt")
		if dvui.tabs() {
			tab := dvui.tab_begin(true, opts = {data_out = &wt.wds[0]})
			dvui.spacer({min_size_content = dvui.Size{30, 20}})
			if dvui.button("", opts = {data_out = &wt.wds[1], tab_index = 0}) do ct.buttons += 1
			if dvui.tab_end(tab) do ct.tabs += 1
		}
	}
	settle(&ct, frame)
	// The button is next to the empty space and the click belongs only to it.
	mouse_click(&ct, ct.wds[1])
	settle(&ct, frame)
	testing.expect_value(t, ct.buttons, 1)
	testing.expect_value(t, ct.tabs, 0)
	r := border_rect(&ct.wds[0])
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, {r.x + 10, r.y + 10})
	dvui.window_add_mouse_button(&ct.window, .Left, .Release, {r.x + 10, r.y + 10})
	settle(&ct, frame)
	testing.expect_value(t, ct.buttons, 1)
	testing.expect_value(t, ct.tabs, 1)
}

@(test)
test_tab_outside_of_tabs :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.box() {
			if dvui.tab(true, "Tab", opts = {data_out = &wt.wds[0]}) do wt.count += 1
		}
	}
	settle(&wt, frame)
	testing.expect(t, errors > 0)
	previous := errors
	mouse_click(&wt, wt.wds[0])
	settle(&wt, frame)
	testing.expect_value(t, errors, previous)
	testing.expect_value(t, wt.count, 1)
}

// Compares random clicks and keys with a simple model.
@(test)
test_tabs_random :: proc(t: ^testing.T) {
	for _ in 0 ..< 60 {
		tt: Tabs_Test
		tabs_test_begin(&tt, t, 1 + rand.int_max(8))
		defer widget_test_end(&tt, t, 1)
		tt.settings.vertical = rand.int_max(2) == 0
		tabs_settle(&tt)
		numbers := slice.clone_to_dynamic(tt.numbers[:], context.temp_allocator)
		active, focused := 1, 0
		next_number := len(numbers) + 1
		for _ in 0 ..< 40 {
			closed := -1
			index, _ := slice.linear_search(numbers[:], focused)
			action := rand.int_max(6)
			switch action {
			case 0:
				if next_number == len(tt.tabs) do break
				append(&numbers, next_number)
				append(&tt.numbers, next_number)
				next_number += 1
				tabs_settle(&tt)
			case 1, 2, 3:
				if len(numbers) == 0 do break
				i := rand.int_max(len(numbers))
				number := numbers[i]
				pos := cross_pos(&tt, number)
				if action == 1 do pos.x = border_rect(&tt.tabs[number]).x + 8
				if !dvui.rect_contains(tt.area.rect_scale.r, pos) do break
				click_at(&tt, pos, .Middle if action == 3 else .Left)
				if action == 1 {
					active, focused = number, number
				} else {
					closed = i
				}
			case 4:
				forward := rand.int_max(2) == 0
				key := dvui.Key.Right if forward else dvui.Key.Left
				if tt.settings.vertical do key = .Down if forward else .Up
				if focused == 0 do break
				tabs_key(&tt, key)
				index = clamp(index + (1 if forward else -1), 0, len(numbers) - 1)
				active, focused = numbers[index], numbers[index]
			case 5:
				if focused == 0 do break
				tabs_key(&tt, .Delete)
				closed = index
			}
			if closed != -1 {
				number := numbers[closed]
				ordered_remove(&numbers, closed)
				if active == number do active = numbers[min(closed, len(numbers) - 1)] if len(numbers) > 0 else 0
				if focused == number do focused = active
			}
			expect_tabs(&tt, numbers[:], active, focused)
			if testing.failed(t) do return
		}
	}
}
