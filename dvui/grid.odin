package dvui

import "base:runtime"
import "core:math"
import "core:slice"

Grid_Init :: struct {
	// Nil means that they are counted from cells made in the previous frame, but grid_cols and grid_rows need them.
	cols, rows:     Maybe(int),
	info:           ^Scroll_Info, // Nil means that the widget remembers the position itself.
	vertical_bar:   Scroll_Bar_Mode,
	horizontal_bar: Scroll_Bar_Mode,
}

Grid_Widget :: struct {
	id:            Id,
	init:          Grid_Init,
	scroll:        ^Scroll_Area_Widget, // Contains cells. Its field outer is the whole widget.
	header:        ^Scroll_Area_Widget,
	body_started:  bool, // Headers can no longer be added.
	state:         ^Grid_State,
	columns:       [dynamic]Grid_Column,
	row_heights:   []Grid_Row_Height,
	offset:        [2]f64, // Which part of the content is at the top left corner in this frame.
	made_rows:     [dynamic]Grid_Made_Row, // Sorted by row.
	seen_cols:     int, // The last made column and row plus one.
	seen_rows:     int,
	header_needed: f32,
	row:           ^Widget_Data, // Parent of the last cell.
}

Grid_Cell_Init :: struct {
	// Identifies the row even when it moves, for example after sorting. Widgets in the row then keep their state.
	// It must be the same for all cells in the row and different in other rows. The default is the row number.
	key: Maybe(int),
}

Grid_Cell_Widget :: struct {
	using stack: Stack_Widget,
	grid:        ^Grid_Widget, // Nil when the cell is at a wrong place.
	col:         int,
	row:         int, // -1 in a header.
}

Grid_Auto_Size :: enum {
	Both,
	Cols,
	Rows,
}

@(private)
Grid_State :: struct {
	header:        Scroll_Info,
	header_height: f32,
	row_height:    f32, // Of rows which are not in row_heights.
	sizing_rows:   bool, // Heights are being found out.
	rows:          int, // From the previous frame.
	scale:         f32,
}

@(private)
Grid_Column :: struct {
	width:    f32,
	sizing:   bool, // The width is being found out.
	x:        f32,
	// The following ones are for the current frame.
	needed:   f32,
	has_cell: bool, // Except for the header.
}

@(private)
Grid_Row_Height :: struct {
	row:    int,
	height: f32,
	y:      f64, // With millions of rows f32 is not precise enough.
}

@(private)
Grid_Made_Row :: struct {
	row:    int,
	height: f32,
}

@(private = "file")
grid_row_procs := Widget_Procs {
	rect_for           = pass_rect_for,
	screen_rect_scale  = pass_screen_rect_scale,
	min_size_for_child = pass_min_size_for_child,
}

@(private = "file")
grid_cell_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

@(private = "file")
GRID_MIN_SIZE :: 6 // Of columns and rows.

// Table with columns and rows. Headers are optional and must be before cells. They stay at the top and scroll only
// horizontally:
//
//     if dvui.grid({cols = 2, rows = len(people)}, {expand = .Both}) {
//         if dvui.grid_header(0) do dvui.label("Name")
//         if dvui.grid_header(1) do dvui.label("City")
//         first, last := dvui.grid_rows()
//         for row in first ..< last {
//             if dvui.grid_cell(0, row) do dvui.label(people[row].name)
//             if dvui.grid_cell(1, row) do dvui.label(people[row].city)
//         }
//     }
//
// - Cells can be made in any order and some can be missing. It is enough to make visible ones, see grid_rows.
// - Each column is as wide as its widest cell when the column appears. Later it changes only after grid_auto_size.
// - Rows get larger when their cells need it, but they get smaller only after grid_auto_size.
// - The grid wants to be as large as its content in the same way as scroll_area.
@(require_results)
@(deferred_in = grid_end_of_block)
grid :: proc(init: Grid_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = grid_begin(init, opts, loc)
	return true
}

