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
	// When columns do not fit, they get narrower instead of scrolling. Those which are wider than their content are
	// first. Columns with fixed in Grid_Header_Init do not change.
	shrink:         bool,
}

Grid_Widget :: struct {
	id:              Id,
	init:            Grid_Init,
	scroll:          ^Scroll_Area_Widget, // Contains cells. Its field outer is the whole widget.
	header:          ^Scroll_Area_Widget,
	header_group:    ^Focus_Group_Widget, // Arrows move focus between widgets in headers.
	body_started:    bool, // Headers can no longer be added.
	state:           ^Grid_State,
	columns:         [dynamic]Grid_Column,
	row_heights:     []Grid_Row_Height,
	offset:          [2]f64, // Which part of the content is at the top left corner in this frame.
	made_rows:       [dynamic]Grid_Made_Row, // Sorted by row.
	seen_cols:       int, // The last made column and row plus one.
	seen_rows:       int,
	header_needed:   f32,
	resize_distance: Maybe(f32), // How far the user has moved the edge of resized_col from State.
	row:             ^Widget_Data, // Parent of the last cell.
}

Grid_Header_Init :: struct {
	fixed: bool, // The user cannot change the width of the column.
}

// Order of rows chosen by the user, see grid_sort_button.
Grid_Sort :: struct {
	col:        Maybe(int), // Nil means that rows are not sorted.
	descending: bool,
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
	expand:      bool,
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
	resized_id:    Id, // Header whose edge the user drags. Zero means none.
	resized_col:   int,
	resize_start:  f32, // Where the mouse was pressed, in physical units.
}

@(private)
Grid_Column :: struct {
	width:       f32, // Without expanding and shrinking.
	content:     f32, // Width of the widest cell when it was found out. Zero when it is not known yet.
	sizing:      bool, // The content is being found out.
	user_width:  bool, // The width was changed by the user, so it does not depend on the content.
	expand:      bool,
	fixed:       bool,
	x, shown:    f32, // The place which the column really has.
	// The following ones are for the current frame.
	needed:      f32,
	has_cell:    bool, // Except for the header.
	made:        bool, // Has a header or a cell.
	made_expand: bool, // Some of them wants to expand.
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

// How far from the edge of a header the user can start dragging it.
@(private = "file")
GRID_HANDLE_SIZE :: 4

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
// - Each column is as wide as its widest cell when the column appears. Later it changes only after grid_auto_size
//   or when the user drags the edge of its header.
// - Columns with expand in options of some cell or header share the remaining space in the ratio of their widths.
// - Rows get larger when their cells need it, but they get smaller only after grid_auto_size or after changing the
//   width of columns.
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
	for &c in g.columns do c.needed, c.has_cell, c.made, c.made_expand = 0, false, false, false

	g.row_heights = data_get_slice(g.id, "_grid_rows", Grid_Row_Height)
	first_state := Grid_State {
		// It is only an estimate for a label with the default padding.
		row_height  = max(GRID_MIN_SIZE, math.ceil(font_text_height(options_font(options)) + 12)),
		sizing_rows = true,
	}
	g.state = data_get_ptr_default(g.id, "_grid", first_state)

	info := init.info
	if info == nil do info = data_get_ptr_default(g.id, "_grid_scroll", Scroll_Info{})
	if g.state.resized_id != 0 {
		if !mouse_captured(g.state.resized_id) do g.state.resized_id = 0
		// Values which are not read in a frame are forgotten.
		_ = data_get_slice(g.id, "_grid_resize", Grid_Column)
	}
	// The horizontal bar is needed only when columns do not fit even after shrinking.
	min_width: f32
	for c in g.columns do min_width += GRID_MIN_SIZE if init.shrink && !c.fixed else c.width
	info.virtual_size.w = grid_virtual_width(g, info^, min_width)
	info.virtual_size.h = grid_row_y(g, max(0, init.rows.? or_else g.state.rows))
	scroll_init := Scroll_Area_Init {
		info           = info,
		vertical       = .Given,
		horizontal     = .Given,
		vertical_bar   = init.vertical_bar,
		horizontal_bar = init.horizontal_bar,
	}
	g.scroll = scroll_area_frame_begin(scroll_init, options, g.state.header_height, loc)
	g.scroll.grid = g
	grid_place_cols(g)
	info.virtual_size.w = grid_virtual_width(g, info^, grid_cols_width(g))
	for dir in Direction {
		axis := axis_index(dir)
		// The content got smaller. Without this nothing would be visible until scroll_area returns to it.
		if info.offset[axis] > scroll_max(info^, dir) + 20 do scroll_to(info, max(f64), dir)
	}
	g.offset = info.offset

	scale := g.scroll.outer.rect_scale.s
	if g.state.scale != 0 && g.state.scale != scale {
		// Text has different size after rounding to pixels.
		for &c in g.columns do c.sizing = true
		g.state.sizing_rows = true
	}
	g.state.scale = scale

	header := &g.state.header
	header.offset.x = info.offset.x
	header.virtual_size.w = info.virtual_size.w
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
	g.header_group = focus_group_begin({dir = .Horizontal}, {tab_index = opts.tab_index})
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
		// The dragged edge must stay under the mouse.
		if dir == .Horizontal && (state.resized_id != 0 || g.resize_distance != nil) do continue
		end := scroll_max(info^, dir)
		at_end[dir] = end > 0 && info.offset[axis_index(dir)] >= end
	}

	if by, ok := g.resize_distance.?; ok do grid_resize_col(g, by)
	cols_changed := false
	for &c in g.columns {
		if c.made do c.expand = c.made_expand
		if c.sizing && c.needed > 0 {
			if !c.user_width do c.width = c.needed
			if c.needed != c.content {
				c.content = c.needed
				cols_changed = true
			} else if c.has_cell {
				c.sizing = false
			}
		}
	}
	if grid_place_cols(g) do cols_changed = true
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

	info.virtual_size = {grid_virtual_width(g, info^, grid_cols_width(g)), grid_row_y(g, rows)}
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

	width: f32
	for c in g.columns do width += c.width
	s.min_size = options_pad_size(s.options, {width, f32(info.virtual_size.h)})
	scroll_area_end(s)
}

