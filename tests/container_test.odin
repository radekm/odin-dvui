package tests

import "../dvui"
import "core:math"
import "core:math/rand"
import "core:slice"
import "core:strings"
import "core:testing"

@(test)
test_overlay :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.overlay({padding = dvui.rect_all(5), expand = .Horizontal, data_out = &wt.wds[0]}) {
			dvui.spacer({min_size_content = dvui.Size{50, 10}, data_out = &wt.wds[1]})
			dvui.spacer({min_size_content = dvui.Size{20, 40}, gravity_x = 1, data_out = &wt.wds[2]})
			dvui.spacer({min_size_content = dvui.Size{10, 10}, expand = .Both, data_out = &wt.wds[3]})
			dvui.spacer({min_size_content = dvui.Size{10, 10}, gravity_x = 0.5, gravity_y = 1, data_out = &wt.wds[4]})
		}
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 200, 50})
	testing.expect_value(t, dvui.Size{60, 50}, min_size_after_frame(&wt, wt.wds[0].id))
	testing.expect_value(t, wt.wds[1].rect, dvui.Rect{0, 0, 50, 10})
	testing.expect_value(t, wt.wds[2].rect, dvui.Rect{170, 0, 20, 40})
	testing.expect_value(t, wt.wds[3].rect, dvui.Rect{0, 0, 190, 40})
	testing.expect_value(t, wt.wds[4].rect, dvui.Rect{90, 30, 10, 10})
	testing.expect_value(t, wt.wds[1].rect_scale.r, dvui.Rect_Physical{5, 5, 50, 10})
}

@(private = "file")
min_size_after_frame :: proc(wt: ^Widget_Test, id: dvui.Id) -> dvui.Size {
	return wt.window.ids.states[id].min_size.? or_else {}
}

@(private = "file")
Flexbox_Test :: struct {
	using wt:  Widget_Test,
	settings:  dvui.Flexbox_Init,
	width:     Maybe(f32), // Of the content. Nil means that the parent decides.
	sizes:     []dvui.Size,
	children:  [16]dvui.Widget_Data,
	positions: [16][2]int,
	id:        dvui.Id,
}

@(private = "file")
flexbox_frame :: proc(wt: ^Widget_Test) {
	ft := container_of(wt, Flexbox_Test, "wt")
	opts := dvui.Options {
		padding = dvui.rect_all(5),
	}
	if width, ok := ft.width.?; ok do opts.rect = dvui.Rect{0, 0, width + 10, 0}
	f := dvui.flexbox_begin(ft.settings, opts)
	defer dvui.flexbox_end(f)
	ft.id = f.id
	for size, i in ft.sizes {
		// Expand and gravity do not matter.
		o := dvui.Options {
			id_extra         = i,
			min_size_content = size,
			expand           = .Both,
			gravity_x        = 1,
			data_out         = &ft.children[i],
		}
		if dvui.box({}, o) do ft.positions[i] = {f.row, f.col}
	}
}

