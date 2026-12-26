package dvui

import "base:runtime"
import "core:slice"

Grid_Layout_Init :: struct {
	cols: int, // Less than one means one.
}

Grid_Layout_Widget :: struct {
	using wd:         Widget_Data,
	cols, rows:       []Grid_Layout_Track, // From the previous frame. Cols are empty when it does not exist.
	new_cols:         []Grid_Layout_Track, // Only size and expand are used until the end.
	new_rows:         [dynamic]Grid_Layout_Track,
	spans:            [dynamic]Grid_Layout_Span, // Children in more columns.
	col, row:         int, // Of the last child. Col is -1 before the first one.
	col_count:        int, // How many columns the last child takes.
	next_count:       Maybe(int), // The same for the next child. Zero means the rest of the row.
	laid_out:         bool, // Places of cols and rows are known.
	child_unfinished: bool,
}

// Column or row.
@(private)
Grid_Layout_Track :: struct {
	size:       f32, // Of the largest child which is only in it.
	extra:      f32, // What must be added for children in more columns.
	expand:     bool,
	pos, shown: f32, // The place which it really has.
}

@(private)
Grid_Layout_Span :: struct {
	col, count: int,
	width:      f32,
}

@(private)
grid_layout_procs := Widget_Procs {
	rect_for           = grid_layout_rect_for,
	min_size_for_child = grid_layout_min_size_for_child,
}

// Aligns children into columns and rows, for example in a form. Each child is one cell and the next row starts after
// the last column:
//
//     if dvui.grid_layout({cols = 2}, {expand = .Horizontal}) {
//         dvui.label("Name", opts = {gravity_y = 0.5})
//         dvui.text_entry(&name, opts = {expand = .Horizontal})
//         dvui.spacer() // Empty cell.
//         dvui.checkbox(&agree, "I agree")
//     }
//
// - Columns and rows are as large as their largest child. Expand and gravity place a smaller one in its cell.
// - Columns and rows with an expanded child share the remaining space in the ratio of their sizes.
// - When there is not enough space, expanded columns and rows get smaller first. Then all columns get narrower in the
//   same ratio and the last rows get lower.
// - See grid_layout_span for children in more columns.
@(require_results)
@(deferred_in = grid_layout_end_of_block)
grid_layout :: proc(init: Grid_Layout_Init, opts: Options = {}, loc := #caller_location) -> bool {
	_ = grid_layout_begin(init, opts, loc)
	return true
}

@(private)
grid_layout_end_of_block :: proc(_: Grid_Layout_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&grid_layout_procs, loc); wd != nil {
		grid_layout_end(container_of(wd, Grid_Layout_Widget, "wd"))
	}
}

// Like grid_layout, but it must be ended by grid_layout_end.
@(require_results)
grid_layout_begin :: proc(init: Grid_Layout_Init, opts: Options = {}, loc := #caller_location) -> ^Grid_Layout_Widget {
	g := new(Grid_Layout_Widget, frame_allocator())
	g.wd = widget_init(options_override({name = "Grid_Layout"}, opts), &grid_layout_procs, loc)
	g.new_cols = make([]Grid_Layout_Track, max(1, init.cols), frame_allocator())
	g.new_rows.allocator = frame_allocator()
	g.spans.allocator = frame_allocator()
	g.col = -1
	g.col_count = 1
	if cols := data_get_slice(g.id, "_cols", Grid_Layout_Track); len(cols) == len(g.new_cols) {
		g.cols, g.rows = cols, data_get_slice(g.id, "_rows", Grid_Layout_Track)
	}
	widget_register(g)
	widget_draw_background(g)
	parent_set(g)
	return g
}

grid_layout_end :: proc(g: ^Grid_Layout_Widget) {
	// Children in fewer columns go first, because their space can be enough for the others.
	slice.stable_sort_by(g.spans[:], proc(a, b: Grid_Layout_Span) -> bool {return a.count < b.count})
	for span in g.spans {
		missing := span.width
		widened := span.col + span.count - 1
		#reverse for col, i in g.new_cols[span.col:][:span.count] {
			missing -= col.size + col.extra
			if col.expand && !g.new_cols[widened].expand do widened = span.col + i
		}
		g.new_cols[widened].extra += max(0, missing)
	}

	changed := len(g.cols) != len(g.new_cols) || len(g.rows) != len(g.new_rows)
	size: Size
	for col, i in g.new_cols {
		size.w += col.size + col.extra
		if changed do continue
		old := g.cols[i]
		changed = col.size != old.size || col.extra != old.extra || col.expand != old.expand
	}
	for row, i in g.new_rows {
		size.h += row.size
		if !changed do changed = row.size != g.rows[i].size || row.expand != g.rows[i].expand
	}
	if changed do refresh()
	data_set_slice(g.id, "_cols", g.new_cols)
	data_set_slice(g.id, "_rows", g.new_rows[:])
	g.min_size = size_max(g.min_size, options_pad_size(g.options, size))
	widget_finish(g)
	parent_reset(g)
}

