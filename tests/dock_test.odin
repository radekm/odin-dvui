package tests

import "../dvui"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:slice"
import "core:strings"
import "core:testing"

// Splits are written as (first|second), or (first/second) when they are vertical. The active panel has a star. Floating
// groups are after others in brackets.
@(private = "file")
layout_text :: proc(layout: ^dvui.Dock_Layout, with_ratio := false) -> string {
	write_panels :: proc(b: ^strings.Builder, panels: []string, active: int) {
		for name, i in panels {
			if i > 0 do strings.write_byte(b, ',')
			strings.write_string(b, name)
			if i == active do strings.write_byte(b, '*')
		}
	}
	write :: proc(b: ^strings.Builder, nodes: []dvui.Dock_Node, i: int, with_ratio: bool) -> (end: int) {
		node := nodes[i]
		write_panels(b, node.panels[:], node.active)
		if len(node.panels) > 0 do return i + 1
		if with_ratio do fmt.sbprintf(b, "%.2f", node.ratio)
		strings.write_byte(b, '(')
		second := write(b, nodes, i + 1, with_ratio)
		strings.write_byte(b, '/' if node.vertical else '|')
		end = write(b, nodes, second, with_ratio)
		strings.write_byte(b, ')')
		return
	}
	b := strings.builder_make(context.temp_allocator)
	if len(layout.nodes) > 0 {
		end := write(&b, layout.nodes[:], 0, with_ratio)
		if end != len(layout.nodes) do strings.write_string(&b, " and nodes after the end")
	}
	for group in layout.floating {
		strings.write_byte(&b, '[')
		write_panels(&b, group.panels[:], group.active)
		strings.write_byte(&b, ']')
	}
	return strings.to_string(b)
}

@(test)
test_dock_layout_changes :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	layout: dvui.Dock_Layout
	defer dvui.dock_destroy(&layout)
	expect :: proc(t: ^testing.T, layout: ^dvui.Dock_Layout, expected: string, loc := #caller_location) {
		testing.expect_value(t, layout_text(layout, true), expected, loc)
	}
	dvui.dock_add(&layout, "a", .Left, "missing")
	expect(t, &layout, "a*")
	dvui.dock_add(&layout, "b", .Left, size = 0.2)
	expect(t, &layout, "0.20(b*|a*)")
	dvui.dock_add(&layout, "c", .Bottom, "a", 0.3)
	expect(t, &layout, "0.20(b*|0.70(a*/c*))")
	dvui.dock_add(&layout, "d", .Top, size = 0.1)
	expect(t, &layout, "0.10(d*/0.20(b*|0.70(a*/c*)))")
	dvui.dock_add(&layout, "e", next_to = "a")
	dvui.dock_add(&layout, "f")
	expect(t, &layout, "0.10(d,f*/0.20(b*|0.70(a,e*/c*)))")
	dvui.dock_add(&layout, "g", .Right, "b", math.nan_f32())
	expect(t, &layout, "0.10(d,f*/0.20(0.50(b*|g*)|0.70(a,e*/c*)))")

	testing.expect(t, dvui.dock_show(&layout, "a"))
	testing.expect(t, !dvui.dock_show(&layout, "missing"))
	testing.expect(t, dvui.dock_contains(&layout, "g"))
	testing.expect(t, !dvui.dock_contains(&layout, ""))
	dvui.dock_remove(&layout, "missing")
	// The second part of a split whose first part is a split too.
	dvui.dock_remove(&layout, "g")
	dvui.dock_remove(&layout, "b")
	expect(t, &layout, "0.10(d,f*/0.70(a*,e/c*))")

	// Moving, also with the name which belongs to the layout.
	dvui.dock_add(&layout, layout.nodes[1].panels[0], .Left, "c")
	expect(t, &layout, "0.10(f*/0.70(a*,e/0.50(d*|c*)))")
	dvui.dock_add(&layout, "a", .Right, "a", 0.25)
	expect(t, &layout, "0.10(f*/0.70(0.75(e*|a*)/0.50(d*|c*)))")
	dvui.dock_add(&layout, "a", .Left, "a")
	dvui.dock_add(&layout, "a", next_to = "a")
	expect(t, &layout, "0.10(f*/0.70(0.75(e*|a*)/0.50(d*|c*)))")
	for name in ([?]string{"e", "c", "f"}) do dvui.dock_remove(&layout, name)
	expect(t, &layout, "0.70(a*/d*)")
	dvui.dock_remove(&layout, "a")
	dvui.dock_add(&layout, "d", .Left)
	expect(t, &layout, "d*")
	dvui.dock_remove(&layout, "d")
	expect(t, &layout, "")

	for name in ([?]string{"a", "b", "c"}) do dvui.dock_add(&layout, name)
	dvui.dock_add(&layout, "c", .Tab_Before, "a")
	expect(t, &layout, "c*,a,b")
	dvui.dock_add(&layout, "c", .Tab_Before, "b")
	expect(t, &layout, "a,c*,b")
	dvui.dock_add(&layout, "a", .Tab_Before, "a")
	expect(t, &layout, "a*,c,b")
	dvui.dock_add(&layout, "a", .Tab_Before, "missing")
	expect(t, &layout, "c,b,a*")
}

