package tests

import "../dvui"
import "core:math/rand"
import "core:slice"
import "core:strings"
import "core:testing"
import "core:time"

@(private = "file")
Rect :: dvui.Rect

// Colors of filled rects in the order of drawing. Other drawing is skipped.
@(private = "file")
drawn_colors :: proc(wt: ^Widget_Test) -> []dvui.Color_PMA {
	colors := make([dynamic]dvui.Color_PMA, context.temp_allocator)
	for call in wt.backend.draw_calls do if call.texture == nil do append(&colors, call.vertices[0].col)
	return colors[:]
}

@(private = "file")
expect_colors :: proc(wt: ^Widget_Test, expected: ..dvui.Color, loc := #caller_location) {
	expected_pma := make([]dvui.Color_PMA, len(expected), context.temp_allocator)
	for c, i in expected do expected_pma[i] = dvui.color_to_pma(c)
	actual := drawn_colors(wt)
	testing.expectf(wt.t, slice.equal(actual, expected_pma), "%v is not %v", actual, expected_pma, loc = loc)
}

// Widget with children which uses subwindow_begin directly. Its rect is relative to the window.
@(private = "file")
Layer :: struct {
	using wd: dvui.Widget_Data,
	previous: dvui.Subwindow_Previous,
	scale:    f32, // Of children. Zero means 1.
}

@(private = "file")
layer_procs := dvui.Widget_Procs {
	rect_for = proc(wd: ^dvui.Widget_Data, _: dvui.Id, size: dvui.Size, e: dvui.Expand, g: dvui.Gravity) -> Rect {
		return dvui.place_in(dvui.rect_just_size(dvui.widget_rect(wd, .Content)), size, e, g)
	},
	screen_rect_scale = proc(wd: ^dvui.Widget_Data, r: Rect) -> dvui.Rect_Scale {
		rs := dvui.widget_rect_scale(wd, .Content)
		if scale := (^Layer)(wd).scale; scale != 0 do rs.s *= scale
		return dvui.rect_to_rect_scale(rs, r)
	},
	min_size_for_child = proc(_: ^dvui.Widget_Data, _: dvui.Size) {},
}

@(private = "file")
layer_begin :: proc(
	l: ^Layer,
	init: dvui.Subwindow_Init,
	r: Rect,
	color: dvui.Color,
	id_extra := 0,
	loc := #caller_location,
) {
	opts := dvui.Options {
		id_extra   = id_extra,
		rect       = r,
		background = true,
		color_fill = color,
	}
	l.wd = dvui.widget_init(opts, &layer_procs, loc)
	l.previous = dvui.subwindow_begin(l, init)
	dvui.widget_draw_background(l)
	dvui.parent_set(l)
}

@(private = "file")
layer_end :: proc(l: ^Layer) {
	dvui.widget_finish(l)
	dvui.parent_reset(l)
	dvui.subwindow_end(l.previous)
}

@(test)
test_place_on_screen :: proc(t: ^testing.T) {
	place :: dvui.place_on_screen
	screen := Rect{10, 20, 100, 200}
	testing.expect_value(t, place(screen, {}, {20, 30, 40, 50}), Rect{20, 30, 40, 50})
	testing.expect_value(t, place(screen, {}, {-20, 200, 40, 50}), Rect{10, 170, 40, 50})
	testing.expect_value(t, place(screen, {}, {50, 0, 140, 250}), screen)

	// A menu below a button. It moves above it when there is more space.
	button := Rect{20, 40, 30, 20}
	testing.expect_value(t, place(screen, button, {20, 40, 40, 50}, .Vertical), Rect{20, 60, 40, 50})
	testing.expect_value(t, place(screen, button, {20, 40, 40, 190}, .Vertical), Rect{20, 60, 40, 160})
	button.y = 180
	testing.expect_value(t, place(screen, button, {20, 180, 40, 50}, .Vertical), Rect{20, 130, 40, 50})
	testing.expect_value(t, place(screen, button, {20, 180, 40, 190}, .Vertical), Rect{20, 20, 40, 160})
	testing.expect_value(t, place(screen, button, {90, 180, 40, 50}, .Horizontal), Rect{86, 170, 24, 50})
	testing.expect_value(t, place(screen, button, {20, 180, 40, 50}, .Horizontal), Rect{50, 170, 40, 50})
	button.x = 70
	testing.expect_value(t, place(screen, button, {70, 180, 40, 50}, .Horizontal), Rect{30, 170, 40, 50})

	// A part always stays visible.
	testing.expect_value(t, place({0, 0, 5, 5}, {}, {50, 50, 100, 10}), Rect{0, 0, 24, 10})
	testing.expect_value(t, place(screen, {0, 0, 500, 500}, {20, 30, 40, 50}, .Horizontal), Rect{10, 30, 24, 50})
}