// Finds out sizes of columns and rows again from cells made in this frame. Call it inside of grid when the user wants
// it or when the content or font has changed. It also forgets widths set by the user. It can be also inside of a header
// or a cell. Limit the size of a cell by max_size_content.
//
// Rows which are not made get the most common height.
grid_auto_size :: proc(which := Grid_Auto_Size.Both) {
	g := grid_around(from_cell = true)
	if g == nil {
		parents_error(parent_get(), "grid_auto_size is not inside of grid. Parents:")
		return
	}
	if which != .Rows {
		for &c in g.columns do c.sizing, c.user_width = true, false
		g.state.resized_id, g.resize_distance = 0, nil
	}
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

// Cell at the top of the column. Children are placed below each other as in grid_cell. The user can change the width of
// the column by dragging the right edge of its header. Next columns then get or lose space when columns fill the
// whole width.
@(require_results)
@(deferred_in = grid_header_end_of_block)
grid_header :: proc(col: int, init: Grid_Header_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = grid_header_begin(col, init, opts, loc)
	return true
}

@(private)
grid_header_end_of_block :: proc(_: int, _: Grid_Header_Init, _: Options, loc: runtime.Source_Code_Location) {
	wd := parent_find(&grid_cell_procs, loc)
	if wd != nil do grid_cell_end(container_of(wd, Grid_Cell_Widget, "wd"))
}

// Like grid_header, but it must be ended by grid_cell_end.
@(require_results)
grid_header_begin :: proc(
	col: int,
	init: Grid_Header_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Grid_Cell_Widget {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "Header is not directly inside of grid. Parents:")
	} else if g.body_started {
		parents_error(parent_get(), "Headers must be before cells of grid and before grid_rows. Parents:")
		g = nil
	}
	c := grid_cell_make(g, col, -1, opts, loc)
	if c.grid == nil do return c
	g.columns[col].fixed = init.fixed

	// When columns fill the whole width, the edge can be moved only if a column after it can change.
	filled := grid_cols_filled(g)
	can_resize := !init.fixed && (!filled || grid_cols_width(g) > g.scroll.info.viewport_size.w + 0.01)
	if !init.fixed do for next in g.columns[col + 1:] do can_resize ||= next.expand || !next.fixed
	state := g.state
	if !can_resize && state.resized_id != c.id do return c

	handle := c.rect_scale.r
	size := GRID_HANDLE_SIZE * c.rect_scale.s
	handle.x += handle.w - size
	handle.w = 2 * size
	for &e in events() {
		if !event_match(&e, c.id, handle) do continue
		ev := e.kind.(Mouse_Event) or_continue
		switch ev.action {
		case .Focus:
			// Dragging the edge does not take focus from other widgets.
			e.handled = true
		case .Press:
			if !button_is_primary(ev.button) do break
			e.handled = true
			mouse_capture_rect(c.id, handle, &e)
			state.resized_id, state.resized_col, state.resize_start = c.id, col, ev.pos.x
			data_set_slice(g.id, "_grid_resize", g.columns[:])
		case .Motion, .Release:
			if e.target != c.id do break
			if ev.action == .Release && !button_is_primary(ev.button) do break
			e.handled = true
			if state.resized_id == c.id do g.resize_distance = (ev.pos.x - state.resize_start) / c.rect_scale.s
			if ev.action == .Motion do break
			state.resized_id = 0
			mouse_release(&e)
		case .Position:
			cursor_set(.Resize_W_E)
		}
	}
	return c
}