@(test)
test_dock_layout_floating :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	layout: dvui.Dock_Layout
	defer dvui.dock_destroy(&layout)
	expect :: proc(t: ^testing.T, layout: ^dvui.Dock_Layout, expected: string, loc := #caller_location) {
		testing.expect_value(t, layout_text(layout), expected, loc)
	}
	dvui.dock_float(&layout, "a", {10, 20, 100, 50})
	expect(t, &layout, "[a*]")
	testing.expect_value(t, layout.floating[0].rect, dvui.Rect{10, 20, 100, 50})
	// It is not next to a floating group without the name.
	for name in ([?]string{"b", "c"}) do dvui.dock_add(&layout, name)
	expect(t, &layout, "b,c*[a*]")
	dvui.dock_add(&layout, "d", .Tab_Before, "a")
	dvui.dock_float(&layout, "b")
	expect(t, &layout, "c*[d*,a][b*]")
	testing.expect(t, dvui.dock_contains(&layout, "a"))
	// Showing also moves the group over others.
	testing.expect(t, dvui.dock_show(&layout, "a"))
	expect(t, &layout, "c*[b*][d,a*]")
	// Floating groups are not divided.
	dvui.dock_add(&layout, "b", .Left, "a")
	expect(t, &layout, "(b*|c*)[d,a*]")
	dvui.dock_add(&layout, "a", .Bottom, "a")
	expect(t, &layout, "((b*|c*)/a*)[d*]")
	dvui.dock_add(&layout, "d", .Top, "d")
	expect(t, &layout, "(d*/((b*|c*)/a*))")
	// The name belongs to the layout.
	dvui.dock_float(&layout, layout.nodes[1].panels[0])
	dvui.dock_float(&layout, layout.floating[0].panels[0])
	expect(t, &layout, "((b*|c*)/a*)[d*]")
	dvui.dock_remove(&layout, "d")
	expect(t, &layout, "((b*|c*)/a*)")
}

// The active panel after another one is removed.
@(test)
test_dock_active_after_removal :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	for c in ([?][3]string{{"b", "a", "b*,c"}, {"b", "b", "a*,c"}, {"b", "c", "a,b*"}, {"a", "a", "b*,c"}}) {
		layout: dvui.Dock_Layout
		defer dvui.dock_destroy(&layout)
		for name in ([?]string{"a", "b", "c"}) do dvui.dock_add(&layout, name)
		dvui.dock_show(&layout, c[0])
		dvui.dock_remove(&layout, c[1])
		testing.expect_value(t, layout_text(&layout), c[2])
	}
}

@(private = "file")
DOCK_NAMES := [?]string{"a", "b", "c", "d", "e", "f", "g", "h"}

@(private = "file")
random_change :: proc(layout: ^dvui.Dock_Layout, expected: ^map[string]bool) {
	name := rand.choice(DOCK_NAMES[:])
	switch rand.int_max(5) {
	case 0:
		dvui.dock_remove(layout, name)
		delete_key(expected, name)
	case 1:
		shown := dvui.dock_show(layout, name)
		assert(shown == (name in expected))
	case 2:
		dvui.dock_float(layout, name, {rand.float32() * 400, rand.float32() * 300, rand.float32() * 400 + 40, 100})
		expected[name] = true
	case:
		next_to := rand.choice(DOCK_NAMES[:]) if rand.int_max(4) > 0 else ""
		dvui.dock_add(layout, name, rand.choice_enum(dvui.Dock_Place), next_to, rand.float32())
		expected[name] = true
	}
}

@(private = "file")
layout_names :: proc(layout: ^dvui.Dock_Layout) -> []string {
	names := make([dynamic]string, context.temp_allocator)
	for node in layout.nodes do append(&names, ..node.panels[:])
	for group in layout.floating do append(&names, ..group.panels[:])
	slice.sort(names[:])
	return names[:]
}

@(test)
test_dock_layout_random :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	for _ in 0 ..< 100 {
		layout: dvui.Dock_Layout
		defer dvui.dock_destroy(&layout)
		expected := make(map[string]bool, context.temp_allocator)
		for _ in 0 ..< 50 {
			random_change(&layout, &expected)
			names, _ := slice.map_keys(expected, context.temp_allocator)
			slice.sort(names)
			before := layout_text(&layout, true)
			testing.expectf(t, slice.equal(layout_names(&layout), names), "%v does not have %v", before, names)
			dvui.dock_repair(&layout)
			if !testing.expect_value(t, layout_text(&layout, true), before) do return
		}
	}
}

@(test)
test_dock_repair :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	PANELS := [?]dvui.Dock_Panel{{name = "a"}, {name = "b"}, {name = "c"}, {name = "d"}}
	cases := [?][2]string {
		{`{}`, ""},
		{`{"nodes": [{}]}`, ""},
		{`{"nodes": [{}, {}, {}]}`, ""},
		// Missing and unused nodes.
		{`{"nodes": [{"ratio": 0.5}, {"panels": ["a"]}]}`, "a*"},
		{`{"nodes": [{"panels": ["a"]}, {"panels": ["b"]}, {}]}`, "a*"},
		{`{"nodes": [{"ratio": 5}, {"panels": ["a"], "active": 9}, {"panels": ["b"], "active": -9}]}`, "1.00(a*|b*)"},
		// Unknown and repeated panels.
		{`{"nodes": [{"panels": ["x", "a", "y", "b", "a", ""], "active": 3}]}`, "a,b*"},
		{`{"nodes": [{"panels": ["x", "a", "b"], "active": 0}]}`, "a*,b"},
		{`{"nodes": [{"ratio": 0.5}, {"panels": ["x"]}, {"ratio": 0.25}, {"panels": ["a"]}, {"panels": ["b"]}]}`, "0.25(a*|b*)"},
		{`{"nodes": [{"ratio": 0.5}, {}, {"panels": ["a"]}, {"panels": ["x"]}, {"panels": ["b"]}]}`, "0.50(a*|b*)"},
		{`{"nodes": [{"ratio": 0.5}, {"panels": ["a", "b"]}, {"panels": ["b"]}]}`, "a*,b"},
		{`{"floating": [{"panels": ["a", "x", "b"], "active": 2}, {}, {"panels": ["c", "a"], "active": -7}]}`, "[a,b*][c*]"},
		{`{"nodes": [{"panels": ["a"]}], "floating": [{"panels": ["a", "a"]}, {"panels": ["b"]}]}`, "a*[b*]"},
	}
	for c in cases {
		layout: dvui.Dock_Layout
		defer dvui.dock_destroy(&layout)
		testing.expect_value(t, json.unmarshal_string(c[0], &layout), nil)
		dvui.dock_repair(&layout, PANELS[:])
		testing.expect_value(t, layout_text(&layout, true), c[1])
		// The layout can be used after it.
		dvui.dock_add(&layout, "c", .Right)
		dvui.dock_float(&layout, "b")
		dvui.dock_remove(&layout, "a")
	}
}