@(test)
test_subwindow_order :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	// Text contains names of shown layers. Those with uppercase names are raisable.
	frame :: proc(wt: ^Widget_Test) {
		dvui.spacer({background = true, color_fill = dvui.GRAY, min_size_content = dvui.Size{10, 10}})
		a, b, c, d: Layer
		if strings.contains(wt.text, "A") {
			layer_begin(&a, {raisable = true}, {0, 0, 50, 50}, dvui.RED)
			if strings.contains(wt.text, "b") {
				layer_begin(&b, {}, {0, 0, 40, 40}, dvui.LIME)
				if strings.contains(wt.text, "c") {
					layer_begin(&c, {}, {0, 0, 30, 30}, dvui.BLUE)
					layer_end(&c)
				}
				layer_end(&b)
			}
			// It is not a child of b, but it is above the same subwindow.
			if strings.contains(wt.text, "d") {
				layer_begin(&d, {}, {0, 0, 20, 20}, dvui.YELLOW)
				layer_end(&d)
			}
			wt.wds[0] = a
			layer_end(&a)
		}
		e: Layer
		if strings.contains(wt.text, "E") {
			layer_begin(&e, {raisable = true}, {10, 10, 50, 50}, dvui.WHITE)
			wt.wds[1] = e
			layer_end(&e)
		}
		if wt.count > 0 do dvui.subwindow_raise(wt.wds[wt.count - 1].id)
		wt.count = 0
		dvui.spacer({background = true, color_fill = dvui.BLACK, min_size_content = dvui.Size{10, 10}})
	}

	wt.text = "Abc"
	settle(&wt, frame)
	expect_colors(&wt, dvui.GRAY, dvui.BLACK, dvui.RED, dvui.LIME, dvui.BLUE)
	wt.text = "AbcdE"
	settle(&wt, frame)
	expect_colors(&wt, dvui.GRAY, dvui.BLACK, dvui.RED, dvui.LIME, dvui.BLUE, dvui.YELLOW, dvui.WHITE)

	// Others move together with the raised one. The order is remembered.
	wt.count = 1
	testing.expect(t, run_frame(&wt, frame))
	settle(&wt, frame)
	expect_colors(&wt, dvui.GRAY, dvui.BLACK, dvui.WHITE, dvui.RED, dvui.LIME, dvui.BLUE, dvui.YELLOW)
	wt.count = 2
	settle(&wt, frame)
	expect_colors(&wt, dvui.GRAY, dvui.BLACK, dvui.RED, dvui.LIME, dvui.BLUE, dvui.YELLOW, dvui.WHITE)

	// A new one is on the top.
	wt.text = "E"
	testing.expect(t, run_frame(&wt, frame))
	testing.expect_value(t, len(wt.window.subwindows), 2)
	wt.text = "AdE"
	settle(&wt, frame)
	expect_colors(&wt, dvui.GRAY, dvui.BLACK, dvui.WHITE, dvui.RED, dvui.YELLOW)
	// Something new above a stays below others which are over a.
	wt.count = 2
	wt.text = "AbcdE"
	settle(&wt, frame)
	expect_colors(&wt, dvui.GRAY, dvui.BLACK, dvui.RED, dvui.YELLOW, dvui.LIME, dvui.BLUE, dvui.WHITE)
	wt.text = ""
	settle(&wt, frame)
	testing.expect_value(t, len(wt.window.subwindows), 1)
}