@(test)
test_flexbox :: proc(t: ^testing.T) {
	ft: Flexbox_Test
	widget_test_begin(&ft, t)
	ft.sizes = {{30, 10}, {40, 20}, {50, 10}, {20, 10}}
	ft.settings.justify_content = .Start

	// Everything fits.
	settle(&ft, flexbox_frame)
	testing.expect_value(t, ft.children[3].rect, dvui.Rect{120, 0, 20, 10})
	testing.expect_value(t, min_size_after_frame(&ft, ft.id), dvui.Size{150, 30})

	ft.width = 80
	settle(&ft, flexbox_frame)
	testing.expect_value(t, ft.children[0].rect, dvui.Rect{0, 0, 30, 10})
	testing.expect_value(t, ft.children[1].rect, dvui.Rect{30, 0, 40, 20})
	testing.expect_value(t, ft.children[2].rect, dvui.Rect{0, 20, 50, 10})
	testing.expect_value(t, ft.children[3].rect, dvui.Rect{50, 20, 20, 10})
	testing.expect_value(t, ft.positions[3], [2]int{1, 1})
	testing.expect_value(t, ft.children[2].rect_scale.r, dvui.Rect_Physical{5, 25, 50, 10})
	testing.expect_value(t, min_size_after_frame(&ft, ft.id), dvui.Size{150, 40})

	// Both rows are 70 wide.
	ft.settings.justify_content = .Center
	settle(&ft, flexbox_frame)
	testing.expect_value(t, ft.children[0].rect.x, 5)
	testing.expect_value(t, ft.children[2].rect.x, 5)
	ft.sizes = {{30, 10}, {30, 20}, {50, 10}, {10, 10}}
	settle(&ft, flexbox_frame)
	testing.expect_value(t, ft.children[0].rect.x, 10)

	// The second row starts by one higher and all children except for the first in a row by two more to the left.
	ft.settings.border_collapse = {2, 1}
	ft.width = 58
	settle(&ft, flexbox_frame)
	testing.expect_value(t, ft.children[1].rect, dvui.Rect{28, 0, 30, 20})
	testing.expect_value(t, ft.children[2].rect, dvui.Rect{0, 19, 50, 10})
	testing.expect_value(t, ft.children[3].rect, dvui.Rect{48, 19, 10, 10})
	testing.expect_value(t, min_size_after_frame(&ft, ft.id), dvui.Size{124, 39})

	// A child is never wider than the flexbox.
	ft.settings = {}
	ft.width = 25
	settle(&ft, flexbox_frame)
	for wd, i in ft.children[:3] {
		testing.expect_value(t, wd.rect.x, 0)
		testing.expect_value(t, wd.rect.w, 25)
		testing.expect_value(t, ft.positions[i], [2]int{i, 0})
	}
}

// The width which the flexbox wants must be enough for a single row in spite of rounding errors.
@(test)
test_flexbox_single_row :: proc(t: ^testing.T) {
	for _ in 0 ..< 100 {
		ft: Flexbox_Test
		widget_test_begin(&ft, t, rand.float32_range(0.5, 2))
		ft.backend.pixel_size.w, ft.backend.window_size.w = 5000, 5000
		sizes: [16]dvui.Size
		for &size in sizes do size = {rand.float32_range(0, 100), 10}
		ft.sizes = sizes[:]
		settle(&ft, flexbox_frame)
		testing.expect_value(t, ft.positions[15], [2]int{0, 15})
	}
}

@(test)
test_scale :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t, content_scale = 2)

	// The window has 100x50 logical units.
	frame :: proc(wt: ^Widget_Test) {
		if dvui.scale(0.5, {padding = dvui.rect_all(5), expand = .Horizontal, data_out = &wt.wds[0]}) {
			dvui.spacer({min_size_content = dvui.Size{40, 10}, gravity_x = 1, data_out = &wt.wds[1]})
			dvui.spacer({min_size_content = dvui.Size{20, 10}, expand = .Horizontal, data_out = &wt.wds[2]})
			dvui.spacer({rect = dvui.Rect{0, 20, 0, 5}, expand = .Horizontal, data_out = &wt.wds[3]})
			if dvui.scale(4) do dvui.spacer({min_size_content = dvui.Size{5, 5}, data_out = &wt.wds[4]})
		}
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 100, 30})
	testing.expect_value(t, min_size_after_frame(&wt, wt.wds[0].id), dvui.Size{30, 30})
	testing.expect_value(t, wt.wds[1].rect, dvui.Rect{140, 0, 40, 10})
	testing.expect_value(t, wt.wds[1].rect_scale, dvui.Rect_Scale{{150, 10, 40, 10}, 1})
	testing.expect_value(t, wt.wds[2].rect, dvui.Rect{0, 10, 180, 10})
	testing.expect_value(t, wt.wds[3].rect, dvui.Rect{0, 20, 180, 5})
	testing.expect_value(t, wt.wds[4].rect_scale, dvui.Rect_Scale{{10, 30, 20, 20}, 4})
}

