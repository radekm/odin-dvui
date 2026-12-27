package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:log"
import "core:math"
import "core:reflect"
import "core:slice"
import "core:testing"

// Window whose frames are made by run_frame. Its size is 200x100.
Widget_Test :: struct {
	t:       ^testing.T,
	backend: dvui_testing.Backend,
	window:  dvui.Window,
	// Input and output of the procedure which makes the frame.
	hidden:  bool,
	count:   int,
	text:    string,
	wds:     [8]dvui.Widget_Data,
	scroll:  dvui.Scroll_Info,
	init:    dvui.Scroll_Area_Init,
}

@(deferred_in = widget_test_end)
widget_test_begin :: proc(wt: ^Widget_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(wt, t, content_scale)
}

// Must be ended by widget_test_end.
widget_test_init :: proc(wt: ^Widget_Test, t: ^testing.T, content_scale: f32 = 1) {
	wt.t = t
	dvui_testing.init(&wt.backend, 200, 100)
	wt.backend.content_scale = content_scale
	dvui.window_init(&wt.window, dvui_testing.backend(&wt.backend), guarded_allocator())
	// Show final colors immediately.
	wt.window.fade_duration = 0
}

widget_test_end :: proc(wt: ^Widget_Test, _: ^testing.T, _: f32) {
	dvui.window_destroy(&wt.window)
	dvui_testing.destroy(&wt.backend)
}

// Returns whether another frame is needed.
run_frame :: proc(wt: ^Widget_Test, frame: proc(wt: ^Widget_Test)) -> bool {
	assert(dvui.window_begin(&wt.window))
	frame(wt)
	return dvui.window_end(&wt.window) != nil
}

settle :: proc(wt: ^Widget_Test, frame: proc(wt: ^Widget_Test), loc := #caller_location) {
	for _ in 0 ..< 10 {
		if !run_frame(wt, frame) do return
	}
	testing.fail_now(wt.t, "Frames do not settle", loc)
}

// Errors would fail the test, so count them instead.
count_errors :: proc(count: ^int) -> log.Logger {
	count_error :: proc(data: rawptr, level: log.Level, _: string, _: log.Options, _ := #caller_location) {
		if level == .Error do (^int)(data)^ += 1
	}
	return {count_error, count, .Debug, {}}
}

@(test)
test_place_in :: proc(t: ^testing.T) {
	avail := dvui.Rect{10, 20, 100, 50}
	testing.expect_value(t, dvui.place_in(avail, {20, 10}, .None, {}), dvui.Rect{10, 20, 20, 10})
	testing.expect_value(t, dvui.place_in(avail, {20, 10}, .None, {1, 0.5}), dvui.Rect{90, 40, 20, 10})
	testing.expect_value(t, dvui.place_in(avail, {20, 10}, .Horizontal, {1, 1}), dvui.Rect{10, 60, 100, 10})
	testing.expect_value(t, dvui.place_in(avail, {20, 10}, .Vertical, {1, 1}), dvui.Rect{90, 20, 20, 50})
	testing.expect_value(t, dvui.place_in(avail, {200, 100}, .None, {1, 1}), avail)
	testing.expect_value(t, dvui.place_in(avail, {10, 10}, .Ratio, {0.5, 0}), dvui.Rect{35, 20, 50, 50})
	testing.expect_value(t, dvui.place_in(avail, {400, 100}, .Ratio, {0, 1}), dvui.Rect{10, 45, 100, 25})
}