@(test)
test_subwindow_mouse :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	// The lower button is created later. Hidden means that the upper one ignores the mouse.
	frame :: proc(wt: ^Widget_Test) {
		if dvui.scroll_area({info = &wt.scroll}, {rect = Rect{0, 0, 200, 100}}) {
			if dvui.floating_widget({ignore_mouse = wt.hidden}, {rect = Rect{20, 20, 60, 60}}) {
				if dvui.button("A", opts = {expand = .Both, margin = Rect{}, data_out = &wt.wds[0]}) do wt.count += 1
			}
			if dvui.button("B", opts = {rect = Rect{0, 0, 200, 100}, data_out = &wt.wds[1]}) do wt.count += 100
			wt.text = ""
			for &e in dvui.events() {
				ev := e.kind.(dvui.Mouse_Event) or_continue
				if ev.action == .Position && dvui.event_match(&e, &wt.wds[1]) do wt.text = "hovered"
			}
			dvui.spacer({min_size_content = dvui.Size{10, 500}})
		}
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect_scale.r, dvui.Rect_Physical{20, 20, 60, 60})
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
	mouse_click(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 101)

	testing.expect_value(t, wt.text, "hovered")

	// Capture works also outside of the subwindow. The other button is there, but it is not hovered.
	mouse_button(&wt, wt.wds[0], .Press)
	run_frame(&wt, frame)
	mouse_move(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.pointers[0].captured_by, wt.wds[0].id)
	testing.expect_value(t, wt.text, "")
	mouse_button(&wt, wt.wds[1], .Release)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 101)

	// The wheel does not scroll the area below.
	wheel(&wt, {50, 50}, 1)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.scroll.offset.y, 0)
	wt.hidden = true
	settle(&wt, frame)
	mouse_click(&wt, wt.wds[0])
	wheel(&wt, {50, 50}, 0.5)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 201)
	testing.expect(t, wt.scroll.offset.y > 0)
}

@(test)
test_subwindow_disappears_under_mouse :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if !wt.hidden {
			if dvui.floating_widget({}, {rect = Rect{0, 0, 50, 50}, background = true}) {}
		}
		dvui.button("A", opts = {rect = Rect{0, 0, 50, 50}, data_out = &wt.wds[0]})
	}
	mouse_move(&wt, {})
	settle(&wt, frame)
	mouse_move(&wt, wt.wds[0])
	settle(&wt, frame)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Arrow)
	wt.hidden = true
	settle(&wt, frame)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Hand)
}

@(test)
test_subwindow_modal :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.button("A", opts = {rect = Rect{0, 0, 50, 50}, data_out = &wt.wds[0]}) do wt.count += 1
		if wt.hidden do return
		l: Layer
		layer_begin(&l, {modal = true}, {100, 0, 100, 100}, dvui.RED)
		if dvui.button("B", opts = {data_out = &wt.wds[1]}) do wt.count += 10
		over: Layer
		layer_begin(&over, {}, {0, 60, 40, 40}, dvui.BLUE)
		if dvui.button("C", opts = {data_out = &wt.wds[2]}) do wt.count += 100
		layer_end(&over)
		layer_end(&l)
	}
	wt.hidden = true
	settle(&wt, frame)

	// The button is pressed when the modal subwindow appears.
	mouse_button(&wt, wt.wds[0], .Press)
	run_frame(&wt, frame)
	testing.expect(t, wt.window.pointers[0].captured_by == wt.wds[0].id)
	testing.expect_value(t, wt.window.focused, wt.wds[0].id)
	wt.hidden = false
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.focused, 0)
	mouse_button(&wt, wt.wds[0], .Release)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.window.pointers[0].captured_by, 0)
	mouse_click(&wt, wt.wds[0])
	mouse_move(&wt, wt.wds[0])
	press_key(&wt, .Enter)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 0)
	testing.expect_value(t, wt.backend.cursor, dvui.Cursor.Arrow)

	// Widgets in it and in subwindows above it work.
	mouse_click(&wt, wt.wds[1])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 10)
	mouse_click(&wt, wt.wds[2])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 110)
	testing.expect_value(t, wt.window.focused, wt.wds[2].id)

	// Keyboard focus returns.
	wt.hidden = true
	settle(&wt, frame)
	testing.expect_value(t, wt.window.focused, wt.wds[0].id)
	press_key(&wt, .Enter)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 111)
}