// Button for grid_header which lets the user sort rows by the column. The arrow shows the current order. Returns
// whether the user has changed it, so the application should sort its data:
//
//     if dvui.grid_header(0) {
//         if dvui.grid_sort_button("Name", &sort) do sort_people(people, sort)
//     }
//
// The first click sorts from the smallest value, the next one reverses the order. Heights of rows are then found out
// again.
grid_sort_button :: proc(
	text: string,
	sort: ^Grid_Sort,
	init: Button_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) {
	col := -1
	for wd := parent_get(); wd != nil && !wd.subwindow; wd = wd.parent {
		if wd.procs != &grid_cell_procs do continue
		c := container_of(wd, Grid_Cell_Widget, "wd")
		if c.row == -1 do col = c.col
		break
	}
	if col == -1 do parents_error(parent_get(), "grid_sort_button is not inside of grid_header. Parents:")

	defaults := Options {
		name    = "Grid_Sort_Button",
		expand  = .Both,
		margin  = Rect{},
		corners = Corner_Rect{},
	}
	b := button_begin(init, options_override(defaults, opts), loc)
	defer button_end(b)
	if b.clicked && col != -1 {
		sort^ = {
			col        = col,
			descending = sort.col == col && !sort.descending,
		}
		grid_auto_size(.Rows)
		changed = true
	}
	if box({dir = .Horizontal}, {expand = .Horizontal, gravity_y = 0.5}) {
		// The space is there always, so the width does not depend on the order.
		arrow: Widget_Data
		size := size_all(font_text_height(options_font(b.content_options)))
		spacer({min_size_content = size, gravity_x = 1, gravity_y = 0.5, data_out = &arrow})
		if sort.col == col && widget_visible(&arrow) {
			r := widget_rect_scale(&arrow, .Content).r
			draw_chevron(r, options_paint(b.content_options, .Text), up = !sort.descending)
		}
		label(text, {align = {0.5, 0}}, options_override(b.content_options, {expand = .Both, gravity_y = 0.5}))
	}
	return
}