@(test)
test_options_override :: proc(t: ^testing.T) {
	full := dvui.Options {
		id_extra         = 1,
		name             = "name",
		tag              = "tag",
		data_out         = &dvui.Widget_Data{},
		tab_index        = 0,
		rect             = dvui.Rect{},
		expand           = .None,
		gravity_x        = 0,
		gravity_y        = 0,
		margin           = dvui.Rect{},
		border           = dvui.Rect{},
		padding          = dvui.Rect{},
		min_size_content = dvui.Size{},
		max_size_content = dvui.Size{},
		background       = false,
		corners          = dvui.Corner_Rect{},
		box_shadow       = dvui.Box_Shadow{},
		style            = .Content,
		color_fill       = dvui.Color{},
		color_fill_hover = dvui.Color{},
		color_fill_press = dvui.Color{},
		color_text       = dvui.Color{},
		color_text_hover = dvui.Color{},
		color_text_press = dvui.Color{},
		color_border     = dvui.Color{},
		ninepatch_fill   = &dvui.ninepatch_none,
		ninepatch_hover  = &dvui.ninepatch_none,
		ninepatch_press  = &dvui.ninepatch_none,
		font             = dvui.Font{},
		rotation         = 0,
		theme            = &dvui.theme_adwaita_light,
	}
	for o in ([]dvui.Options{dvui.options_override({}, full), dvui.options_override(full, {})}) {
		// It fails when a new field is missing in full or in options_override.
		for field in reflect.struct_fields_zipped(dvui.Options) {
			value := reflect.struct_field_value(o, field)
			bytes := ([^]u8)(value.data)[:field.type.size]
			testing.expectf(t, slice.any_of_proc(bytes, proc(b: u8) -> bool {return b != 0}), "%v is not set", field.name)
		}
	}

	o := dvui.options_override({margin = dvui.rect_all(5), expand = .Both}, {margin = dvui.Rect{}})
	testing.expect_value(t, o.margin, dvui.Rect{})
	testing.expect_value(t, o.expand, dvui.Expand.Both)
}

@(test)
test_options_color :: proc(t: ^testing.T) {
	theme := dvui.theme_adwaita_light
	theme.text_hover = dvui.LIME
	theme.styles[.App_1] = {fill = dvui.GRAY, text = dvui.BLUE}
	theme.styles[.App_2] = {fill_hover = dvui.RED, text_press = dvui.RED}

	o := dvui.Options{theme = &theme}
	testing.expect_value(t, dvui.options_color(o, .Fill_Hover), theme.fill_hover.?)
	testing.expect_value(t, dvui.options_color(o, .Text_Hover), dvui.LIME)
	testing.expect_value(t, dvui.options_color(o, .Text_Press), theme.text)
	o.style = .App_1
	testing.expect_value(t, dvui.options_color(o, .Fill_Hover), dvui.color_lighten(dvui.GRAY, -10))
	testing.expect_value(t, dvui.options_color(o, .Fill_Press), dvui.color_lighten(dvui.GRAY, -20))
	testing.expect_value(t, dvui.options_color(o, .Text_Hover), dvui.BLUE)
	testing.expect_value(t, dvui.options_color(o, .Border), theme.border)
	o.style = .App_2
	testing.expect_value(t, dvui.options_color(o, .Fill_Hover), dvui.RED)
	testing.expect_value(t, dvui.options_color(o, .Fill_Press), theme.fill_press.?)
	testing.expect_value(t, dvui.options_color(o, .Text_Press), dvui.RED)
	o.color_fill = dvui.BLUE
	theme.dark = true
	testing.expect_value(t, dvui.options_color(o, .Fill), dvui.BLUE)
	testing.expect_value(t, dvui.options_color(o, .Fill_Hover), dvui.color_lighten(dvui.BLUE, 10))
}