@(private)
grid_end_of_block :: proc(_: Grid_Init, _: Options, loc: runtime.Source_Code_Location) {
	// Both headers and cells are in a scroll area with this place.
	if wd := parent_find(&scroll_area_procs, loc); wd != nil {
		grid_end(container_of(wd, Scroll_Area_Widget, "wd").grid)
	}
}

// Like grid, but it must be ended by grid_end.
@(require_results)
grid_begin :: proc(init: Grid_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Grid_Widget {
	defaults := Options {
		name       = "Grid",
		background = true,
		border     = rect_all(1),
		corners    = Corner_Rect{CORNER_SQUARE, CORNER_SQUARE, CORNER_DEFAULT, CORNER_DEFAULT},
		style      = .Content,
	}
	options := options_override(defaults, opts)
	allocator := frame_allocator()
	g := new(Grid_Widget, allocator)
	g.init = init
	g.id = id_get(opts.id_extra, loc)
	g.made_rows.allocator = allocator
	g.columns = make([dynamic]Grid_Column, allocator)
	append(&g.columns, ..data_get_slice(g.id, "_grid_columns", Grid_Column))
	if cols, ok := init.cols.?; ok do grid_set_cols(g, cols)
	x: f32
	for &c in g.columns {
		c.x, c.needed, c.has_cell = x, 0, false
		x += c.width
	}

	g.row_heights = data_get_slice(g.id, "_grid_rows", Grid_Row_Height)
	first_state := Grid_State {
		// It is only an estimate for a label with the default padding.
		row_height  = max(GRID_MIN_SIZE, math.ceil(font_text_height(options_font(options)) + 12)),
		sizing_rows = true,
	}
	g.state = data_get_ptr_default(g.id, "_grid", first_state)

	info := init.info
	if info == nil do info = data_get_ptr_default(g.id, "_grid_scroll", Scroll_Info{})
	info.virtual_size = {f64(x), grid_row_y(g, max(0, init.rows.? or_else g.state.rows))}
	scroll_init := Scroll_Area_Init {
		info           = info,
		vertical       = .Given,
		horizontal     = .Given,
		vertical_bar   = init.vertical_bar,
		horizontal_bar = init.horizontal_bar,
	}
	g.scroll = scroll_area_frame_begin(scroll_init, options, g.state.header_height, loc)
	g.scroll.grid = g
	for dir in Direction {
		axis := axis_index(dir)
		// The content got smaller. Without this nothing would be visible until scroll_area returns to it.
		if info.offset[axis] > scroll_max(info^, dir) + 20 do scroll_to(info, max(f64), dir)
	}
	g.offset = info.offset

	scale := g.scroll.outer.rect_scale.s
	if g.state.scale != 0 && g.state.scale != scale {
		// Text has different size after rounding to pixels.
		grid_start_sizing(g, .Both)
	}
	g.state.scale = scale

	header := &g.state.header
	header.offset.x = info.offset.x
	header.virtual_size.w = f64(x)
	header_init := Scroll_Area_Init {
		info           = header,
		vertical       = .None,
		horizontal     = .Given,
		horizontal_bar = .Hide,
		frame_offset   = [2]f64{info.offset.x, 0},
	}
	height := Size{0, g.state.header_height}
	header_options := Options {
		id_extra         = 1, // Scroll has the same parent and place.
		name             = "Grid_Header",
		expand           = .Horizontal,
		corners          = Corner_Rect{},
		min_size_content = height,
		max_size_content = Size{UNLIMITED, height.h},
		theme            = opts.theme,
	}
	g.header = scroll_area_begin(header_init, header_options, loc)
	g.header.grid = g
	return g
}

grid_end :: proc(g: ^Grid_Widget) {
	if !g.body_started do grid_start_body(g)
	s, state, info := g.scroll, g.state, g.scroll.info
	header := &state.header
	if header.offset.x != g.offset.x {
		info.offset.x = header.offset.x
		info.user_scroll.x += header.user_scroll.x
	}

	rows, rows_given := g.init.rows.?
	if !rows_given do rows = g.seen_rows
	if g.init.cols == nil && len(g.columns) != g.seen_cols {
		resize(&g.columns, g.seen_cols)
		refresh()
	}
	if !rows_given && state.rows != rows do refresh()
	state.rows = rows

	// Sizes can change anywhere, but the first visible cell should stay at its place.
	first_col, first_row := grid_col_at(g, f32(g.offset.x)), grid_row_at(g, g.offset.y)
	first_x := g.columns[first_col].x if first_col < len(g.columns) else 0
	first_y := grid_row_y(g, first_row)
	at_end: [Direction]bool
	for dir in Direction {
		end := scroll_max(info^, dir)
		at_end[dir] = end > 0 && info.offset[axis_index(dir)] >= end
	}

	cols_changed := false
	x: f32
	for &c in g.columns {
		if c.sizing && c.needed > 0 {
			if c.needed != c.width {
				c.width = c.needed
				cols_changed = true
			} else if c.has_cell {
				c.sizing = false
			}
		}
		c.x = x
		x += c.width
	}
	data_set_slice(g.id, "_grid_columns", g.columns[:])

	header_height := g.header_needed
	if !state.sizing_rows && header_height > 0 do header_height = max(header_height, state.header_height)
	header_changed := header_height != state.header_height
	state.header_height = header_height

	rows_changed := false
	if state.sizing_rows && len(g.made_rows) > 0 {
		// Rows which are not made get the most common height and forget their own one. They get larger again when they
		// are made.
		heights := make([]f32, len(g.made_rows), frame_allocator())
		for made, i in g.made_rows do heights[i] = made.height
		slice.sort(heights)
		common, common_count, count := heights[0], 0, 0
		for h, i in heights {
			count = count + 1 if i > 0 && h == heights[i - 1] else 1
			if count > common_count do common, common_count = h, count
		}
		changed := make([dynamic]Grid_Row_Height, 0, len(g.made_rows), frame_allocator())
		for made in g.made_rows {
			if made.height != common do append(&changed, Grid_Row_Height{row = made.row, height = made.height})
		}
		rows_changed = common != state.row_height || len(changed) != len(g.row_heights)
		for h, i in changed {
			if rows_changed do break
			rows_changed = h.row != g.row_heights[i].row || h.height != g.row_heights[i].height
		}
		state.row_height = common
		if rows_changed do g.row_heights = changed[:]
		// Text can be broken into lines differently in the new widths.
		if !rows_changed && !cols_changed && !header_changed do state.sizing_rows = false
	} else {
		for made in g.made_rows {
			if made.height <= grid_row_height(g, made.row) do continue
			rows_changed = true
			break
		}
		if rows_changed {
			merged := make([dynamic]Grid_Row_Height, 0, len(g.row_heights) + len(g.made_rows), frame_allocator())
			old := g.row_heights
			for made in g.made_rows {
				for len(old) > 0 && old[0].row < made.row {
					append(&merged, old[0])
					old = old[1:]
				}
				height := state.row_height
				if len(old) > 0 && old[0].row == made.row {
					height = old[0].height
					old = old[1:]
				}
				height = max(height, made.height)
				if height != state.row_height do append(&merged, Grid_Row_Height{row = made.row, height = height})
			}
			append(&merged, ..old)
			g.row_heights = merged[:]
		}
	}
	if rows_changed {
		y: f64
		next := 0 // The first row which is not in y.
		for &h in g.row_heights {
			h.y = y + f64(h.row - next) * f64(state.row_height)
			y = h.y + f64(h.height)
			next = h.row + 1
		}
	}
	data_set_slice(g.id, "_grid_rows", g.row_heights)

	info.virtual_size = {f64(x), grid_row_y(g, rows)}
	if cols_changed || rows_changed {
		moved: [2]f64
		if first_col < len(g.columns) do moved.x = f64(g.columns[first_col].x - first_x)
		moved.y = grid_row_y(g, first_row) - first_y
		for dir in Direction {
			if at_end[dir] do scroll_to(info, max(f64), dir)
			else if moved[axis_index(dir)] != 0 do scroll_by(info, moved[axis_index(dir)], dir)
		}
	}
	if cols_changed || rows_changed || header_changed do refresh()

	s.min_size = options_pad_size(s.options, {x, f32(info.virtual_size.h)})
	scroll_area_end(s)
}

// Finds out sizes of columns and rows again from cells made in this frame. Call it inside of grid when the user wants
// it or when the content or font has changed. It can be also inside of a header or a cell. Limit the size of a cell
// by max_size_content.
//
// Rows which are not made get the most common height.
grid_auto_size :: proc(which := Grid_Auto_Size.Both) {
	g := grid_around(from_cell = true)
	if g == nil {
		parents_error(parent_get(), "grid_auto_size is not inside of grid. Parents:")
		return
	}
	grid_start_sizing(g, which)
}

@(private = "file")
grid_start_sizing :: proc(g: ^Grid_Widget, which: Grid_Auto_Size) {
	if which != .Rows do for &c in g.columns do c.sizing = true
	if which != .Cols do g.state.sizing_rows = true
}

// Returns which rows to make, the last one is not included. One more row is made at each side, so the Tab key can reach
// widgets in it. Needs the number of rows in Grid_Init. Call it after all headers.
@(require_results)
grid_rows :: proc() -> (first, last: int) {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "grid_rows is not directly inside of grid. Parents:")
		return
	}
	rows, ok := g.init.rows.?
	if !ok {
		parents_error(g.scroll.outer, "grid_rows needs the number of rows in Grid_Init. Parents:")
		return 0, g.state.rows
	}
	// Cells can be then in virtual_parent.
	if !g.body_started do grid_start_body(g)
	height := g.scroll.info.viewport_size.h
	// The size is not known yet, so make rows which will be probably visible.
	if height <= 0 do return 0, clamp(rows, 0, 50)
	first = clamp(grid_row_at(g, g.offset.y) - 1, 0, max(0, rows))
	last = clamp(grid_row_at(g, g.offset.y + f64(height)) + 2, first, max(0, rows))
	return
}