// Widgets inside must look the same as when the whole window has the scale.
@(test)
test_scale_same_as_window :: proc(t: ^testing.T) {
	Scale_Test :: struct {
		using wt: Widget_Test,
		factor:   f32,
		checked:  bool,
		value:    f32,
		choice:   int,
		entry:    strings.Builder,
	}
	content :: proc(st: ^Scale_Test) {
		if dvui.scroll_area({}, {expand = .Both}) {
			if dvui.expander("Expander", {default_expanded = true}) do dvui.label("Žluťoučký kůň\nmore lines")
			if dvui.flexbox({}, {expand = .Horizontal}) {
				for i in 0 ..< 5 do dvui.labelf("item %v", i, opts = {id_extra = i, border = dvui.rect_all(1)})
			}
			if dvui.virtual_parent() do dvui.checkbox(&st.checked, "Checkbox")
			a := dvui.alignment_begin()
			for text, i in ([?]string{"Short", "A bit longer"}) {
				if dvui.box({dir = .Horizontal}, {id_extra = i}) {
					dvui.label(text)
					dvui.alignment_spacer(&a)
					dvui.slider(&st.value, opts = {min_size_content = dvui.Size{40, 12}})
				}
			}
			dvui.alignment_end(&a)
			if dvui.focus_group() {
				dvui.text_entry(&st.entry, opts = {tag = "entry"})
				dvui.spacer({rect = dvui.Rect{5, 5, 0, 3}, expand = .Horizontal, border = dvui.rect_all(1)})
			}
			dvui.dropdown(&st.choice, []string{"first", "second"}, opts = {data_out = &st.wds[0]})
			if dvui.text_layout() do dvui.text_add("Some longer text which does not fit into one line")
		}
		// Its position is in units of the window.
		pos := dvui.Point{30, 20} * st.factor
		if dvui.floating_window({}, {rect = dvui.Rect{pos.x, pos.y, 0, 0}}) do dvui.label("Window")
	}
	frame :: proc(wt: ^Widget_Test) {
		st := container_of(wt, Scale_Test, "wt")
		if st.factor == 1 {
			if dvui.overlay({expand = .Both}) do content(st)
		} else if dvui.scale(st.factor, {expand = .Both}) {
			content(st)
		}
	}

	for factor in ([?]f32{0.75, 1.5, 2}) {
		tests: [2]Scale_Test
		for &st, i in tests {
			widget_test_init(&st, t, factor if i == 0 else 1)
			st.factor = 1 if i == 0 else factor
			st.backend.pixel_size, st.backend.window_size = {600, 900}, {600, 900}
			settle(&st, frame)
			mouse_click(&st, st.wds[0])
			settle(&st, frame)
			testing.expect(t, len(st.window.subwindows) == 3, "The menu is not open")
		}
		calls, other_calls := tests[0].backend.draw_calls[:], tests[1].backend.draw_calls[:]
		testing.expect(t, len(calls) > 20)
		testing.expect_value(t, len(other_calls), len(calls))
		for call, i in calls[:min(len(calls), len(other_calls))] {
			same := slice.equal(call.indices, other_calls[i].indices) && len(call.vertices) == len(other_calls[i].vertices)
			if same {
				for v, j in call.vertices {
					other := other_calls[i].vertices[j]
					distance := v.pos - other.pos
					same &&= v.col == other.col && max(abs(distance.x), abs(distance.y)) < 0.01
				}
			}
			testing.expectf(t, same, "Factor %v, draw call %v differs", factor, i)
		}
		for &st in tests {
			strings.builder_destroy(&st.entry)
			widget_test_end(&st, t, 1)
		}
	}
}

@(test)
test_scale_limits :: proc(t: ^testing.T) {
	Scale_Test :: struct {
		using wt: Widget_Test,
		factor:   f32,
		value:    f32,
	}
	st: Scale_Test
	widget_test_begin(&st, t)
	frame :: proc(wt: ^Widget_Test) {
		st := container_of(wt, Scale_Test, "wt")
		if dvui.scale(st.factor, {expand = .Both, data_out = &st.wds[0]}) {
			if dvui.scroll_area({}, {expand = .Both}) {
				dvui.label("Text")
				dvui.slider(&st.value)
				if dvui.text_layout() do dvui.text_add("Text")
			}
			if dvui.floating_window() do dvui.label("Window")
		}
	}
	for factor in ([?]f32{0, -1, math.nan_f32(), math.inf_f32(1), 1e-30, 1e30}) {
		st.factor = factor
		settle(&st, frame)
		size := min_size_after_frame(&st, st.wds[0].id)
		testing.expectf(t, size.w >= 0 && size.w < 1e9 && size.h >= 0 && size.h < 1e9, "Size %v for %v", size, factor)
		for call in st.backend.draw_calls {
			for v in call.vertices do testing.expect(t, !math.is_nan(v.pos.x) && !math.is_nan(v.pos.y))
		}
	}
}