@(test)
test_box_packing :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t, content_scale = 2)

	// The window has 100x50 logical units.
	frame :: proc(wt: ^Widget_Test) {
		outer := dvui.Options {
			expand   = .Horizontal,
			margin   = dvui.Rect{1, 2, 3, 4},
			border   = dvui.rect_all(1),
			padding  = dvui.rect_all(2),
			data_out = &wt.wds[0],
		}
		size := dvui.Size{10, 8}
		if dvui.box({dir = .Horizontal}, outer) {
			dvui.spacer({min_size_content = size, data_out = &wt.wds[1]})
			dvui.spacer({min_size_content = size, gravity_x = 1, data_out = &wt.wds[2]})
			dvui.spacer({min_size_content = size, gravity_x = 0.5, gravity_y = 1, data_out = &wt.wds[3]})
			dvui.spacer({min_size_content = size, expand = .Horizontal, data_out = &wt.wds[4]})
			dvui.spacer({min_size_content = dvui.Size{6, 16}, expand = .Both, data_out = &wt.wds[5]})
			dvui.spacer({rect = dvui.Rect{50, 60, 0, 5}, min_size_content = size, data_out = &wt.wds[6]})
		}
	}
	testing.expect(t, run_frame(&wt, frame))
	settle(&wt, frame)

	// Content has size 90x16, 54 units remain for two expanded children.
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 100, 28})
	testing.expect_value(t, wt.wds[1].rect, dvui.Rect{0, 0, 10, 8})
	testing.expect_value(t, wt.wds[2].rect, dvui.Rect{80, 0, 10, 8})
	testing.expect_value(t, wt.wds[3].rect, dvui.Rect{40, 8, 10, 8})
	testing.expect_value(t, wt.wds[4].rect, dvui.Rect{10, 0, 37, 8})
	testing.expect_value(t, wt.wds[5].rect, dvui.Rect{47, 0, 33, 16})
	testing.expect_value(t, wt.wds[6].rect, dvui.Rect{50, 60, 10, 5})
	testing.expect_value(t, wt.wds[1].rect_scale, dvui.Rect_Scale{{8, 10, 20, 16}, 2})
	border := dvui.widget_rect_scale(&wt.wds[0], .Border)
	testing.expect_value(t, border, dvui.Rect_Scale{{2, 4, 192, 44}, 2})
	content := dvui.widget_rect_scale(&wt.wds[0], .Content)
	testing.expect_value(t, content, dvui.Rect_Scale{{8, 10, 180, 32}, 2})
}

@(test)
test_box_changes :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
			for i in 0 ..< wt.count {
				o := dvui.Options{id_extra = i, expand = .Horizontal, data_out = &wt.wds[i]}
				dvui.spacer(o)
			}
		}
		if dvui.box({dir = .Horizontal, equal_space = true}, {expand = .Horizontal}) {
			dvui.spacer({min_size_content = dvui.Size{30, 1}, data_out = &wt.wds[4]})
			dvui.spacer({min_size_content = dvui.Size{10, 1}, gravity_x = 1, data_out = &wt.wds[5]})
		}
	}
	wt.count = 4
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[3].rect, dvui.Rect{150, 0, 50, 0})
	testing.expect_value(t, wt.wds[4].rect, dvui.Rect{0, 0, 30, 1})
	testing.expect_value(t, wt.wds[5].rect, dvui.Rect{190, 0, 10, 1})

	// The box divides the space again when it has less children.
	wt.count = 2
	testing.expect(t, run_frame(&wt, frame))
	testing.expect_value(t, wt.wds[1].rect.w, 50)
	testing.expect(t, !run_frame(&wt, frame))
	testing.expect_value(t, wt.wds[1].rect.w, 100)
}

@(test)
test_label :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		dvui.label(wt.text, opts = {data_out = &wt.wds[0]})
		dvui.labelf("%v+%v", 1, 2, opts = {padding = dvui.Rect{}, data_out = &wt.wds[1]})
		wt.wds[2].min_size = dvui.font_text_size(dvui.font_make(), wt.text)
		wt.wds[3].min_size = dvui.font_text_size(dvui.font_make(), "1+2")
		dvui.label("line", opts = {rotation = math.PI / 2, padding = dvui.Rect{}, data_out = &wt.wds[4]})
		wt.wds[5].min_size = dvui.font_text_size(dvui.font_make(), "line")
	}
	wt.text = "100%"
	testing.expect(t, run_frame(&wt, frame))
	testing.expect(t, !run_frame(&wt, frame))
	text_size := wt.wds[2].min_size
	testing.expect_value(t, wt.wds[0].min_size, dvui.Size{text_size.w + 12, text_size.h + 12})
	testing.expect_value(t, wt.wds[1].min_size, wt.wds[3].min_size)
	expect_near(t, wt.wds[4].min_size.w, wt.wds[5].min_size.h)
	expect_near(t, wt.wds[4].min_size.h, wt.wds[5].min_size.w)

	// The label grows immediately, but shrinks one frame later.
	wt.text = "longer text"
	testing.expect(t, !run_frame(&wt, frame))
	testing.expect_value(t, wt.wds[0].rect.w, wt.wds[0].min_size.w)
	wt.text = "text"
	testing.expect(t, run_frame(&wt, frame))
	testing.expect(t, wt.wds[0].rect.w > wt.wds[0].min_size.w)
	testing.expect(t, !run_frame(&wt, frame))
	testing.expect_value(t, wt.wds[0].rect.w, wt.wds[0].min_size.w)
}