@(test)
test_subwindow_focus :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	// Two buttons in the window and in each of two subwindows. Count selects shown subwindows by bits.
	frame :: proc(wt: ^Widget_Test) {
		buttons :: proc(wt: ^Widget_Test, first: int) {
			for i in first ..< first + 2 {
				dvui.button("A", opts = {id_extra = i, min_size_content = dvui.Size{8, 0}, data_out = &wt.wds[i]})
			}
		}
		buttons(wt, 0)
		for i in 0 ..< 2 {
			if wt.count & (1 << uint(i)) == 0 do continue
			opts := dvui.Options {
				id_extra = i,
				rect     = Rect{60 + 60 * f32(i), 0, 50, 0},
				padding  = dvui.rect_all(2),
			}
			if dvui.floating_widget({raisable = true}, opts) do buttons(wt, 2 + 2 * i)
		}
	}
	expect_focus :: proc(wt: ^Widget_Test, i: int, loc := #caller_location) {
		testing.expect_value(wt.t, wt.window.focused, wt.wds[i].id if i >= 0 else 0, loc)
	}
	click :: proc(wt: ^Widget_Test, i: int) {
		mouse_click(wt, wt.wds[i])
		settle(wt, frame)
		expect_focus(wt, i)
	}
	press :: proc(wt: ^Widget_Test, key: dvui.Key, mods: dvui.Mods = {}) {
		press_key(wt, key, mods)
		settle(wt, frame)
	}

	// New subwindows do not take keyboard focus.
	settle(&wt, frame)
	click(&wt, 0)
	wt.count = 3
	settle(&wt, frame)
	expect_focus(&wt, 0)
	// A click on its padding does not change it either.
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, {61, 1})
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, {61, 1})
	settle(&wt, frame)
	expect_focus(&wt, 0)

	// Tab and arrows stay in the subwindow.
	click(&wt, 2)
	press(&wt, .Tab)
	expect_focus(&wt, 3)
	press(&wt, .Right)
	expect_focus(&wt, 3)
	press(&wt, .Tab)
	expect_focus(&wt, -1)
	press(&wt, .Down)
	expect_focus(&wt, 2)
	press(&wt, .Tab, {.Left_Shift})
	expect_focus(&wt, -1)
	press(&wt, .Tab, {.Left_Shift})
	expect_focus(&wt, 3)

	// Each subwindow remembers its widget. A click on nothing in the window forgets the one in the window.
	click(&wt, 4)
	assert(dvui.window_begin(&wt.window))
	dvui.subwindow_focus(wt.window.subwindows[1].id)
	frame(&wt)
	dvui.window_end(&wt.window)
	expect_focus(&wt, 3)
	click(&wt, 1)
	click(&wt, 3)
	dvui.window_add_mouse_button(&wt.window, .Left, .Press, {10, 95})
	testing.expect_value(t, wt.window.focused, wt.wds[1].id)
	dvui.window_add_mouse_button(&wt.window, .Left, .Release, {10, 95})
	settle(&wt, frame)
	expect_focus(&wt, -1)
	click(&wt, 1)

	// When a subwindow disappears, the one with the last focus gets it, even when it is not the highest one.
	click(&wt, 4)
	click(&wt, 2)
	click(&wt, 1)
	click(&wt, 2)
	wt.count = 2
	settle(&wt, frame)
	expect_focus(&wt, 1)

	// The procedure finds the subwindow.
	assert(dvui.window_begin(&wt.window))
	dvui.focus_set(wt.wds[5].id)
	frame(&wt)
	dvui.window_end(&wt.window)
	expect_focus(&wt, 5)
	testing.expect_value(t, wt.window.focused_subwindow, wt.window.subwindows[1])
	wt.count = 0
	settle(&wt, frame)
	expect_focus(&wt, 1)
}

@(test)
test_subwindow_text_entry :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	Texts :: [2]strings.Builder
	@(static) texts: Texts
	for &b in texts do b = strings.builder_make()
	defer for &b in texts do strings.builder_destroy(&b)
	frame :: proc(wt: ^Widget_Test) {
		dvui.text_entry(&texts[0], opts = {rect = Rect{0, 0, 90, 30}, data_out = &wt.wds[0]})
		if dvui.floating_widget({}, {rect = Rect{0, 40, 90, 30}}) {
			dvui.text_entry(&texts[1], opts = {expand = .Both, data_out = &wt.wds[1]})
		}
	}
	settle(&wt, frame)
	for i in ([?]int{0, 1, 0, 1}) {
		wt.backend.now += time.Second
		mouse_click(&wt, wt.wds[i])
		run_frame(&wt, frame)
		dvui.window_add_text(&wt.window, "x")
		run_frame(&wt, frame)
		dvui.window_add_text(&wt.window, "y")
		run_frame(&wt, frame)
	}
	testing.expect_value(t, strings.to_string(texts[0]), "xyxy")
	testing.expect_value(t, strings.to_string(texts[1]), "xyxy")
}