// The same as grid_rows for columns. It is useful only when there are many of them. Headers can use it too.
@(require_results)
grid_cols :: proc() -> (first, last: int) {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "grid_cols is not directly inside of grid. Parents:")
		return
	}
	cols := len(g.columns)
	if g.init.cols == nil {
		parents_error(g.scroll.outer, "grid_cols needs the number of columns in Grid_Init. Parents:")
		return 0, cols
	}
	width := g.scroll.info.viewport_size.w
	if width <= 0 do return 0, min(cols, 10)
	first = clamp(grid_col_at(g, f32(g.offset.x)) - 1, 0, cols)
	last = clamp(grid_col_at(g, f32(g.offset.x) + width) + 2, first, cols)
	return
}

// Cell at the top of the column. Children are placed below each other as in grid_cell.
@(require_results)
@(deferred_in = grid_header_end_of_block)
grid_header :: proc(col: int, opts: Options = {}, loc := #caller_location) -> bool {
	_ = grid_header_begin(col, opts, loc)
	return true
}

@(private)
grid_header_end_of_block :: proc(_: int, _: Options, loc: runtime.Source_Code_Location) {
	wd := parent_find(&grid_cell_procs, loc)
	if wd != nil do grid_cell_end(container_of(wd, Grid_Cell_Widget, "wd"))
}