@(test)
test_dock_repair_rect :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	nan, inf := math.nan_f32(), math.inf_f32(1)
	cases := [?][2]dvui.Rect {
		{{10, 20, 100, 50}, {10, 20, 100, 50}},
		{{10, 20, 0, -5}, {10, 20, 300, 200}},
		{{10, 20, 0.001, 0.001}, {10, 20, 40, 10}},
		{{nan, 20, 100, 50}, {0, 0, 300, 200}},
		{{10, 20, 100, nan}, {0, 0, 300, 200}},
		{{10, -inf, 100, 50}, {0, 0, 300, 200}},
		{{1e30, 20, 100, 50}, {0, 0, 300, 200}},
	}
	for c in cases {
		layout: dvui.Dock_Layout
		defer dvui.dock_destroy(&layout)
		dvui.dock_float(&layout, "a", c[0])
		dvui.dock_repair(&layout)
		testing.expect_value(t, layout.floating[0].rect, c[1])
	}
}

// Files are cut, have wrong characters or their nodes are in a wrong order.
@(test)
test_dock_repair_random :: proc(t: ^testing.T) {
	context.allocator = guarded_allocator()
	for _ in 0 ..< 500 {
		layout: dvui.Dock_Layout
		defer dvui.dock_destroy(&layout)
		names := make(map[string]bool, context.temp_allocator)
		for _ in 0 ..< 20 do random_change(&layout, &names)
		if rand.int_max(2) == 0 && len(layout.nodes) > 0 {
			rand.shuffle(layout.nodes[:])
			for _ in 0 ..< rand.int_max(3) do if len(layout.nodes) > 1 {
				layout.nodes[0].active = rand.int_max(100) - 50
				node := pop(&layout.nodes)
				for name in node.panels do delete(name)
				delete(node.panels)
			}
		} else {
			text, err := json.marshal(layout, allocator = context.temp_allocator)
			testing.expect_value(t, err, nil)
			loaded: dvui.Dock_Layout
			testing.expect_value(t, json.unmarshal(text, &loaded), nil)
			testing.expect_value(t, layout_text(&loaded, true), layout_text(&layout, true))
			dvui.dock_destroy(&loaded)

			if rand.int_max(2) == 0 do text = text[:rand.int_max(len(text) + 1)]
			else do for _ in 0 ..< 3 do text[rand.int_max(len(text))] = rand.choice(transmute([]u8)string(`{}[],:"a0.-`))
			dvui.dock_destroy(&layout)
			_ = json.unmarshal(text, &layout)
		}
		dvui.dock_repair(&layout)
		repaired := layout_text(&layout, true)
		found := layout_names(&layout)
		for name, i in found do testing.expect(t, name != "" && (i == 0 || found[i - 1] != name))
		dvui.dock_repair(&layout)
		testing.expect_value(t, layout_text(&layout, true), repaired)
	}
}

@(private = "file")
Dock_Test :: struct {
	using wt:     Widget_Test,
	layout:       dvui.Dock_Layout,
	settings:     dvui.Dock_Init,
	size:         dvui.Size,
	changed:      bool,
	break_after:  int, // Zero means never.
	header:       string, // Panel which has a header.
	header_size:  dvui.Size,
	entries:      map[string]^strings.Builder,
	during:       proc(dt: ^Dock_Test, panel: string), // Called in each panel.
	// Output.
	shown:        [dynamic]string,
	panels:       map[string]dvui.Rect_Physical, // Contents.
	entry_ids:    map[string]dvui.Id,
	tabs:         map[string]dvui.Rect_Physical,
	focused_tab:  string, // Name of the panel.
	header_wd:    dvui.Widget_Data,
	dock:         dvui.Widget_Data,
}

@(private = "file", deferred_in = dock_test_end)
dock_test_begin :: proc(dt: ^Dock_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(dt, t, content_scale)
	dt.backend.pixel_size, dt.backend.window_size = {400, 300}, {400, 300}
	dt.size = {400, 300}
	dt.settings.changed = &dt.changed
	dt.layout.nodes.allocator = guarded_allocator()
	dt.layout.floating.allocator = guarded_allocator()
	dt.entries.allocator = context.temp_allocator
	dt.shown.allocator = context.temp_allocator
	dt.panels.allocator = context.temp_allocator
	dt.entry_ids.allocator = context.temp_allocator
	dt.tabs.allocator = context.temp_allocator
}

@(private = "file")
dock_test_end :: proc(dt: ^Dock_Test, t: ^testing.T, content_scale: f32) {
	dvui.dock_destroy(&dt.layout)
	for _, b in dt.entries do strings.builder_destroy(b)
	widget_test_end(dt, t, content_scale)
}