@(test)
test_subwindow_scroll_boundary :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.scroll_area({info = &wt.scroll}, {rect = Rect{0, 0, 200, 100}}) {
			dvui.spacer({min_size_content = dvui.Size{10, 500}})
			if dvui.floating_widget({}, {rect = Rect{20, 50, 60, 100}}) {
				if dvui.scroll_area({}, {expand = .Both}) {
					if dvui.button("A", opts = {data_out = &wt.wds[0]}) do wt.count += 1
				}
				r := wt.wds[0].rect_scale.r
				if wt.hidden {
					dvui.scroll_to_rect(dvui.rect_offset(r, dvui.Point_Physical{0, 100}))
					dvui.scroll_drag({30, 150}, dvui.rect_offset(r, dvui.Point_Physical{0, 100}))
				}
			}
		}
	}
	settle(&wt, frame)
	wt.hidden = true
	mouse_click(&wt, wt.wds[0])
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 1)
	press_key(&wt, .Page_Down)
	press_key(&wt, .Down)
	run_frame(&wt, frame)
	mouse_button(&wt, wt.wds[0], .Press, .Touch_0)
	dvui.window_add_mouse_motion(&wt.window, {40, 57}, .Touch_0)
	dvui.window_add_mouse_motion(&wt.window, {40, 52}, .Touch_0)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.scroll.offset, dvui.Point{})
}

@(test)
test_floating_widget_layout :: proc(t: ^testing.T) {
	for content_scale in ([?]f32{1, 2}) {
		wt: Widget_Test
		widget_test_init(&wt, t, content_scale)
		defer widget_test_end(&wt, t, content_scale)

		frame :: proc(wt: ^Widget_Test) {
			from := dvui.Floating_Widget_Init {
				from = dvui.Point_Physical{60, 50},
			}
			child :: proc(wd: ^dvui.Widget_Data, color: dvui.Color) {
				size := dvui.Size{10, 6}
				dvui.spacer({min_size_content = size, background = true, color_fill = color, data_out = wd})
			}
			if dvui.box({}, {rect = Rect{0, 0, 20, 0}, data_out = &wt.wds[0]}) {
				if dvui.floating_widget(from, {padding = dvui.rect_all(1), data_out = &wt.wds[1]}) {
					child(&wt.wds[2], dvui.RED)
				}
				from.from_gravity = dvui.Gravity{1, 0}
				if dvui.floating_widget(from, {data_out = &wt.wds[3]}) do child(&wt.wds[4], dvui.LIME)
				// It is moved into the window only with from.
				if dvui.floating_widget({}, {rect = Rect{-5, 3, 0, 0}, data_out = &wt.wds[5]}) {
					child(&wt.wds[6], dvui.BLUE)
				}
				from = {
					from = dvui.Point_Physical{-20, 99},
				}
				if dvui.floating_widget(from, {data_out = &wt.wds[7]}) do child(&wt.wds[6], dvui.YELLOW)
			}
		}
		// Nothing is shown before sizes are known.
		testing.expect(t, run_frame(&wt, frame))
		testing.expect_value(t, len(wt.backend.draw_calls), 0)
		run_frame(&wt, frame)
		expect_colors(&wt, dvui.RED, dvui.LIME, dvui.BLUE, dvui.YELLOW)
		settle(&wt, frame)

		s := content_scale
		R :: dvui.Rect_Physical
		testing.expect_value(t, wt.wds[1].rect_scale, dvui.Rect_Scale{R{60 - 6 * s, 50 - 4 * s, 12 * s, 8 * s}, s})
		testing.expect_value(t, wt.wds[2].rect_scale.r, R{60 - 5 * s, 50 - 3 * s, 10 * s, 6 * s})
		testing.expect_value(t, wt.wds[3].rect_scale.r, R{60, 50 - 6 * s, 10 * s, 6 * s})
		testing.expect_value(t, wt.wds[5].rect_scale.r, R{-5 * s, 3 * s, 10 * s, 6 * s})
		testing.expect_value(t, wt.wds[7].rect_scale.r, R{0, 100 - 6 * s, 10 * s, 6 * s})
		// The parent does not count with them.
		testing.expect_value(t, wt.window.ids.states[wt.wds[0].id].min_size, dvui.Size{})
	}
}