@(test)
test_label_ellipsis :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	// Each character has 4 vertices.
	count_characters :: proc(wt: ^Widget_Test) -> (count: int) {
		for call in wt.backend.draw_calls do count += len(call.vertices) / 4
		return
	}
	frame :: proc(wt: ^Widget_Test) {
		opts := dvui.Options {
			max_size_content = dvui.Size{wt.wds[0].min_size.w, dvui.UNLIMITED},
			padding          = dvui.Rect{},
		}
		dvui.label("iiiiiiiiiiiiiiiiiiii\niii", {no_ellipsis = wt.hidden}, opts)
	}
	run_frame(&wt, proc(wt: ^Widget_Test) {
		wt.wds[0].min_size = dvui.font_text_size(dvui.font_make(), "iiiii...")
	})
	settle(&wt, frame)
	testing.expect_value(t, count_characters(&wt), 5 + 3 + 3)
	wt.hidden = true
	settle(&wt, frame)
	testing.expect_value(t, count_characters(&wt), 20 + 3)
}

@(test)
test_label_vertical_clipping :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		dvui.label("Ů", opts = {rect = dvui.Rect{10, 10, 0, f32(wt.count)}, padding = dvui.Rect{}})
	}
	// The ring is above the line, but it is not cut off.
	settle(&wt, frame)
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
	testing.expect(t, wt.backend.draw_calls[0].vertices[0].pos.y < 10)
	testing.expect_value(t, wt.backend.draw_calls[0].clip, nil)

	// Text which does not fit does not cover widgets below.
	wt.count = 8
	settle(&wt, frame)
	clip, ok := wt.backend.draw_calls[0].clip.?
	testing.expect(t, ok && clip.y == 10 && clip.h == 8)
}

@(test)
test_background :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	run_frame(&wt, proc(wt: ^Widget_Test) {
		size := dvui.Size{10, 10}
		calls := &wt.backend.draw_calls
		dvui.spacer({min_size_content = size})
		testing.expect_value(wt.t, len(calls), 0)
		dvui.spacer({min_size_content = size, background = true, color_fill = dvui.RED})
		testing.expect_value(wt.t, len(calls), 1)
		testing.expect_value(wt.t, calls[0].vertices[0].col, dvui.Color_PMA{0xff, 0, 0, 0xff})
		dvui.spacer({min_size_content = size, border = dvui.rect_all(1)})
		testing.expect_value(wt.t, len(calls), 2)
		// Border on one side needs a background.
		dvui.spacer({min_size_content = size, border = dvui.Rect{1, 0, 0, 0}, style = .Highlight})
		testing.expect_value(wt.t, len(calls), 4)
		testing.expect_value(wt.t, calls[3].vertices[0].col, dvui.Color_PMA{0x35, 0x84, 0xe4, 0xff})
		dvui.spacer({min_size_content = size, box_shadow = dvui.Box_Shadow{}})
		testing.expect_value(wt.t, len(calls), 5)
		// Outside of the window.
		dvui.spacer({rect = dvui.Rect{300, 0, 10, 10}, background = true})
		testing.expect_value(wt.t, len(calls), 5)
	})
}

