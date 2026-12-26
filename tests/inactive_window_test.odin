package tests

import "../dvui"
import "core:slice"
import "core:strings"
import "core:testing"

// Widgets in an inactive window look as if none of them had focus, but focus stays.
@(test)
test_inactive_window :: proc(t: ^testing.T) {
	Test :: struct {
		using wt:    Widget_Test,
		entry:       strings.Builder,
		select_rows: bool,
		cursor:      dvui.Grid_Pos,
		clicks:      int,
	}
	frame :: proc(wt: ^Widget_Test) {
		it := container_of(wt, Test, "wt")
		checked, fraction := true, f32(0.5)
		if dvui.button("Button", opts = {data_out = &it.wds[0]}) do it.clicks += 1
		dvui.checkbox(&checked, "Checkbox", opts = {data_out = &it.wds[1]})
		dvui.radio(true, "Radio", opts = {data_out = &it.wds[2]})
		dvui.slider(&fraction, opts = {data_out = &it.wds[3]})
		dvui.text_entry(&it.entry, opts = {data_out = &it.wds[4]})
		if dvui.tabs() do _ = dvui.tab(true, "Tab", opts = {data_out = &it.wds[5]})
		init := dvui.Grid_Init {
			cols        = 1,
			rows        = 2,
			select_rows = it.select_rows,
			cursor      = &it.cursor,
		}
		if dvui.grid(init, {tag = "grid", min_size_content = dvui.Size{100, 60}}) {
			for row in 0 ..< 2 {
				if dvui.grid_cell(0, row, {selected = it.select_rows && row == 1}) do dvui.label("Cell")
			}
		}
	}
	draw :: proc(it: ^Test) -> []dvui.Vertex {
		settle(it, frame)
		vertices := make([dynamic]dvui.Vertex, context.temp_allocator)
		for call in it.backend.draw_calls do append(&vertices, ..call.vertices)
		return vertices[:]
	}
	focus :: proc(it: ^Test, id: dvui.Id) {
		assert(dvui.window_begin(&it.window))
		frame(it)
		dvui.focus_set(id)
		_ = dvui.window_end(&it.window)
	}

	it: Test
	widget_test_begin(&it, t)
	it.backend.pixel_size, it.backend.window_size = {400, 400}, {400, 400}
	it.entry = strings.builder_make(context.temp_allocator)
	for select_rows in ([]bool{false, true}) {
		it.select_rows = select_rows
		focus(&it, 0)
		expected := draw(&it)
		assert(dvui.window_begin(&it.window))
		frame(&it)
		grid := dvui.tag_get("grid").id
		_ = dvui.window_end(&it.window)
		ids := [?]dvui.Id{it.wds[0].id, it.wds[1].id, it.wds[2].id, it.wds[3].id, it.wds[4].id, it.wds[5].id, grid}
		for id, i in ids {
			focus(&it, id)
			active := draw(&it)
			focused := it.window.focused
			testing.expectf(t, focused != 0, "Widget %v does not have focus", i)
			testing.expectf(t, !slice.equal(active, expected), "Widget %v does not show focus", i)
			it.backend.inactive = true
			testing.expectf(t, slice.equal(draw(&it), expected), "Widget %v shows focus", i)
			testing.expect_value(t, it.window.focused, focused)
			it.backend.inactive = false
			testing.expectf(t, slice.equal(draw(&it), active), "Widget %v does not show focus again", i)
		}
	}

	// The widget reacts to the keyboard immediately after the window becomes active.
	focus(&it, it.wds[0].id)
	it.backend.inactive = true
	settle(&it, frame)
	it.backend.inactive = false
	dvui.window_add_key(&it.window, .Enter, .Down)
	settle(&it, frame)
	testing.expect_value(t, it.clicks, 1)
}