@(private = "file")
dock_frame :: proc(wt: ^Widget_Test) {
	dt := container_of(wt, Dock_Test, "wt")
	clear(&dt.shown)
	clear(&dt.panels)
	clear(&dt.entry_ids)
	clear(&dt.tabs)
	dt.focused_tab = ""
	dt.header_wd = {}
	opts := dvui.Options {
		rect     = dvui.Rect{0, 0, dt.size.w, dt.size.h},
		data_out = &dt.dock,
	}
	d := dvui.dock_begin(&dt.layout, dt.settings, opts)
	defer dvui.dock_end(d)
	for panel in dvui.dock_panels() {
		append(&dt.shown, strings.clone(panel, context.temp_allocator))
		name := dt.shown[len(dt.shown) - 1]
		dt.panels[name] = dvui.widget_rect_scale(dvui.parent_get(), .Border).r
		if panel == dt.header {
			if dvui.dock_header() do dvui.spacer({min_size_content = dt.header_size, data_out = &dt.header_wd})
		}
		if name not_in dt.entries do dt.entries[name] = new(strings.Builder, context.temp_allocator)
		wd: dvui.Widget_Data
		dvui.text_entry(dt.entries[name], opts = {data_out = &wd})
		dt.entry_ids[name] = wd.id
		if dt.during != nil do dt.during(dt, panel)
		if len(dt.shown) == dt.break_after do break
	}
	focused := dt.window.ids.states[dt.window.focused].key
	for g in d.groups do for p in g.panels {
		name := strings.clone(p.name, context.temp_allocator)
		dt.tabs[name] = p.tab
		in_dock := focused.parent != 0 && strings.has_suffix(focused.file, "dock.odin")
		if in_dock && focused.id_extra == p.state.number do dt.focused_tab = name
	}
}

@(private = "file")
dock_mouse :: proc(dt: ^Dock_Test, action: dvui.Mouse_Action, pos: dvui.Point_Physical) {
	dvui.window_add_mouse_motion(&dt.window, pos)
	if action != .Motion do dvui.window_add_mouse_button(&dt.window, .Left, action, pos)
	settle(dt, dock_frame)
}

@(private = "file")
expect_shown :: proc(dt: ^Dock_Test, layout: string, shown: ..string, loc := #caller_location) {
	testing.expect_value(dt.t, layout_text(&dt.layout), layout, loc)
	testing.expectf(dt.t, slice.equal(dt.shown[:], shown), "%v instead of %v", dt.shown, shown, loc = loc)
}

@(private = "file")
expect_rect :: proc(t: ^testing.T, r, expected: dvui.Rect_Physical, loc := #caller_location) {
	same := true
	for v in ([4]f32{r.x - expected.x, r.y - expected.y, r.w - expected.w, r.h - expected.h}) do same &&= abs(v) < 0.01
	testing.expectf(t, same, "%v instead of %v", r, expected, loc = loc)
}

@(test)
test_dock_widget_layout :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t, 0.5)
	// It is at one half of the size.
	dt.size = {212, 112}
	dvui.dock_add(&dt.layout, "a")
	dvui.dock_add(&dt.layout, "b", .Right, size = 0.25)
	dvui.dock_add(&dt.layout, "c", .Top, "b")
	settle(&dt, dock_frame)
	expect_shown(&dt, "(a*|(c*/b*))", "a", "c", "b")
	tabs := dt.panels["a"].y
	testing.expect(t, tabs > 5)
	expect_rect(t, dt.panels["a"], {0, tabs, 75, 56 - tabs})
	expect_rect(t, dt.panels["c"], {81, tabs, 25, 25 - tabs})
	expect_rect(t, dt.panels["b"], {81, 31 + tabs, 25, 25 - tabs})
	testing.expect(t, !dt.changed)

	dt.settings.handle_size, dt.settings.handle_margin = 2, 0
	dt.settings.group = {
		border  = dvui.rect_all(2),
		padding = dvui.Rect{4, 0, 0, 0},
	}
	settle(&dt, dock_frame)
	expect_rect(t, dt.panels["a"], {3, 1 + tabs, 210 * 0.75 / 2 - 4, 56 - tabs - 2})

	// There is less space than the handle and the tabs need.
	for size in ([?]dvui.Size{{4, 4}, {1, 1}, {0.001, 0.001}}) {
		dt.size = size
		dt.settings.handle_margin = 4
		settle(&dt, dock_frame)
		testing.expect_value(t, len(dt.shown), 3)
		for _, r in dt.panels do testing.expect(t, r.w >= 0 && r.h >= 0 && r.w <= size.w && r.h <= size.h)
	}
}

@(test)
test_dock_handle :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dt.size = {212, 212}
	dvui.dock_add(&dt.layout, "a")
	dvui.dock_add(&dt.layout, "b", .Bottom)
	dvui.dock_add(&dt.layout, "c", .Right)
	settle(&dt, dock_frame)
	// Layout is ((a/b)|c). The handle keeps its distance from the mouse.
	dock_mouse(&dt, .Motion, {102, 50})
	testing.expect_value(t, dt.backend.cursor, dvui.Cursor.Resize_W_E)
	dock_mouse(&dt, .Press, {102, 50})
	testing.expect(t, !dt.changed)
	dock_mouse(&dt, .Motion, {152, 50})
	testing.expect_value(t, dt.layout.nodes[0].ratio, 0.75)
	testing.expect_value(t, dt.panels["a"].w, 150)
	testing.expect_value(t, dt.panels["c"].x, 162)
	testing.expect(t, dt.changed)
	dock_mouse(&dt, .Motion, {500, 50})
	testing.expect_value(t, dt.layout.nodes[0].ratio, 1)
	// Hidden panels are still made, so they do not forget their state.
	expect_shown(&dt, "((a*/b*)|c*)", "a", "b", "c")
	dock_mouse(&dt, .Release, {102, 50})
	testing.expect_value(t, dt.layout.nodes[0].ratio, 0.5)
	dock_mouse(&dt, .Motion, {30, 106})
	testing.expect_value(t, dt.backend.cursor, dvui.Cursor.Resize_N_S)
	dock_mouse(&dt, .Press, {30, 106})
	dock_mouse(&dt, .Release, {30, 56})
	testing.expect_value(t, dt.layout.nodes[1].ratio, 0.25)
	testing.expect_value(t, dt.layout.nodes[0].ratio, 0.5)
	testing.expect_value(t, dt.window.focused, dvui.Id(0))
}