@(test)
test_floating_widget_in_scaled_parent :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		l: Layer
		layer_begin(&l, {}, {10, 10, 100, 50}, dvui.RED)
		l.scale = 2
		if dvui.floating_widget({}, {rect = Rect{30, 40, 20, 0}, data_out = &wt.wds[0]}) {
			dvui.spacer({min_size_content = dvui.Size{5, 6}, data_out = &wt.wds[1]})
		}
		from := dvui.Floating_Widget_Init {
			from         = dvui.Point_Physical{195, 5},
			from_gravity = dvui.Gravity{1, 1},
		}
		if dvui.floating_widget(from) {
			dvui.spacer({min_size_content = dvui.Size{5, 6}, data_out = &wt.wds[2]})
		}
		layer_end(&l)
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect_scale, dvui.Rect_Scale{{30, 40, 20, 12}, 2})
	testing.expect_value(t, wt.wds[1].rect_scale, dvui.Rect_Scale{{30, 40, 10, 12}, 2})
	testing.expect_value(t, wt.wds[2].rect_scale, dvui.Rect_Scale{{190, 5, 10, 12}, 2})
}

@(test)
test_subwindow_rendering :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		R :: dvui.Rect_Physical
		previous_clip := dvui.clip({0, 0, 10, 10})
		previous_alpha := dvui.alpha(0.5)
		w := dvui.current_window()
		if dvui.floating_widget({}, {rect = Rect{50, 50, 40, 40}}) {
			// The gradient does not exist when the text is really drawn.
			g := dvui.Gradient {
				stops = {{dvui.RED, 0}, {dvui.RED, 1}},
			}
			dvui.rect_stroke({50, 50, 10, 10}, {}, dvui.BLUE, 1, after = true)
			dvui.rect_fill({150, 50, 10, 10}, {}, dvui.WHITE)
			clip := dvui.clip({50, 50, 5, 100})
			w.snap_to_pixels = false
			dvui.render_text(dvui.font_make(), "M", {{50.5, 50, 40, 40}, 1}, &g)
			w.snap_to_pixels = true
			dvui.clip_set(clip)
			slice.fill(g.stops, dvui.Gradient_Stop{})
			g = {}

			// Textures are rendered immediately.
			target := dvui.target_create(10, 10)
			count := len(wt.backend.draw_calls)
			previous := dvui.render_target_set({texture = target})
			dvui.rect_fill({0, 0, 10, 10}, {}, dvui.LIME)
			testing.expect_value(wt.t, len(wt.backend.draw_calls), count + 1)
			testing.expect_value(wt.t, wt.backend.draw_calls[count].target, target)

			// A subwindow is always rendered to the screen.
			if dvui.floating_widget({}, {rect = Rect{0, 0, 10, 10}}) {
				dvui.rect_fill({0, 0, 10, 10}, {}, dvui.YELLOW)
			}
			testing.expect_value(wt.t, w.render_target.texture, target)
			dvui.render_target_set(previous)
			dvui.texture_destroy(dvui.Texture(target))
			testing.expect_value(wt.t, len(wt.backend.draw_calls), count + 1)
		}
		testing.expect_value(wt.t, dvui.clip_get(), R{0, 0, 10, 10})
		dvui.alpha_set(previous_alpha)
		dvui.clip_set(previous_clip)
		dvui.rect_stroke({0, 0, 10, 10}, {}, dvui.GRAY, 1, after = true)
	}
	settle(&wt, frame)
	calls := wt.backend.draw_calls[:]
	if !testing.expect_value(t, len(calls), 6) do return
	// White fill, text, blue stroke and the yellow subwindow are after the lowest subwindow.
	testing.expect_value(t, calls[1].vertices[0].col.r, dvui.color_to_pma(dvui.GRAY).r)
	testing.expect_value(t, calls[2].vertices[0].col, dvui.Color_PMA(127))
	testing.expect_value(t, calls[2].clip, nil)
	testing.expect_value(t, calls[3].vertices[0].col, dvui.Color_PMA{127, 0, 0, 127})
	testing.expect_value(t, calls[3].clip, dvui.Rect_Physical{50, 50, 5, 50})
	bounds := dvui.triangles_make(calls[3].vertices, calls[3].indices).bounds
	testing.expect(t, bounds.x != f32(int(bounds.x)))
	for call in calls[1:] do testing.expect_value(t, call.target, nil)
	testing.expect(t, wt.window.snap_to_pixels)
}