@(test)
test_expander :: proc(t: ^testing.T) {
	Expander_Test :: struct {
		using wt: Widget_Test,
		settings: [3]dvui.Expander_Init,
		expanded: [3]bool,
	}
	et: Expander_Test
	widget_test_begin(&et, t)
	frame :: proc(wt: ^Widget_Test) {
		et := container_of(wt, Expander_Test, "wt")
		for &expanded, i in et.expanded {
			expanded = dvui.expander("Text", et.settings[i], {id_extra = i, data_out = &et.wds[i]})
			if expanded do dvui.spacer({id_extra = i, min_size_content = dvui.Size{1, 1}, data_out = &et.wds[i + 3]})
		}
	}
	own := true
	et.settings = {{}, {default_expanded = true}, {expanded = &own}}
	settle(&et, frame)
	testing.expect_value(t, et.expanded, [3]bool{false, true, true})
	// The content is directly below the expander in the same parent.
	testing.expect_value(t, et.wds[4].parent, et.wds[1].parent)
	testing.expect_value(t, et.wds[4].rect.y, et.wds[1].rect.y + et.wds[1].rect.h)

	// The result changes already in the frame with the click.
	for i in 0 ..< 3 {
		mouse_click(&et, et.wds[i])
		_ = run_frame(&et, frame)
		settle(&et, frame)
	}
	testing.expect_value(t, et.expanded, [3]bool{true, false, false})
	testing.expect_value(t, own, false)
	testing.expect_value(t, et.window.focused, et.wds[2].id)
	press_key(&et, .Space)
	settle(&et, frame)
	testing.expect_value(t, own, true)
	// After the last widget nothing has focus.
	for _ in 0 ..< 2 {
		press_key(&et, .Tab)
		settle(&et, frame)
	}
	press_key(&et, .Enter)
	settle(&et, frame)
	testing.expect_value(t, et.expanded, [3]bool{false, false, true})

	// The application can change it too.
	own = false
	settle(&et, frame)
	testing.expect_value(t, et.expanded[2], false)
	et.settings[2].disabled = true
	mouse_click(&et, et.wds[2])
	settle(&et, frame)
	testing.expect_value(t, own, false)
}

@(test)
test_virtual_parent :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		item :: proc(wd: ^dvui.Widget_Data) {
			dvui.spacer({min_size_content = dvui.Size{20, 10}, expand = .Horizontal, data_out = wd})
		}
		if dvui.box({dir = .Horizontal}, {expand = .Horizontal, padding = dvui.rect_all(5), data_out = &wt.wds[4]}) {
			for i in 0 ..< 3 {
				if dvui.virtual_parent({id_extra = i, tag = "last" if i == 2 else ""}) do item(&wt.wds[i])
			}
			// It counts as a previous widget for tooltips.
			child := dvui.parent_get().last_child.? or_else {}
			testing.expect_value(wt.t, child.id, wt.wds[2].id)
			testing.expect_value(wt.t, child.rect, wt.wds[2].rect_scale.r)
			// Expanding uses the parent of the virtual parent.
			if dvui.virtual_parent() do dvui.spacer({rect = dvui.Rect{1, 2, 0, 0}, expand = .Both, data_out = &wt.wds[3]})
		}
		testing.expect_value(wt.t, dvui.tag_get("last").id, wt.wds[2].parent.id)
	}
	settle(&wt, frame)
	for wd, i in wt.wds[:3] {
		testing.expect(t, abs(wd.rect.x - 190.0 / 3 * f32(i)) < 0.01)
		testing.expect(t, abs(wd.rect.w - 190.0 / 3) < 0.01)
	}
	testing.expect(t, wt.wds[0].id != wt.wds[1].id && wt.wds[1].id != wt.wds[2].id)
	testing.expect_value(t, wt.wds[3].rect, dvui.Rect{1, 2, 190, 10})
	testing.expect_value(t, min_size_after_frame(&wt, wt.wds[4].id), dvui.Size{70, 20})
}