// Position of the tab from the left in the group which contains the panel.
@(private = "file")
tab_pos :: proc(dt: ^Dock_Test, panel: string, x: f32) -> dvui.Point_Physical {
	r := dt.panels[panel]
	return {r.x + x, r.y - 10}
}

@(private = "file")
dock_click :: proc(dt: ^Dock_Test, pos: dvui.Point_Physical) {
	dvui.window_add_mouse_motion(&dt.window, pos)
	dvui.window_add_mouse_button(&dt.window, .Left, .Press, pos)
	dvui.window_add_mouse_button(&dt.window, .Left, .Release, pos)
	settle(dt, dock_frame)
}

@(test)
test_dock_tabs :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	open := true
	infos := [?]dvui.Dock_Panel {
		{name = "a", title = "A", no_close = true},
		{name = "b", title = "B"},
		{name = "c", title = "C", open = &open},
	}
	dt.settings.panels = infos[:]
	// All tabs have the same width.
	dt.settings.tab = {
		min_size_content = dvui.Size{40, 10},
		max_size_content = dvui.Size{40, 100},
	}
	for name in ([?]string{"a", "b", "c", "unknown"}) do dvui.dock_add(&dt.layout, name)
	settle(&dt, dock_frame)
	expect_shown(&dt, "a,b,c*", "c")
	WIDTH :: 40 + 12 + 4
	cross :: proc(i: f32) -> f32 {return i * WIDTH + 2 + 6 + 40 - 5}

	dock_click(&dt, tab_pos(&dt, "c", 10))
	expect_shown(&dt, "a*,b,c", "a")
	testing.expect(t, dt.changed)
	// The first tab has no cross.
	dt.changed = false
	dock_click(&dt, tab_pos(&dt, "a", cross(0)))
	expect_shown(&dt, "a*,b,c", "a")
	testing.expect(t, !dt.changed)
	// The application decides about closing.
	dock_click(&dt, tab_pos(&dt, "a", cross(2) + 2))
	expect_shown(&dt, "a*,b,c", "a")
	testing.expect(t, !open && !dt.changed)
	dock_click(&dt, tab_pos(&dt, "a", cross(1)))
	expect_shown(&dt, "a*,c", "a")
	testing.expect(t, dt.changed)

	// Arrows choose tabs too.
	dock_click(&dt, tab_pos(&dt, "a", 10))
	press_key(&dt, .Tab)
	settle(&dt, dock_frame)
	infos[2].open = nil
	press_key(&dt, .Tab, {.Left_Shift})
	settle(&dt, dock_frame)
	press_key(&dt, .Right)
	settle(&dt, dock_frame)
	expect_shown(&dt, "a,c*", "c")
	press_key(&dt, .Delete)
	settle(&dt, dock_frame)
	expect_shown(&dt, "a*", "a")
	infos[0].no_close = false
	settle(&dt, dock_frame)
	press_key(&dt, .Delete)
	settle(&dt, dock_frame)
	expect_shown(&dt, "")
}

@(test)
test_dock_keeps_state_of_moved_panel :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	for name in ([?]string{"a", "b", "c", "d"}) do dvui.dock_add(&dt.layout, name, .Right)
	settle(&dt, dock_frame)
	id := dt.entry_ids["c"]
	ids := make(map[dvui.Id]bool, context.temp_allocator)
	for _, other in dt.entry_ids do ids[other] = true
	testing.expect_value(t, len(ids), 4)
	dock_click(&dt, {dt.panels["c"].x + 20, dt.panels["c"].y + 15})
	testing.expect(t, dt.window.focused != 0)
	focused := dt.window.focused

	// Every kind of a move, also when the application replaces the whole layout.
	expected := make(map[string]bool, context.temp_allocator)
	for name in dt.shown do expected[name] = true
	for i in 0 ..< 60 {
		if i % 10 == 9 {
			dvui.dock_destroy(&dt.layout)
			for name in ([?]string{"c", "b", "d", "a"}) do dvui.dock_add(&dt.layout, name, .Bottom)
		} else {
			name := rand.choice(DOCK_NAMES[:4])
			if rand.int_max(3) == 0 do dvui.dock_float(&dt.layout, name)
			else do dvui.dock_add(&dt.layout, name, rand.choice_enum(dvui.Dock_Place), rand.choice(DOCK_NAMES[:4]))
		}
		// Panels with a hidden tab forget their state.
		dvui.dock_show(&dt.layout, "c")
		settle(&dt, dock_frame)
		testing.expect_value(t, dt.entry_ids["c"], id)
		if !testing.expect_value(t, dt.window.focused, focused) do return
	}
	dvui.window_add_text(&dt.window, "x")
	settle(&dt, dock_frame)
	testing.expect_value(t, strings.to_string(dt.entries["c"]^), "x")
}