// One cell of grid. Children are placed below each other:
//
//     if dvui.grid_cell(0, row, {key = person.id}) do dvui.label(person.name)
//
// Its position and size are given by the grid, so gravity and rect in options are ignored. Horizontal expand is for the
// whole column.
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
	w := math.ceil(max(GRID_MIN_SIZE, c.min_size.w) * s - 0.01) / s
	h := math.ceil(max(GRID_MIN_SIZE, c.min_size.h) * s - 0.01) / s
	column := &g.columns[c.col]
	column.needed = max(column.needed, w)
	column.made = true
	column.made_expand ||= c.expand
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
	if parent_get() != &g.header_group.wd {
		parents_error(parent_get(), "The first cell of grid is in another widget, call grid_rows before it. Parents:")
	}
	focus_group_end(g.header_group)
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
	expand := o.expand.? or_else .None
	c.expand = expand == .Horizontal || expand == .Both
	o.expand = nil
	if c.grid != nil {
		if col >= len(g.columns) do grid_set_cols(g, col + 1)
		column := g.columns[col]
		o.rect = Rect{column.x, 0, column.shown, g.state.header_height}
		if row != -1 {
			o.rect = Rect{column.x, f32(grid_row_y(g, row) - g.offset.y), column.shown, grid_row_height(g, row)}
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
			x = previous.x + previous.shown
		}
		append(&g.columns, Grid_Column{width = 100, shown = 100, sizing = true, x = x})
	}
}

// Whether columns use exactly the available width. They can still overflow.
@(private = "file")
grid_cols_filled :: proc(g: ^Grid_Widget) -> bool {
	width: f32
	for c in g.columns {
		if c.expand do return true
		width += c.width
	}
	return g.init.shrink && width > grid_cols_available(g) - 0.01
}

// Whole pixels, so nothing is visible after the last column. Zero when it is not known yet.
@(private = "file")
grid_cols_available :: proc(g: ^Grid_Widget) -> f32 {
	s := g.scroll.outer.rect_scale.s
	return math.floor(g.scroll.info.viewport_size.w * s + 0.01) / s if s > 0 else 0
}

@(private = "file")
grid_cols_width :: proc(g: ^Grid_Widget) -> f32 {
	if len(g.columns) == 0 do return 0
	last := g.columns[len(g.columns) - 1]
	return last.x + last.shown
}

// The visible part does not move when the user drags the edge of a header and the content gets narrower.
@(private = "file")
grid_virtual_width :: proc(g: ^Grid_Widget, info: Scroll_Info, width: f32) -> f64 {
	if g.state.resized_id == 0 || info.offset.x <= 0 do return f64(width)
	return max(f64(width), info.offset.x + f64(info.viewport_size.w))
}

// Expands or shrinks columns to the available width.
@(private = "file")
grid_place_cols :: proc(g: ^Grid_Widget) -> (changed: bool) {
	s := g.scroll.outer.rect_scale.s
	min_width := math.ceil(GRID_MIN_SIZE * s - 0.01) / s if s > 0 else GRID_MIN_SIZE
	available := grid_cols_available(g)
	total, expanded: f32
	for c in g.columns {
		total += c.width
		if c.expand do expanded += c.width
	}
	widths := make([]f32, len(g.columns), frame_allocator())
	for c, i in g.columns do widths[i] = c.width
	if g.init.shrink && available > 0 && total > available {
		// First remove the space which is not needed by the content.
		spare: f32
		for c, i in g.columns {
			if !c.fixed && c.content > 0 do widths[i] = min(c.width, c.content)
			spare += c.width - widths[i]
		}
		rest, flexible := available, f32(0)
		for c, i in g.columns {
			if c.fixed do rest -= c.width
			else do flexible += widths[i]
		}
		if rest >= flexible {
			kept := (rest - flexible) / spare if spare > 0 else 0
			for c, i in g.columns do widths[i] += (c.width - widths[i]) * kept
		} else {
			// Then all columns keep their ratio. Those which would be too narrow leave less space for others.
			factor: f32
			for {
				factor = max(0, rest / flexible)
				next_rest, next_flexible := available, f32(0)
				for c, i in g.columns {
					if c.fixed do next_rest -= c.width
					else if widths[i] * factor <= min_width do next_rest -= min_width
					else do next_flexible += widths[i]
				}
				if !(next_flexible < flexible) || next_flexible == 0 do break
				rest, flexible = next_rest, next_flexible
			}
			for c, i in g.columns do if !c.fixed do widths[i] = max(min_width, widths[i] * factor)
		}
	} else if expanded > 0 && total < available {
		for c, i in g.columns do if c.expand do widths[i] *= 1 + (available - total) / expanded
	}

	x, end: f32
	for &c, i in g.columns {
		width := widths[i]
		end += width
		rounded := math.round(end * s) / s if s > 0 else end
		width = rounded - x
		if abs(width - c.shown) > 0.001 {
			changed = true
			// Text can be broken into lines differently.
			if !c.sizing do g.state.sizing_rows = true
		}
		c.x, c.shown = x, width
		x = rounded
	}
	return
}