// Like grid_header, but it must be ended by grid_cell_end.
@(require_results)
grid_header_begin :: proc(col: int, opts: Options = {}, loc := #caller_location) -> ^Grid_Cell_Widget {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "Header is not directly inside of grid. Parents:")
	} else if g.body_started {
		parents_error(parent_get(), "Headers must be before cells of grid and before grid_rows. Parents:")
		g = nil
	}
	return grid_cell_make(g, col, -1, opts, loc)
}

// One cell of grid. Children are placed below each other:
//
//     if dvui.grid_cell(0, row, {key = person.id}) do dvui.label(person.name)
//
// Its position and size are given by the grid, so expand, gravity and rect in options are ignored.
@(require_results)
@(deferred_in = grid_cell_end_of_block)
grid_cell :: proc(
	col, row: int,
	init: Grid_Cell_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> bool {
	_ = grid_cell_begin(col, row, init, opts, loc)
	return true
}

@(private)
grid_cell_end_of_block :: proc(_, _: int, _: Grid_Cell_Init, _: Options, loc: runtime.Source_Code_Location) {
	wd := parent_find(&grid_cell_procs, loc)
	if wd != nil do grid_cell_end(container_of(wd, Grid_Cell_Widget, "wd"))
}

// Like grid_cell, but it must be ended by grid_cell_end.
@(require_results)
grid_cell_begin :: proc(
	col, row: int,
	init: Grid_Cell_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Grid_Cell_Widget {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "Cell is not directly inside of grid. Parents:")
		return grid_cell_make(nil, col, max(0, row), opts, loc)
	}
	if !g.body_started do grid_start_body(g)

	// The row is a part of the ID, so any key can be used without a collision.
	parent := parent_get()
	id := id_get(init.key.? or_else row, g.scroll.outer.loc)
	if g.row == nil || g.row.id != id {
		area := children_area(parent)
		g.row = new(Widget_Data, frame_allocator())
		g.row^ = {
			id         = id,
			parent     = parent,
			procs      = &grid_row_procs,
			options    = {name = "Grid_Row"},
			rect       = area,
			rect_scale = screen_rect_scale(parent, area),
			loc        = g.scroll.outer.loc,
		}
	}
	rows, rows_given := g.init.rows.?
	if row < 0 || (rows_given && row >= rows) {
		parents_error(parent, "Row of the cell is outside of grid. Parents:")
		g = nil
	}
	return grid_cell_make(g, col, max(0, row), opts, loc)
}