// Tabs keep their size from the previous frame, so nothing jumps when another group disappears.
@(test)
test_dock_groups_do_not_jump :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	for name in ([?]string{"a", "b", "c"}) do dvui.dock_add(&dt.layout, name, .Right)
	settle(&dt, dock_frame)
	y := dt.panels["c"].y
	dvui.dock_remove(&dt.layout, "a")
	run_frame(&dt, dock_frame)
	testing.expect_value(t, dt.panels["c"].y, y)
	dvui.dock_add(&dt.layout, "b", next_to = "c")
	run_frame(&dt, dock_frame)
	testing.expect_value(t, dt.panels["b"].y, y)
}

@(test)
test_dock_changes_during_frame :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	for name in ([?]string{"a", "b", "c"}) do dvui.dock_add(&dt.layout, name, .Right)
	dt.during = proc(dt: ^Dock_Test, panel: string) {
		if panel == "a" do dvui.dock_destroy(&dt.layout)
		if panel == "b" do dvui.dock_add(&dt.layout, "d")
	}
	run_frame(&dt, dock_frame)
	testing.expect(t, slice.equal(dt.shown[:], []string{"a", "b", "c"}))
	settle(&dt, dock_frame)
	expect_shown(&dt, "d*", "d")
}

@(test)
test_dock_break :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	for name in ([?]string{"a", "b", "c"}) do dvui.dock_add(&dt.layout, name, .Right)
	dt.break_after = 1
	settle(&dt, dock_frame)
	expect_shown(&dt, "((a*|b*)|c*)", "a")
	count := 0
	for _, state in dt.window.ids.states do if state.key.parent == dt.dock.id && state.min_size != nil do count += 1
	// Handles, groups and panels are made also for the rest.
	testing.expect_value(t, count, 2 + 3 + 3)
}

@(test)
test_dock_header :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_add(&dt.layout, "a")
	settle(&dt, dock_frame)
	y := dt.panels["a"].y
	dt.header, dt.header_size = "a", {30, 10}
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.header_wd.rect_scale.r.x, 370)
	testing.expect_value(t, dt.panels["a"].y, y)
	dt.header_size = {50, 60}
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.header_wd.rect_scale.r, dvui.Rect_Physical{350, 0, 50, 60})
	testing.expect(t, dt.panels["a"].y >= 60)
	// Its space disappears with it.
	dt.header = ""
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.panels["a"].y, y)

	// Widgets after it belong to the panel again.
	id := dt.entry_ids["a"]
	dt.header = "a"
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.entry_ids["a"], id)
}

// Drags the tab of the panel and leaves it at the position.
@(private = "file")
dock_drag :: proc(dt: ^Dock_Test, panel: string, to: dvui.Point_Physical) {
	r := dt.tabs[panel]
	dock_mouse(dt, .Press, {r.x + 5, r.y + r.h / 2})
	dock_mouse(dt, .Motion, {r.x + 15, r.y + r.h / 2})
	dock_mouse(dt, .Motion, to)
}

@(private = "file")
dock_drop :: proc(dt: ^Dock_Test, panel: string, to: dvui.Point_Physical) {
	dock_drag(dt, panel, to)
	dock_mouse(dt, .Release, to)
}

@(test)
test_dock_drop_places :: proc(t: ^testing.T) {
	// Panel "a" starts alone on the left, "b" and "c" are on the right.
	for c in ([?]struct {
			panel:    string,
			to:       dvui.Point_Physical,
			expected: string,
		} {
			// In the middle of another group and at its edges.
			{"a", {300, 150}, "b,c,a*"},
			{"a", {120, 150}, "0.25(a*|b,c*)"},
			{"a", {370, 150}, "(b,c*|a*)"},
			{"a", {300, 50}, "(a*/b,c*)"},
			{"a", {300, 270}, "(b,c*/a*)"},
			{"b", {300, 270}, "(a*|(c*/b*))"},
			{"b", {60, 150}, "(a,b*|c*)"},
			{"b", {25, 150}, "((b*|a*)|c*)"},
			// Edges of everything.
			{"b", {3, 150}, "(b*|(a*|c*))"},
			{"b", {397, 150}, "((a*|c*)|b*)"},
			{"b", {300, 2}, "(b*/(a*|c*))"},
			{"b", {100, 297}, "((a*|c*)/b*)"},
			// Rows with tabs.
			{"a", {380, 15}, "b,c,a*"},
			{"a", {215, 15}, "a*,b,c"},
			{"b", {380, 15}, "(a*|c,b*)"},
			{"c", {215, 15}, "(a*|c*,b)"},
			{"b", {180, 15}, "(a,b*|c*)"},
			// Its own group.
			{"b", {300, 150}, "(a*|c*)[b*]"},
			{"a", {100, 150}, "b,c*[a*]"},
			// It would stay at the same place.
			{"a", {3, 150}, "0.25(a*|b,c*)"},
			// Outside of the dock.
			{"b", {300, 340}, "(a*|c*)[b*]"},
		}) {
		dt: Dock_Test
		dock_test_begin(&dt, t)
		dt.backend.pixel_size, dt.backend.window_size = {400, 400}, {400, 400}
		dvui.dock_add(&dt.layout, "a")
		dvui.dock_add(&dt.layout, "b", .Right)
		dvui.dock_add(&dt.layout, "c", .Tab, "b")
		with_ratio := strings.has_prefix(c.expected, "0")
		if with_ratio do dt.layout.nodes[0].ratio = 0.25
		settle(&dt, dock_frame)
		dock_drag(&dt, c.panel, c.to)
		testing.expect(t, !dt.changed)
		dock_mouse(&dt, .Release, c.to)
		testing.expectf(t, layout_text(&dt.layout, with_ratio) == c.expected, "%v", c)
		testing.expect_value(t, layout_text(&dt.layout, with_ratio), c.expected)
		testing.expect_value(t, dt.changed, !with_ratio)
		if !with_ratio do testing.expect_value(t, dt.focused_tab, c.panel)
	}
}