@(test)
test_ids :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	item :: proc(wd: ^dvui.Widget_Data, loc := #caller_location) {
		dvui.spacer({data_out = wd}, loc)
	}
	frame :: proc(wt: ^Widget_Test) {
		if !wt.hidden {
			for i in 0 ..< 2 {
				if dvui.box({}, {id_extra = i, data_out = &wt.wds[i]}) {
					dvui.spacer({data_out = &wt.wds[2 + i]})
				}
			}
		}
		item(&wt.wds[4]); item(&wt.wds[5])
		id := dvui.id_get()
		testing.expect(wt.t, id != 0)
	}
	settle(&wt, frame)
	first := wt.wds
	for a, i in wt.wds[:6] {
		testing.expect(t, a.id != 0)
		for b in wt.wds[:i] do testing.expect(t, a.id != b.id)
	}
	count := len(wt.window.ids.states)
	testing.expect_value(t, count, 7)

	testing.expect(t, !run_frame(&wt, frame))
	for wd, i in wt.wds[:6] do testing.expect_value(t, wd.id, first[i].id)

	// IDs of widgets which disappeared are not used again.
	wt.hidden = true
	settle(&wt, frame)
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.window.ids.states), 3)
	testing.expect_value(t, len(wt.window.ids.by_key), 3)
	wt.hidden = false
	testing.expect(t, run_frame(&wt, frame))
	testing.expect(t, wt.wds[0].id > first[5].id)
	testing.expect_value(t, wt.wds[4].id, first[4].id)
}

@(test)
test_id_before_widget :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	run_frame(&wt, proc(wt: ^Widget_Test) {
		loc := #location()
		for i in 0 ..< 3 {
			id := dvui.id_get(i, loc)
			testing.expect_value(wt.t, dvui.id_get(i, loc), id)
			testing.expect_value(wt.t, dvui.min_size_get(id), nil)
			dvui.spacer({id_extra = i, data_out = &wt.wds[0]}, loc)
			testing.expect_value(wt.t, wt.wds[0].id, id)
			testing.expect(wt.t, !wt.wds[0].duplicate)
		}
	})
}

@(test)
test_duplicate_ids :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)

	frame :: proc(wt: ^Widget_Test) {
		for i in 0 ..< 3 do dvui.spacer({min_size_content = dvui.Size{10, 10}, data_out = &wt.wds[i]})
	}
	settle(&wt, frame)
	first := wt.wds
	testing.expect_value(t, errors, 1)
	testing.expect(t, first[0].id != first[1].id && first[1].id != first[2].id && first[0].id != first[2].id)
	testing.expect(t, !first[0].duplicate && first[1].duplicate && first[2].duplicate)
	// Red outlines.
	testing.expect_value(t, len(wt.backend.draw_calls), 2)
	testing.expect_value(t, wt.backend.draw_calls[0].vertices[0].col.r, wt.backend.draw_calls[0].vertices[0].col.a)

	// Each widget has its own state, so nothing changes in next frames.
	testing.expect(t, !run_frame(&wt, frame))
	for wd, i in wt.wds[:3] do testing.expect_value(t, wd.id, first[i].id)
	testing.expect_value(t, errors, 1)
}

// Rounding errors must not look like a change.
@(test)
test_box_many_expanded :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.box({dir = .Horizontal, equal_space = wt.hidden}, {expand = .Both, id_extra = int(wt.hidden)}) {
			for i in 0 ..< wt.count do dvui.spacer({id_extra = i, expand = .Both})
		}
	}
	for equal_space in ([]bool{false, true}) {
		for count in ([]int{50, 100, 1000}) {
			wt.hidden, wt.count = equal_space, count
			for width := f32(200); width < 2600; width += 113 {
				wt.backend.pixel_size.w, wt.backend.window_size.w = width, width
				settle(&wt, frame)
			}
		}
	}
}

@(test)
test_unfinished_widgets :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)

	run_frame(&wt, proc(wt: ^Widget_Test) {
		if dvui.box({}, {data_out = &wt.wds[0]}) do _ = dvui.box_begin()
		testing.expect_value(wt.t, dvui.parent_get(), &wt.window.wd)
	})
	// Message, both boxes and the window.
	testing.expect_value(t, errors, 4)

	// The same error is not logged in every frame.
	errors = 0
	for _ in 0 ..< 3 {
		run_frame(&wt, proc(wt: ^Widget_Test) {
			dvui.spacer({expand = .Vertical})
			dvui.spacer()
			dvui.spacer()
		})
	}
	testing.expect_value(t, errors, 2)
}