// Moves the right edge of the column by the distance from the place where the user started to drag it. Columns before
// it keep their widths. When columns fill the whole width, those after it get or lose the space.
@(private = "file")
grid_resize_col :: proc(g: ^Grid_Widget, by: f32) {
	EPSILON :: 0.01
	col := g.state.resized_col
	// Everything is computed from the start, so the user can return to it.
	start := data_get_slice(g.id, "_grid_resize", Grid_Column)
	if len(start) != len(g.columns) do return
	s := g.scroll.outer.rect_scale.s
	min_width := math.ceil(GRID_MIN_SIZE * s - 0.01) / s
	available := grid_cols_available(g)

	total: f32
	any_expanded := false
	for c in start {
		total += c.width
		any_expanded ||= c.expand
	}
	shrunk := g.init.shrink && total > available - EPSILON
	// Whether some column up to the dragged edge would change its width instead of overflowing.
	flexible_before := g.init.shrink
	for c in start[:col + 1] do flexible_before ||= c.expand && c.shown > c.width + EPSILON

	shown := make([]f32, len(start), frame_allocator())
	for c, i in start do shown[i] = c.shown
	shown[col] = max(min_width, math.round((shown[col] + by) * s) / s)
	rest := available
	for w in shown do rest -= w
	if rest < 0 || any_expanded || shrunk {
		// First expanded columns change up to their width, then all of them.
		for expanded in ([?]bool{true, false}) {
			if !expanded && rest < 0 && !flexible_before do break
			for c, i in start {
				if i <= col || (!c.expand if expanded else c.fixed) do continue
				limit := math.ceil(c.width * s - 0.01) / s if expanded else min_width
				changed := max(shown[i] + rest, min(shown[i], limit))
				rest -= changed - shown[i]
				shown[i] = changed
			}
		}
		if rest > 0 || flexible_before do shown[col] = max(min_width, shown[col] + rest)
	}

	// Find widths from which grid_place_cols makes the wanted ones. Expanded columns must keep their ratio, because it
	// is used also when the available space changes. Shrunk columns simply stay as the user sees them.
	width_before, width_after: f32
	narrowest := max(f32)
	total = 0
	for c, i in start {
		total += shown[i]
		if !c.expand do continue
		width_before += c.width
		width_after += shown[i]
		narrowest = min(narrowest, shown[i])
	}
	factor := f32(1)
	if !shrunk && abs(total - available) < EPSILON && width_before > 0 {
		factor = clamp(width_after / width_before, 1, max(1, narrowest / min_width))
	}
	moved := math.round(by * s) != 0
	for &c, i in g.columns {
		c.width, c.user_width = start[i].width, start[i].user_width
		width := shown[i] / factor if start[i].expand else shown[i]
		if !moved || abs(width - c.width) <= EPSILON do continue
		c.width, c.user_width = width, true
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