@(test)
test_dock_drop_into_empty :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_float(&dt.layout, "a", {50, 50, 200, 100})
	settle(&dt, dock_frame)
	dock_drop(&dt, "a", {300, 200})
	expect_shown(&dt, "a*", "a")
}

@(test)
test_dock_floating_window :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_add(&dt.layout, "a")
	dvui.dock_float(&dt.layout, "b", {100, 50, 150, 100})
	dvui.dock_add(&dt.layout, "c", next_to = "b")
	settle(&dt, dock_frame)
	expect_shown(&dt, "a*[b,c*]", "a", "c")
	testing.expect(t, !dt.changed)
	rect :: proc(dt: ^Dock_Test) -> dvui.Rect {return dt.layout.floating[0].rect}

	// By the space after tabs.
	y := dt.tabs["b"].y + 10
	dock_mouse(&dt, .Press, {235, y})
	dock_mouse(&dt, .Motion, {245, y + 20})
	dock_mouse(&dt, .Release, {245, y + 20})
	testing.expect_value(t, rect(&dt), dvui.Rect{110, 70, 150, 100})
	testing.expect(t, dt.changed)
	dock_mouse(&dt, .Press, {256, 166})
	dock_mouse(&dt, .Release, {286, 186})
	testing.expect_value(t, rect(&dt), dvui.Rect{110, 70, 180, 120})

	// Content of the panel does not move it.
	dock_mouse(&dt, .Press, {200, 170})
	dock_mouse(&dt, .Release, {250, 200})
	testing.expect_value(t, rect(&dt), dvui.Rect{110, 70, 180, 120})

	// It becomes a new window of the same size, which then moves with the tab.
	dock_drop(&dt, "b", {200, 150})
	expect_shown(&dt, "a*[c*][b*]", "a", "c", "b")
	b := dt.layout.floating[1].rect
	testing.expect_value(t, dvui.rect_size(b), dvui.Size{180, 120})
	testing.expect_value(t, dvui.rect_top_left(b), dvui.Point{176, 138})
	tab := dt.tabs["b"]
	dock_drag(&dt, "b", {tab.x + 5 - 100, tab.y + tab.h / 2 - 90})
	testing.expect_value(t, dvui.rect_top_left(dt.layout.floating[1].rect), dvui.Point{76, 48})
	// It would be in the group with "c" under it.
	dock_mouse(&dt, .Motion, {200, 150})
	dock_mouse(&dt, .Release, {200, 150})
	expect_shown(&dt, "a*[c,b*]", "a", "b")
	dock_drop(&dt, "b", {20, 150})
	expect_shown(&dt, "(b*|a*)[c*]", "b", "a", "c")
}

@(test)
test_dock_floating_rect_limits :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_add(&dt.layout, "a")
	dvui.dock_float(&dt.layout, "b")
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.layout.floating[0].rect, dvui.Rect{50, 50, 300, 200})
	testing.expect(t, !dt.changed)

	for r in ([?]dvui.Rect{{-9e5, -9e5, 9e5, 9e5}, {9e5, 9e5, 9e5, 9e5}, {5, 5, 9e5, 9e5}, {390, 290, 1, 1}}) {
		dvui.dock_float(&dt.layout, "b", r)
		settle(&dt, dock_frame)
		// A window which is smaller for a while does not change the layout.
		testing.expect_value(t, dt.layout.floating[0].rect.x, r.x)
		testing.expect(t, !dt.changed)
		visible := dvui.rect_intersect(dt.tabs["b"], dvui.Rect_Physical{0, 0, 400, 300})
		if r.x > 0 do testing.expect(t, visible.w > 0 && visible.h > 0)
		else do testing.expect(t, dt.panels["b"].x + dt.panels["b"].w > 40)
	}
}

// The order in the layout is the same as the order of windows.
@(test)
test_dock_floating_order :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_float(&dt.layout, "a", {20, 20, 200, 100})
	dvui.dock_float(&dt.layout, "b", {60, 60, 200, 100})
	settle(&dt, dock_frame)
	dock_mouse(&dt, .Press, {30, 100})
	dock_mouse(&dt, .Release, {30, 100})
	expect_shown(&dt, "[b*][a*]", "b", "a")
	testing.expect(t, dt.changed)
	higher :: proc(dt: ^Dock_Test, panel: string) -> bool {
		s := dt.window.subwindows[len(dt.window.subwindows) - 1]
		return s.rect.x == dt.panels[panel].x - 3
	}
	testing.expect(t, higher(&dt, "a"))
	dt.changed = false
	dvui.dock_show(&dt.layout, "b")
	settle(&dt, dock_frame)
	expect_shown(&dt, "[a*][b*]", "a", "b")
	testing.expect(t, higher(&dt, "b"))
	testing.expect(t, !dt.changed)
}

// Content of a floating panel is in its subwindow, although dock is its parent.
@(test)
test_dock_floating_keyboard :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_add(&dt.layout, "a")
	dvui.dock_float(&dt.layout, "b", {100, 100, 200, 100})
	settle(&dt, dock_frame)
	r := dt.panels["b"]
	dock_click(&dt, {r.x + 20, r.y + 15})
	dvui.window_add_text(&dt.window, "x")
	settle(&dt, dock_frame)
	testing.expect_value(t, strings.to_string(dt.entries["b"]^), "x")
	// Tab goes from the content to the tab and back.
	entry := dt.window.focused
	testing.expect(t, dt.window.focused_subwindow != dt.window.subwindows[0])
	press_key(&dt, .Tab, {.Left_Shift})
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.focused_tab, "b")
	press_key(&dt, .Tab)
	settle(&dt, dock_frame)
	testing.expect_value(t, dt.window.focused, entry)
	testing.expect_value(t, dt.focused_tab, "")
}