@(test)
test_tags :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)

	frame :: proc(wt: ^Widget_Test) {
		if wt.count == 1 {
			tag, ok := dvui.tag_get("a")
			testing.expect(wt.t, ok && tag.id == wt.wds[0].id && !tag.used)
		}
		if !wt.hidden {
			// Names do not have to be constants.
			name := []u8{'a'}
			opts := dvui.Options{min_size_content = dvui.Size{10, 10}, tag = string(name), data_out = &wt.wds[0]}
			dvui.spacer(opts)
			name[0] = 'x'
			tag, ok := dvui.tag_get("a")
			testing.expect(wt.t, ok && tag.id == wt.wds[0].id && tag.rect == wt.wds[0].rect_scale.r && tag.visible)
		}
		dvui.spacer({rect = dvui.Rect{300, 0, 10, 10}, tag = "outside"})
		testing.expect(wt.t, !dvui.tag_get("outside").visible)
		_, ok := dvui.tag_get("missing")
		testing.expect(wt.t, !ok)
	}
	settle(&wt, frame)
	wt.count = 1
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.window.tags), 2)
	wt.hidden = true
	run_frame(&wt, frame)
	wt.count = 0
	run_frame(&wt, frame)
	testing.expect_value(t, len(wt.window.tags), 1)
	testing.expect_value(t, errors, 0)

	for _ in 0 ..< 3 {
		run_frame(&wt, proc(_: ^Widget_Test) {
			for i in 0 ..< 3 do dvui.spacer({id_extra = i, tag = "same"})
		})
	}
	testing.expect_value(t, errors, 1)
}

@(test)
test_data :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	run_frame(&wt, proc(wt: ^Widget_Test) {
		a, b := dvui.id_get(1), dvui.id_get(2)
		testing.expect_value(wt.t, dvui.data_get(a, "x", int) or_else 5, 5)
		testing.expect(wt.t, dvui.data_get_ptr(a, "x", int) == nil)
		// Names do not have to be constants.
		name := []u8{'x'}
		dvui.data_set(a, string(name), 1)
		name[0] = 'y'
		dvui.data_set(b, "x", f32(2))
		testing.expect_value(wt.t, dvui.data_get(a, "x", int), 1)
		testing.expect_value(wt.t, dvui.data_get(b, "x", f32), 2)

		ptr := dvui.data_get_ptr_default(a, "x", 10)
		testing.expect_value(wt.t, ptr^, 1)
		dvui.data_set(a, "x", 3)
		testing.expect_value(wt.t, ptr^, 3)
		testing.expect_value(wt.t, dvui.data_get_ptr_default(a, "z", 10)^, 10)

		dvui.data_set_slice(a, "slice", []int{1, 2, 3})
		old := dvui.data_get_slice(a, "slice", int)
		dvui.data_set_slice(a, "slice", old[1:])
		slice, ok := dvui.data_get_slice(a, "slice", int)
		testing.expect(wt.t, ok && len(slice) == 2 && slice[0] == 2 && slice[1] == 3)
		testing.expect_value(wt.t, old[0], 1)
		dvui.data_set_slice(a, "slice", []int{})
		slice, ok = dvui.data_get_slice(a, "slice", int)
		testing.expect(wt.t, ok && len(slice) == 0)

		dvui.data_remove(a, "x")
		dvui.data_remove(a, "missing")
		_, ok = dvui.data_get(a, "x", int)
		testing.expect(wt.t, !ok)
	})
	testing.expect_value(t, len(wt.window.data.values), 3)
}

// Slices stored whole and by elements must not be mixed up.
@(test)
test_data_slice_type :: proc(t: ^testing.T) {
	when testing.INLINE do return
	// The test ends in the middle of a frame, so nothing is freed.
	context.allocator = context.temp_allocator
	wt := new(Widget_Test)
	widget_test_init(wt, t)
	assert(dvui.window_begin(&wt.window))
	dvui.data_set(1, "x", []int{1, 2, 3})
	testing.expect_assert(t, `"x" is stored as []int, not Data_Slice($T=int)`)
	_ = dvui.data_get_slice(1, "x", int)
}