// Glyphs move in the atlas after the text in the subwindow, but before it is drawn.
@(test)
test_subwindow_text_after_compacting_atlas :: proc(t: ^testing.T) {
	tw: Test_Window
	test_window_begin(&tw)
	LETTERS :: "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	small := dvui.font_make(size = 20)
	rs := dvui.Rect_Scale{{0, 0, 1000, 1000}, 1}
	dvui.render_text(small, "ab", rs, dvui.BLACK)
	expected := slice.clone(glyph_pixels(tw.backend.draw_calls[0], &tw.backend))
	defer delete(expected)

	if dvui.floating_widget({}, {rect = Rect{0, 0, 100, 100}}) do dvui.render_text(small, "ab", rs, dvui.BLACK)
	big := dvui.font_make(size = 300)
	for tw.window.fonts.cache.last_compact == 0 {
		big.size += 1
		dvui.render_text(big, LETTERS, rs, dvui.BLACK)
	}
	dvui.window_end(&tw.window)
	call := tw.backend.draw_calls[len(tw.backend.draw_calls) - 1]
	testing.expect_value(t, call.texture, tw.window.fonts.atlas)
	testing.expect(t, slice.equal(glyph_pixels(call, &tw.backend), expected))
	assert(dvui.window_begin(&tw.window))
}

// Compares order, focus and targets of events with a simple model while subwindows randomly appear and disappear.
@(test)
test_subwindow_random :: proc(t: ^testing.T) {
	COUNT :: 6
	State :: struct {
		shown:    [COUNT]bool,
		raisable: [COUNT]bool,
		parents:  [COUNT]int, // Lower than the index or -1.
		rects:    [COUNT]Rect,
		ids:      [COUNT]dvui.Id,
	}
	@(static) state: State
	draw :: proc(parent: int) {
		for i in 0 ..< COUNT {
			if !state.shown[i] || state.parents[i] != parent do continue
			l: Layer
			layer_begin(&l, {raisable = state.raisable[i]}, state.rects[i], dvui.RED, i)
			state.ids[i] = l.id
			draw(i)
			layer_end(&l)
		}
	}
	wt: Widget_Test
	widget_test_begin(&wt, t)
	w := &wt.window
	for _ in 0 ..< 300 {
		i := rand.int_max(COUNT)
		switch rand.int_max(4) {
		case 0, 1:
			state.shown[i] = !state.shown[i]
			if !state.shown[i] || w.ids.states[state.ids[i]].key.parent != 0 do break
			state.parents[i] = rand.int_max(i + 1) - 1
			state.raisable[i] = rand.int_max(2) == 0
			state.rects[i] = {rand.float32() * 150, rand.float32() * 80, rand.float32() * 90, rand.float32() * 50}
		}
		raised := rand.int_max(COUNT)
		assert(dvui.window_begin(w))
		draw(-1)
		for s in w.subwindows[1:] {
			if s.id != state.ids[raised] || !s.used do continue
			dvui.subwindow_raise(s.id)
			if s.raisable {
				last: ^dvui.Subwindow
				for other in w.subwindows do if other.raisable do last = other
				testing.expect(t, last == s)
			}
			dvui.focus_set(s.id)
			testing.expect(t, w.focused_subwindow == s && w.focused == s.id)
			break
		}
		dvui.window_end(w)

		// Subwindows which cannot be raised are in one block with the one below them.
		for s, index in w.subwindows[1:] {
			if s.raisable do continue
			start := index
			for w.subwindows[start].id != s.above {
				testing.expect(t, !w.subwindows[start].raisable)
				start -= 1
			}
		}
		found := false
		for s in w.subwindows do found ||= s == w.focused_subwindow
		testing.expect(t, found && w.focused == w.focused_subwindow.focused)
	}
}