grid_cell_end :: proc(c: ^Grid_Cell_Widget) {
	widget_finish(c)
	parent_reset(c)
	if parent := c.parent; parent.procs == &grid_row_procs {
		parent.parent.last_child = parent.last_child
		parent_set(parent.parent)
	}
	g := c.grid
	if g == nil do return

	// Whole pixels keep borders sharp. The tolerance is for rounding errors.
	s := c.rect_scale.s
	w := max(GRID_MIN_SIZE, math.ceil(c.min_size.w * s - 0.01) / s)
	h := max(GRID_MIN_SIZE, math.ceil(c.min_size.h * s - 0.01) / s)
	column := &g.columns[c.col]
	column.needed = max(column.needed, w)
	if c.row == -1 {
		g.header_needed = max(g.header_needed, h)
		return
	}
	column.has_cell = true
	i := len(g.made_rows)
	if i > 0 && g.made_rows[i - 1].row >= c.row {
		i, _ = slice.binary_search_by(g.made_rows[:], c.row, proc(made: Grid_Made_Row, row: int) -> slice.Ordering {
			return slice.cmp(made.row, row)
		})
	}
	if i < len(g.made_rows) && g.made_rows[i].row == c.row {
		g.made_rows[i].height = max(g.made_rows[i].height, h)
	} else {
		inject_at(&g.made_rows, i, Grid_Made_Row{c.row, h})
	}
}

@(private = "file")
grid_around :: proc(from_cell := false) -> ^Grid_Widget {
	for wd := parent_get(); wd != nil && !wd.subwindow; wd = wd.parent {
		if !from_cell && wd.procs == &grid_cell_procs do break
		if wd.procs != &scroll_area_procs do continue
		if g := container_of(wd, Scroll_Area_Widget, "wd").grid; g != nil do return g
	}
	return nil
}

@(private = "file")
grid_start_body :: proc(g: ^Grid_Widget) {
	if parent_get() != &g.header.wd {
		parents_error(parent_get(), "The first cell of grid is in another widget, call grid_rows before it. Parents:")
	}
	scroll_area_end(g.header)
	g.body_started = true
	// Positions of cells are relative to the visible part, see rect in grid_cell_make.
	g.scroll.init.frame_offset = [2]f64{g.offset.x, 0}
	scroll_area_content_begin(g.scroll)
	// The wheel over headers scrolls cells too.
	g.scroll.event_rect = widget_rect_scale(g.scroll.inner, .Border).r
}