@(test)
test_data_lifetime :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		if wt.hidden do return
		if dvui.box({}, {data_out = &wt.wds[0]}) {
			dvui.spacer({data_out = &wt.wds[1]})
			dvui.data_get_ptr_default(wt.wds[1].id, "retained", 0)^ += 1
			dvui.data_get_ptr_default(wt.wds[1].id, "temporary", 0)^ += 1
			dvui.data_retain(wt.wds[1].id, "retained")
			wt.count = dvui.data_get(wt.wds[1].id, "retained", int)
		}
	}
	run_frame(&wt, frame)
	run_frame(&wt, frame)
	testing.expect_value(t, wt.count, 2)
	testing.expect_value(t, len(wt.window.data.values), 3) // One is from the box.
	previous := wt.wds

	wt.hidden = true
	for _ in 0 ..< 3 do run_frame(&wt, frame)
	testing.expect_value(t, len(wt.window.data.values), 1)

	// The retained value also keeps the ID of the parent, otherwise the spacer would get a different one.
	wt.hidden = false
	testing.expect(t, run_frame(&wt, frame))
	testing.expect_value(t, wt.wds[0].id, previous[0].id)
	testing.expect_value(t, wt.wds[1].id, previous[1].id)
	testing.expect_value(t, wt.count, 3)

	wt.hidden = true
	run_frame(&wt, proc(wt: ^Widget_Test) {
		testing.expect_value(wt.t, dvui.data_get(wt.wds[1].id, "retained", int), 3)
		dvui.data_retain(wt.wds[1].id, "retained", false)
	})
	for _ in 0 ..< 2 do run_frame(&wt, frame)
	testing.expect_value(t, len(wt.window.data.values), 0)
	testing.expect_value(t, len(wt.window.ids.states), 0)
}

@(test)
test_group_box :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)

	frame :: proc(wt: ^Widget_Test) {
		opts := dvui.Options {
			border = dvui.Rect{2, 0, 1, 0},
		}
		if wt.hidden do opts.max_size_content = dvui.Size{10, dvui.UNLIMITED}
		if dvui.group_box(wt.text, opts) {
			wt.count = len(wt.backend.draw_calls)
			dvui.spacer({min_size_content = dvui.Size{20, 30}, data_out = &wt.wds[1]})
			wt.wds[0] = dvui.parent_get()^
		}
		testing.expect(wt.t, dvui.parent_get() == &wt.window.wd)
		wt.wds[2].min_size = dvui.font_text_size(wt.window.theme.font_body, wt.text)
	}

	EDGES :: 2 * (6 + 2 + 6)
	wt.text = "Title"
	settle(&wt, frame)
	title := wt.wds[2].min_size
	half := title.h / 2 - 1
	testing.expect_value(t, wt.wds[0].options.border, dvui.rect_all(2))
	// The box is wide enough for the title.
	testing.expect_value(t, wt.wds[0].rect.w, title.w + 12 + EDGES)
	testing.expect_value(t, wt.wds[0].rect.h, 30 + EDGES + 2 * half)
	testing.expect_value(t, wt.wds[1].rect_scale.r, dvui.Rect_Physical{14, 14 + 2 * half, 20, 30})
	// Title and border, which has a gap for the title.
	testing.expect_value(t, wt.count, 2)
	line := dvui.Triangles {
		vertices = wt.backend.draw_calls[1].vertices,
		indices  = wt.backend.draw_calls[1].indices,
	}
	y := 6 + half + 1
	testing.expect_value(t, coverage_at(line, {14 + title.w / 2, y}), 0)
	testing.expect(t, coverage_at(line, {12, y}) > 0.9)
	testing.expect(t, coverage_at(line, {14 + title.w + 12 + 3, y}) > 0.9)
	testing.expect(t, coverage_at(line, {7, y + 20}) > 0.9)

	// The title does not fit.
	wt.hidden = true
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect.w, 10 + EDGES)

	wt.hidden = false
	wt.text = ""
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect.w, 20 + EDGES)
	testing.expect_value(t, wt.wds[0].rect.h, 30 + EDGES)
	testing.expect_value(t, wt.count, 1)
}

@(test)
test_separator :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	settle(&wt, proc(wt: ^Widget_Test) {
		dvui.separator({expand = .Horizontal, data_out = &wt.wds[0]})
	})
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 200, 1})
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
	testing.expect_value(t, wt.backend.draw_calls[0].vertices[0].col, dvui.color_to_pma(wt.window.theme.border))
}