// A finger must be held first.
@(test)
test_dock_drag_by_finger :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	dvui.dock_add(&dt.layout, "a")
	dvui.dock_add(&dt.layout, "b", .Right)
	settle(&dt, dock_frame)
	pos := dvui.rect_top_left(dt.tabs["a"]) + {8, 15}
	dvui.window_add_mouse_button(&dt.window, .Touch_0, .Press, pos)
	run_frame(&dt, dock_frame)
	dt.backend.now += 2_000_000_000
	run_frame(&dt, dock_frame)
	dvui.window_add_mouse_motion(&dt.window, {300, 150}, .Touch_0)
	run_frame(&dt, dock_frame)
	dvui.window_add_mouse_button(&dt.window, .Touch_0, .Release, {300, 150})
	settle(&dt, dock_frame)
	expect_shown(&dt, "b,a*", "a")
}

// The application changes the layout during dragging.
@(test)
test_dock_dragged_panel_removed :: proc(t: ^testing.T) {
	dt: Dock_Test
	dock_test_begin(&dt, t)
	for name in ([?]string{"a", "b", "c"}) do dvui.dock_add(&dt.layout, name, .Right)
	settle(&dt, dock_frame)
	dock_drag(&dt, "a", {300, 150})
	dvui.dock_remove(&dt.layout, "a")
	settle(&dt, dock_frame)
	dock_mouse(&dt, .Release, {300, 150})
	expect_shown(&dt, "(b*|c*)", "b", "c")
	dock_drop(&dt, "b", {380, 150})
	expect_shown(&dt, "(c*|b*)", "c", "b")
}

@(test)
test_dock_drag_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(DOCK_SCENARIOS, 10)
	// Scrolling needs some time.
	settle_slowly :: proc(dt: ^Dock_Test) {
		for _ in 0 ..< 200 {
			dt.backend.now += 20_000_000
			if !run_frame(dt, dock_frame) do return
		}
		testing.expectf(dt.t, false, "Frames of %v do not settle", layout_text(&dt.layout, true))
	}
	for _ in 0 ..< SCENARIOS {
		dt: Dock_Test
		dock_test_begin(&dt, t)
		// Panels do not have crosses.
		infos: [len(DOCK_NAMES)]dvui.Dock_Panel
		for name, i in DOCK_NAMES do infos[i] = {
			name     = name,
			no_close = true,
		}
		dt.settings.panels = infos[:]
		expected := make(map[string]bool, context.temp_allocator)
		for _ in 0 ..< 10 do random_change(&dt.layout, &expected)
		settle_slowly(&dt)
		random_pos :: proc() -> dvui.Point_Physical {
			return {rand.float32() * 440 - 20, rand.float32() * 340 - 20}
		}
		for _ in 0 ..< 60 {
			if rand.int_max(8) == 0 do random_change(&dt.layout, &expected)
			names, _ := slice.map_keys(expected, context.temp_allocator)
			slice.sort(names)
			if len(names) > 0 && rand.int_max(2) == 0 {
				r := dt.tabs[rand.choice(names)]
				if rand.int_max(5) > 0 do dvui.window_add_mouse_motion(&dt.window, dvui.rect_center(r))
			} else {
				dvui.window_add_mouse_motion(&dt.window, random_pos())
			}
			pos := dt.window.pointers[0].pos
			switch rand.int_max(3) {
			case 0:
				dvui.window_add_mouse_button(&dt.window, .Left, .Press, pos)
			case 1:
				dvui.window_add_mouse_button(&dt.window, .Left, .Release, pos)
			}
			if rand.int_max(2) == 0 do settle_slowly(&dt)
			else do run_frame(&dt, dock_frame)
			dvui.dock_repair(&dt.layout)
			if !testing.expect(t, slice.equal(layout_names(&dt.layout), names), layout_text(&dt.layout)) do return
			for wd in dt.window.subwindows[1:] do testing.expect(t, !math.is_nan(wd.rect.x))
		}
		dvui.window_add_mouse_button(&dt.window, .Left, .Release, random_pos())
		settle_slowly(&dt)
		// Without dragging every panel is in the subwindow of its group.
		testing.expect_value(t, len(dt.window.subwindows), 1 + len(dt.layout.floating))
		groups := len(dt.layout.floating)
		for node in dt.layout.nodes do if len(node.panels) > 0 do groups += 1
		testing.expect_value(t, len(dt.shown), groups)
	}
}

@(test)
test_dock_errors :: proc(t: ^testing.T) {
	errors: int
	context.logger = count_errors(&errors)
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(_: ^Widget_Test) {
		for _ in dvui.dock_panels() {}
		if dvui.dock_header() do dvui.label("")
		@(static) layout: dvui.Dock_Layout
		dvui.dock_add(&layout, "a")
		dvui.dock_add(&layout, "")
		if dvui.dock(&layout, opts = {expand = .Both}) {
			dvui.label("Outside")
			for _ in dvui.dock_panels() {
				// It is not ended.
				_ = dvui.box_begin()
				if dvui.dock_header() do dvui.label("")
				break
			}
		}
		dvui.dock_destroy(&layout)
	}
	run_frame(&wt, frame)
	testing.expect(t, errors >= 6)
	testing.expect_value(t, wt.window.in_frame, false)
}