// Without a grid the cell is not visible.
@(private = "file")
grid_cell_make :: proc(
	g: ^Grid_Widget,
	col, row: int,
	opts: Options,
	loc: runtime.Source_Code_Location,
) -> ^Grid_Cell_Widget {
	c := new(Grid_Cell_Widget, frame_allocator())
	c.grid, c.col, c.row = g, col, row
	if g != nil {
		if cols, ok := g.init.cols.?; col < 0 || (ok && col >= cols) {
			parents_error(parent_get(), "Column of the cell is outside of grid. Parents:")
			c.grid = nil
		}
	}

	o := options_override({name = "Grid_Cell"}, opts)
	o.id_extra = col
	o.expand = nil
	if c.grid != nil {
		if col >= len(g.columns) do grid_set_cols(g, col + 1)
		column := g.columns[col]
		o.rect = Rect{column.x, 0, column.width, g.state.header_height}
		if row != -1 {
			o.rect = Rect{column.x, f32(grid_row_y(g, row) - g.offset.y), column.width, grid_row_height(g, row)}
			g.seen_rows = max(g.seen_rows, row + 1)
		}
		g.seen_cols = max(g.seen_cols, col + 1)
	} else {
		o.rect = Rect{-10_000, 0, 0, 0}
	}
	if g != nil && row != -1 do parent_set(g.row)
	c.wd = widget_init(o, &grid_cell_procs, loc)
	widget_register(c)
	widget_draw_background(c, fade = 0)
	parent_set(c)
	return c
}

// New columns do not know their width yet.
@(private = "file")
grid_set_cols :: proc(g: ^Grid_Widget, count: int) {
	if len(g.columns) > count do resize(&g.columns, max(0, count))
	for len(g.columns) < count {
		x: f32
		if len(g.columns) > 0 {
			previous := g.columns[len(g.columns) - 1]
			x = previous.x + previous.width
		}
		append(&g.columns, Grid_Column{width = 100, sizing = true, x = x})
	}
}

// The last column before the first one after the position. Zero when there are no columns.
@(private = "file")
grid_col_at :: proc(g: ^Grid_Widget, x: f32) -> int {
	col := 0
	for col + 1 < len(g.columns) && g.columns[col + 1].x <= x do col += 1
	return col
}

// The row can be after the last one.
@(private = "file")
grid_row_at :: proc(g: ^Grid_Widget, y: f64) -> int {
	default := f64(g.state.row_height)
	i, _ := slice.binary_search_by(g.row_heights, y, proc(h: Grid_Row_Height, y: f64) -> slice.Ordering {
		return .Less if h.y <= y else .Greater
	})
	if i == 0 do return max(0, int(y / default))
	previous := g.row_heights[i - 1]
	after := y - previous.y - f64(previous.height)
	return previous.row if after < 0 else previous.row + 1 + int(after / default)
}

@(private = "file")
grid_row_y :: proc(g: ^Grid_Widget, row: int) -> f64 {
	default := f64(g.state.row_height)
	i := grid_row_height_index(g, row)
	if i == 0 do return f64(row) * default
	previous := g.row_heights[i - 1]
	return previous.y + f64(previous.height) + f64(row - previous.row - 1) * default
}

@(private = "file")
grid_row_height :: proc(g: ^Grid_Widget, row: int) -> f32 {
	i := grid_row_height_index(g, row)
	if i < len(g.row_heights) && g.row_heights[i].row == row do return g.row_heights[i].height
	return g.state.row_height
}

// How many rows before this one are in row_heights.
@(private = "file")
grid_row_height_index :: proc(g: ^Grid_Widget, row: int) -> int {
	i, _ := slice.binary_search_by(g.row_heights, row, proc(h: Grid_Row_Height, row: int) -> slice.Ordering {
		return slice.cmp(h.row, row)
	})
	return i
}