// Makes the next child of grid_layout take the given number of columns, or all to the end of the row:
//
//     dvui.grid_layout_span()
//     dvui.label("Address", opts = {font = theme.font_heading})
//
// It starts a new row when there are not enough columns in the current one. Expand of such a child does not expand its
// columns.
grid_layout_span :: proc(cols := 0) {
	wd := parent_get()
	// Widgets which do no layout, for example virtual_parent.
	for wd.procs.rect_for == pass_rect_for do wd = wd.parent
	if wd.procs != &grid_layout_procs {
		parents_error(parent_get(), "grid_layout_span is not directly inside of grid_layout. Parents:")
		return
	}
	container_of(wd, Grid_Layout_Widget, "wd").next_count = cols
}

@(private = "file")
grid_layout_rect_for :: proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	g := container_of(widget, Grid_Layout_Widget, "wd")
	if g.child_unfinished {
		parents_error(g, "The previous child did not call widget_finish. Parents:")
	}
	g.child_unfinished = true

	content := rect_size(widget_rect(g, .Content))
	// It is not in grid_layout_begin, so rect can be changed after it.
	if !g.laid_out {
		g.laid_out = true
		if len(g.cols) == 0 {
			g.cols = make([]Grid_Layout_Track, len(g.new_cols), frame_allocator())
			width := content.w / f32(len(g.cols))
			for &col, i in g.cols do col.pos, col.shown = f32(i) * width, width
		} else {
			grid_layout_place(g.cols, content.w, shrink_all = true)
		}
		grid_layout_place(g.rows, content.h, shrink_all = false)
	}

	cols := len(g.new_cols)
	g.col += g.col_count
	g.col_count = g.next_count.? or_else 1
	g.next_count = nil
	if g.col >= cols do g.col, g.row = 0, g.row + 1
	g.col_count = cols - g.col if g.col_count <= 0 else min(g.col_count, cols)
	if g.col + g.col_count > cols do g.col, g.row = 0, g.row + 1

	if g.row == len(g.new_rows) {
		append(&g.new_rows, Grid_Layout_Track{})
	}
	if g.col_count == 1 && (expand == .Horizontal || expand == .Both) do g.new_cols[g.col].expand = true
	if expand == .Vertical || expand == .Both do g.new_rows[g.row].expand = true

	first, last := g.cols[g.col], g.cols[g.col + g.col_count - 1]
	cell := Rect{first.pos, 0, last.pos + last.shown - first.pos, min_size.h}
	if g.row < len(g.rows) {
		cell.y, cell.h = g.rows[g.row].pos, g.rows[g.row].shown
	} else {
		// The size of a new row is not known, so it is placed after the previous ones.
		if len(g.rows) > 0 do cell.y = g.rows[len(g.rows) - 1].pos + g.rows[len(g.rows) - 1].shown
		for row in g.new_rows[len(g.rows):g.row] do cell.y += row.size
	}
	return place_in(cell, min_size, expand, gravity)
}

@(private = "file")
grid_layout_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	g := container_of(widget, Grid_Layout_Widget, "wd")
	g.child_unfinished = false
	row := &g.new_rows[g.row]
	row.size = max(row.size, size.h)
	if g.col_count == 1 {
		col := &g.new_cols[g.col]
		col.size = max(col.size, size.w)
	} else {
		append(&g.spans, Grid_Layout_Span{g.col, g.col_count, size.w})
	}
}

// Finds pos and shown.
@(private = "file")
grid_layout_place :: proc(tracks: []Grid_Layout_Track, available: f32, shrink_all: bool) {
	// Parts of all tracks in the order in which they get smaller. What was added for children in more columns goes before
	// the rest, so a long text there does not make other children narrower.
	Part :: enum {
		Expanded_Extra,
		Expanded,
		Extra,
		Others,
	}
	sizes, kept: [Part]f32
	expanded_count := 0
	for t in tracks {
		sizes[.Expanded_Extra if t.expand else .Extra] += t.extra
		sizes[.Expanded if t.expand else .Others] += t.size
		if t.expand do expanded_count += 1
	}
	missing := -available
	for size in sizes do missing += size
	added := max(0, -missing)
	// The tolerance is for rounding errors when there is exactly enough space.
	if missing < 0.01 do missing = 0
	for size, part in sizes {
		kept[part] = 1
		if size <= 0 || (part == .Others && !shrink_all) do continue
		kept[part] = max(0, 1 - missing / size)
		missing = max(0, missing - size)
	}
	pos: f32
	for &t in tracks {
		t.pos = pos
		t.shown = t.extra * kept[.Expanded_Extra if t.expand else .Extra]
		t.shown += t.size * kept[.Expanded if t.expand else .Others]
		if t.expand {
			expanded := sizes[.Expanded]
			t.shown += added * t.size / expanded if expanded > 0 else added / f32(expanded_count)
		}
		if !shrink_all do t.shown = clamp(available - pos, 0, t.shown)
		pos += t.shown
	}
}
