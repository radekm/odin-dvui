package dvui

import "base:runtime"
import "core:math"
import "core:slice"
import "core:strings"
import "core:time"

Grid_Init :: struct {
	// Nil means that they are counted from cells made in the previous frame, but grid_cols and grid_rows need them.
	cols, rows:     Maybe(int),
	info:           ^Scroll_Info, // Nil means that the widget remembers the position itself.
	vertical_bar:   Scroll_Bar_Mode,
	horizontal_bar: Scroll_Bar_Mode,
	// When columns do not fit, they get narrower instead of scrolling. Those which are wider than their content are
	// first. Columns with fixed in Grid_Header_Init do not change.
	shrink:         bool,
	cursor:         ^Grid_Pos, // Nil means that the widget remembers it itself.
	cursor_mode:    Grid_Cursor_Mode,
	select_rows:    bool, // The user can select rows, see grid_selection_changed. It needs a cursor.
}

// Place of a cell.
Grid_Pos :: struct {
	col, row: int,
}

// What the user moves by the keyboard.
Grid_Cursor_Mode :: enum {
	Cell, // Arrows and Tab go to the next cell.
	Row, // Only up and down. Tab goes through widgets in the row and then it leaves the grid.
	None, // There is no cursor. Arrows scroll the grid and Tab goes through all widgets in it.
}

Grid_Selection_Kind :: enum {
	Only, // Select these rows and no others.
	Add,
	Toggle,
}

// What the user did with the selection of rows.
Grid_Selection_Change :: struct {
	kind:        Grid_Selection_Kind,
	first, last: int, // The last row is not included.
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
	cursor:          ^Grid_Pos, // Never nil. It can be outside of the grid until its end.
	cursor_made:     bool, // The cell exists.
	group:           ^Focus_Group_Widget, // Contains the content, so it is one stop for Tab. Nil when it is not needed.
	stops:           [dynamic]Grid_Cell_Stops, // Only for cells with widgets which can get focus.
	focused:         Id, // The following fields are for this one.
	focus_path:      []Id, // From the focused widget to the content of the grid. Empty when it is not in it.
	focused_pos:     Maybe(Grid_Pos), // Cell with the focused widget. Nil when it was not made yet.
	events_done:     bool,
	activated:       Maybe(Grid_Pos),
	activation_keys: [dynamic]^Event, // They are handled only when the application calls grid_activated.
	selection:       [dynamic]Grid_Selection_Change,
	editables:       [dynamic]Grid_Editable,
	edit_again:      bool, // Editing starts in the next frame, because the previous text is confirmed in this one.
	hidden_id:       Id, // Edited text which would not be visible, so it must be confirmed in this frame. Zero means none.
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
	key:      Maybe(int),
	selected: bool, // The cell is highlighted. Set it for all cells in the row.
}

Grid_Cell_Widget :: struct {
	using stack: Stack_Widget,
	grid:        ^Grid_Widget, // Nil when the cell is at a wrong place.
	col:         int,
	row:         int, // -1 in a header.
	expand:      bool,
	first_stop:  int, // In tab_stops of Window.
}

Grid_Auto_Size :: enum {
	Both,
	Cols,
	Rows,
}

Grid_Edit_Init :: struct {
	multiline:          bool, // Long lines are broken and Enter with Ctrl (Cmd on macOS) writes a newline.
	limit:              int, // The following ones are the same as in Text_Entry_Init.
	allowed_characters: string,
}

@(private)
Grid_Editable :: struct {
	pos:  Grid_Pos,
	id:   Id,
	init: Grid_Edit_Init,
}

@(private)
Grid_Edit_Kind :: enum {
	Keep, // Edits the current text.
	Replace, // The user has started writing, so the text is empty.
	Clear, // Only deletes the text.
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
	cursor:        Grid_Pos, // From the previous frame, so changes made by the application are known.
	show_cursor:   bool, // Scroll to it.
	backward:      bool, // The cursor came by Shift+Tab, so focus goes to the last widget in the cell.
	focused:       Id, // Widget in some cell which had focus in the previous frame.
	pressed:       Maybe(Grid_Pos), // Where the user pressed the mouse or a finger.
	anchor:        Maybe(int), // Row where the selection extended by Shift starts. Nil means the row with the cursor.
	double_click:  bool, // The current press is the second one.
	// The previous click, only with select_rows.
	clicked:       Maybe(Grid_Pos),
	click_pos:     Point_Physical,
	click_time:    time.Duration,
	offset:        [2]f64, // From the previous frame.
	edit_id:       Id, // Grid_editable which should start editing. Zero means none.
	edit_kind:     Grid_Edit_Kind,
	edited_id:     Id, // Grid_editable which was edited in the previous frame. Zero means none.
	edited:        Grid_Pos, // Its cell.
	// Grid_editable at the cursor. Zero means none. It stays while the cell is scrolled away.
	writable_id:   Id,
	writable:      Grid_Edit_Init, // Without allowed_characters.
	waiting_for:   Maybe(Grid_Pos), // Cell which should be shown before events for it are processed.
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

// Index in tab_stops of Window, the last one is not included.
@(private)
Grid_Cell_Stops :: struct {
	pos:        Grid_Pos,
	first, end: int,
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
// - The user moves the cursor by the keyboard and the mouse, see Grid_Cursor_Mode and grid_activated. When there is
//   a widget in the cell, it gets keyboard focus.
// - With select_rows the user can also select rows, see grid_selection_changed.
// - Text in cells made by grid_editable can be changed by the user.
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
	opts := opts
	opts = options_edited(opts, loc)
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
	g.stops.allocator = allocator
	g.activation_keys.allocator = allocator
	g.selection.allocator = allocator
	g.editables.allocator = allocator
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

	g.cursor = init.cursor
	if g.cursor == nil do g.cursor = data_get_ptr_default(g.id, "_grid_cursor", Grid_Pos{})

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
	if pos := g.state.edited; g.state.edited_id != 0 && info.viewport_size.w > 0 && info.viewport_size.h > 0 {
		y := grid_row_y(g, pos.row) - g.offset.y
		hidden := y + f64(grid_row_height(g, pos.row)) <= 0 || y >= f64(info.viewport_size.h)
		if pos.col < len(g.columns) {
			c := g.columns[pos.col]
			x := f64(c.x) - g.offset.x
			hidden ||= x + f64(c.shown) <= 0 || x >= f64(info.viewport_size.w)
		}
		if hidden {
			g.hidden_id = g.state.edited_id
			// Scroll one frame later, so the cell is still made and returns its text.
			g.offset = g.state.offset
			refresh()
		}
	}
	g.state.edited_id = 0
	g.state.offset = g.offset

	scale := g.scroll.outer.rect_scale.s
	if g.state.scale != 0 && g.state.scale != scale {
		// Text has different size after rounding to pixels.
		for &c in g.columns do c.sizing = true
		g.state.sizing_rows = true
	}
	g.state.scale = scale

	header := &g.state.header
	header.offset.x = g.offset.x
	header.virtual_size.w = info.virtual_size.w
	header_init := Scroll_Area_Init {
		info           = header,
		vertical       = .None,
		horizontal     = .Given,
		horizontal_bar = .Hide,
		frame_offset   = [2]f64{g.offset.x, 0},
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
	if g.init.cursor_mode != .None {
		grid_process_events(g)
		// The application can still change it in the block.
		if g.cursor^ != g.state.cursor do refresh()
	}
	w := current_window()
	if g.group != nil {
		w.tab_group = w.tab_stops[g.group.stop].group
		w.focus_group = nil
	}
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
	if state.show_cursor && info.viewport_size.h > 0 {
		pos := g.cursor^
		y := grid_row_y(g, pos.row)
		start, end: [Direction]f64
		start[.Vertical], end[.Vertical] = y, y + f64(grid_row_height(g, pos.row))
		if g.init.cursor_mode == .Cell && pos.col < len(g.columns) {
			c := g.columns[pos.col]
			start[.Horizontal], end[.Horizontal] = f64(c.x), f64(c.x + c.shown)
		}
		for dir in Direction {
			if dir == .Horizontal && g.init.cursor_mode == .Row do continue
			offset := info.offset[axis_index(dir)]
			size := f64(info.viewport_size.h if dir == .Vertical else info.viewport_size.w)
			shown := min(max(offset, end[dir] - size), start[dir])
			if shown == offset do continue
			scroll_to(info, shown, dir)
			refresh()
		}
		// The place can still change with sizes.
		state.show_cursor = state.sizing_rows || cols_changed || rows_changed
	}

	width: f32
	for c in g.columns do width += c.width
	s.min_size = options_pad_size(s.options, {width, f32(info.virtual_size.h)})
	scroll_area_end(s)
}

// Finds out sizes of columns and rows again from cells made in this frame. Call it inside of grid when the user wants
// it or when the content or font has changed. It also forgets widths set by the user. It can be also inside of a header
// or a cell. Limit the size of a cell by max_size_content.
//
// Call it also after changing the order of rows. Shift then extends the selection from the row with the cursor.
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
	if which != .Cols do g.state.sizing_rows, g.state.anchor = true, nil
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

// Returns the cell which the user has clicked on or where he has pressed Enter or the space bar. Call it in grid after
// all cells:
//
//     if cell, ok := dvui.grid_activated(); ok do open_file(files[cell.row])
//
// Clicks and keys used by widgets in cells and by grid_editable are not reported. Nothing is reported without a cursor.
// With select_rows it reports only double clicks and Enter.
@(require_results)
grid_activated :: proc() -> (cell: Grid_Pos, ok: bool) {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "grid_activated is not directly inside of grid. Parents:")
		return
	}
	if !g.body_started do grid_start_body(g)
	if g.init.cursor_mode == .None do return
	grid_process_events(g)
	for e in g.activation_keys {
		e.handled = true
		refresh()
	}
	return g.activated.?
}

// Returns what the user did with the selection of rows in this frame. The application remembers which rows are selected.
// Needs select_rows in Grid_Init. Call it in grid after all cells:
//
//     if changes, ok := dvui.grid_selection_changed(); ok {
//         for &p, row in people do p.selected = dvui.grid_selection_apply(changes, row, p.selected)
//     }
//
// It must be called in every frame, otherwise some changes are lost. Clicks and keys used by widgets in cells do not
// change the selection.
@(require_results)
grid_selection_changed :: proc() -> (changes: []Grid_Selection_Change, ok: bool) {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "grid_selection_changed is not directly inside of grid. Parents:")
		return
	}
	if !g.init.select_rows {
		parents_error(g.scroll.outer, "grid_selection_changed needs select_rows in Grid_Init. Parents:")
	}
	if !g.body_started do grid_start_body(g)
	if g.init.cursor_mode == .None do return
	grid_process_events(g)
	return g.selection[:], len(g.selection) > 0
}

// Returns whether the row is selected after the changes.
@(require_results)
grid_selection_apply :: proc(changes: []Grid_Selection_Change, row: int, selected: bool) -> bool {
	selected := selected
	for c in changes {
		inside := row >= c.first && row < c.last
		switch c.kind {
		case .Only:
			selected = inside
		case .Add:
			selected ||= inside
		case .Toggle:
			selected ~= inside
		}
	}
	return selected
}

// Returns the cell under the mouse. Call it in grid after all headers, for example to highlight the whole row.
@(require_results)
grid_hovered :: proc() -> (cell: Grid_Pos, ok: bool) {
	g := grid_around()
	if g == nil {
		parents_error(parent_get(), "grid_hovered is not directly inside of grid. Parents:")
		return
	}
	if !g.body_started do grid_start_body(g)
	for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		if ev.action != .Position || !event_match(&e, g.scroll) do continue
		return grid_pos_at(g, ev.pos)
	}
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
	if c := grid_cell_around(); c != nil && c.row == -1 do col = c.col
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
	if g.events_done {
		parents_error(parent_get(), "Cells must be before grid_activated and grid_selection_changed. Parents:")
	}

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
	return grid_cell_make(g, col, max(0, row), opts, loc, init.selected)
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
	if c.row != -1 && g.init.cursor_mode != .None {
		w := current_window()
		pos := Grid_Pos{c.col, c.row}
		if len(w.tab_stops) > c.first_stop {
			append(&g.stops, Grid_Cell_Stops{pos, c.first_stop, len(w.tab_stops)})
		}
		// Focus could have changed in the cell.
		grid_update_focus(g)
		if slice.contains(g.focus_path, c.id) do g.focused_pos = pos
	}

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

// Text in grid_cell which the user can edit. Returns the new text when the user confirms it, the application should then
// store its copy:
//
//     if dvui.grid_cell(0, row, {key = person.id}) {
//         if name, ok := dvui.grid_editable(person.name); ok do set_name(person, name)
//     }
//
// Editing starts by what would otherwise activate the cell, see grid_activated, and also by F2 and by writing. Enter
// or leaving the cell confirms the text and Escape cancels the changes. Text which is the same as before is not
// returned. The cell is not edited without a cursor in the grid.
//
// The result is valid until the end of the frame. When the application does not store it, the original text returns.
@(require_results)
grid_editable :: proc(
	text: string,
	init: Grid_Edit_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	new_text: string,
	changed: bool,
) #optional_ok {
	Edit :: struct {
		selection: Text_Selection,
		changed:   bool, // By the user.
	}
	defaults := Options {
		name    = "Grid_Editable",
		margin  = Rect{},
		border  = Rect{},
		padding = rect_all(6),
		corners = Corner_Rect{},
		expand  = .Both,
	}
	o := options_override(defaults, options_edited(opts, loc))
	c := grid_cell_around()
	if c == nil || c.row == -1 do parents_error(parent_get(), "grid_editable is not inside of grid_cell. Parents:")
	g := c.grid if c != nil && c.row != -1 else nil
	can_edit := g != nil && g.init.cursor_mode != .None

	id := id_get(o.id_extra, loc)
	edit: Edit
	stored: []u8
	editing := false
	if can_edit {
		editable := Grid_Editable{{c.col, c.row}, id, init}
		// It is used at the end of the grid.
		editable.init.allowed_characters = strings.clone(init.allowed_characters, frame_allocator())
		append(&g.editables, editable)
		edit, editing = data_get(id, "_grid_edit", Edit)
		if editing do stored = data_get_slice(id, "_grid_edit_text", u8)
		if g.state.edit_id == id {
			kind := g.state.edit_kind
			if editing {
				// The user has left the text and returned.
				data_remove(id, "_grid_edit")
				data_remove(id, "_grid_edit_text")
				editing = false
				if edit.changed && string(stored) != text do new_text, changed = string(stored), true
				g.edit_again = kind != .Clear
				events_postpone(0, id)
			} else if kind != .Clear {
				editing = true
				if kind == .Keep do stored = transmute([]u8)text
				edit = {selection = {len(stored), len(stored), .After}}
			}
			if !g.edit_again do g.state.edit_id = 0
			if kind == .Clear do return "", text != ""
		}
	}
	if !editing {
		if !init.multiline {
			label(text, {}, o, loc)
		} else if text_layout({no_events = true}, options_override({background = false}, o), loc) {
			text_add(text)
		}
		return
	}

	// The text entry must not process events after the end of editing.
	finished, canceled := false, false
	for &e in events() {
		ev, is_key := e.kind.(Key_Event)
		if !is_key || e.handled || e.target != id || ev.action == .Up do continue
		is_enter := ev.key == .Enter || ev.key == .Kp_Enter
		if is_enter && init.multiline && ev.mods & COMMAND_MODS != {} do is_enter = false
		if grid_leaves_text(ev, init.multiline) || ev.key == .Page_Up || ev.key == .Page_Down do break
		if ev.key == .F2 && ev.mods == {} do e.handled = true
		if !is_enter && ev.key != .Escape do continue
		e.handled = true
		// The user still holds the key which has started editing.
		if ev.action == .Repeat do continue
		finished, canceled = true, !is_enter
		focus_set(g.scroll.id, &e)
		if is_enter && g.init.cursor_mode == .Cell {
			rows := g.init.rows.? or_else max(g.seen_rows, g.state.rows)
			next := c.row - 1 if ev.mods & {.Left_Shift, .Right_Shift} != {} else c.row + 1
			g.cursor^ = {c.col, clamp(next, 0, max(0, rows - 1))}
			g.state.show_cursor, g.state.backward = true, false
		}
		break
	}

	b := strings.builder_make(0, len(stored) + 64, frame_allocator())
	strings.write_bytes(&b, stored)
	entry := Text_Entry_Init {
		multiline          = init.multiline,
		break_lines        = init.multiline,
		limit              = init.limit,
		allowed_characters = init.allowed_characters,
		selection          = &edit.selection,
	}
	entry_options := Options {
		background = true, // The cursor of the grid has the same color as selected text.
		tab_index  = 0, // The grid would give it focus also after the end of editing.
	}
	if o.min_size_content == nil {
		// The column must not get narrower.
		size := font_text_size(options_font(o), text)
		if max_size, ok := c.options.max_size_content.?; ok do size.w = min(size.w, max_size.w)
		entry_options.min_size_content = Size{max(1, size.w), 0}
	}
	entry_changed, _ := text_entry(&b, entry, options_override(entry_options, o), loc)
	edit.changed ||= entry_changed
	if g.hidden_id == id && focused_id() == id do focus_set(g.scroll.id)
	// The grid scrolls to the cursor itself.
	if focused_id() == g.scroll.id do current_window().scroll_to_focused = false
	if !finished && g.hidden_id != id && focused_id() == id {
		data_set(id, "_grid_edit", edit)
		data_set_slice(id, "_grid_edit_text", b.buf[:])
		g.state.edited_id, g.state.edited = id, {c.col, c.row}
		return
	}
	data_remove(id, "_grid_edit")
	data_remove(id, "_grid_edit_text")
	refresh()
	new_text = strings.to_string(b)
	if canceled || !edit.changed || new_text == text do return "", false
	return new_text, true
}

// Whether the key moves the cursor of the grid out of the text which the user writes in some cell. The next events then
// belong to another cell.
@(private)
grid_leaves_text :: proc(e: Key_Event, multiline: bool) -> bool {
	if e.action == .Up do return false
	if e.key == .Tab do return true
	is_vertical := e.key == .Up || e.key == .Down || e.key == .Page_Up || e.key == .Page_Down
	return !multiline && is_vertical && e.mods <= {.Left_Shift, .Right_Shift}
}

@(private = "file")
grid_cell_around :: proc() -> ^Grid_Cell_Widget {
	for wd := parent_get(); wd != nil && !wd.subwindow; wd = wd.parent {
		if wd.procs == &grid_cell_procs do return container_of(wd, Grid_Cell_Widget, "wd")
	}
	return nil
}

@(private)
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
	if g.init.cursor_mode == .None do return

	w, state, id := current_window(), g.state, g.scroll.id
	if w.focus_group == nil {
		tab_index := g.scroll.outer.options.tab_index
		tab_group_begin(.Focus_Group, g.id, tab_index)
		g.group = new(Focus_Group_Widget, frame_allocator())
		g.group.stop = w.tab_group
		w.focus_group = g.group
		// Tab from the outside goes to the content, which then gives focus to the cell with the cursor.
		data_set(g.id, "_focus_group", Focus_Group_State{entry = id})
	}
	tab_index_set(g.scroll)
	if !mouse_captured(id) do state.pressed = nil
	// The application can use the ID from Options.
	if w.focused == g.id do focus_set(id)
	if w.focused == id && w.scroll_to_focused do state.show_cursor = true
	grid_update_focus(g)
	if g.cursor^ != state.cursor {
		state.show_cursor = true
		state.anchor = nil
		if len(g.focus_path) > 0 do focus_set(id)
		grid_update_focus(g)
	}
	w.scroll_to_focused &&= w.focused != id
}

// Without a grid the cell is not visible.
@(private = "file")
grid_cell_make :: proc(
	g: ^Grid_Widget,
	col, row: int,
	opts: Options,
	loc: runtime.Source_Code_Location,
	selected := false,
) -> ^Grid_Cell_Widget {
	c := new(Grid_Cell_Widget, frame_allocator())
	c.grid, c.col, c.row = g, col, row
	if g != nil {
		if cols, ok := g.init.cols.?; col < 0 || (ok && col >= cols) {
			parents_error(parent_get(), "Column of the cell is outside of grid. Parents:")
			c.grid = nil
		}
	}

	if g != nil && row != -1 do parent_set(g.row)
	opts := opts
	opts.id_extra = col
	o := options_override({name = "Grid_Cell"}, options_edited(opts, loc))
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
	c.wd = widget_init(o, &grid_cell_procs, loc)
	widget_register(c)
	widget_draw_background(c, fade = 0)
	if selected && widget_visible(c) {
		color := theme_selection_color(options_theme(c.options))
		if len(g.focus_path) == 0 || !current_window().active do color = color_opacity(color, 0.5)
		rect_fill(widget_rect_scale(c, .Background).r, {}, color)
	}
	c.first_stop = len(current_window().tab_stops)
	if g != nil && c.grid != nil && row != -1 && len(g.focus_path) > 0 {
		at_cursor := row == g.cursor.row && (col == g.cursor.col || g.init.cursor_mode == .Row)
		if at_cursor {
			g.cursor_made = true
			// Selected rows have the same color, so the cursor is then a border.
			if !g.init.select_rows && current_window().active {
				fade := state_fade(c.id, "_cursor_fade", true, current_window().fade_duration)
				color := color_opacity(theme_selection_color(options_theme(c.options)), fade)
				if widget_visible(c) do rect_fill(widget_rect_scale(c, .Background).r, {}, color)
			}
		}
	}
	parent_set(c)
	return c
}

// Finds out whether focus is in the content of the grid.
@(private = "file")
grid_update_focus :: proc(g: ^Grid_Widget) {
	w := current_window()
	if g.focused == w.focused do return
	g.focused, g.focused_pos, g.focus_path = w.focused, nil, nil
	if !focus_is_inside(g.scroll, w.focused) do return
	path := make([dynamic]Id, frame_allocator())
	for id := w.focused; id != g.scroll.id; id = w.ids.states[id].key.parent do append(&path, id)
	append(&path, g.scroll.id)
	g.focus_path = path[:]
}

// Processes events which were not used by widgets in cells.
@(private = "file")
grid_process_events :: proc(g: ^Grid_Widget) {
	if g.events_done do return
	g.events_done = true
	w, s, state, cursor := current_window(), g.scroll, g.state, g.cursor
	by_cell := g.init.cursor_mode == .Cell
	cols, rows := g.init.cols.? or_else g.seen_cols, g.init.rows.? or_else g.seen_rows

	// Moves focus from the content to a widget in the cell with the cursor.
	focus_cell :: proc(g: ^Grid_Widget, after: ^Event = nil) {
		w := current_window()
		if g.init.cursor_mode != .Cell || w.focused != g.scroll.id do return
		next := grid_find_stop(g, -1, .Backward if g.state.backward else .Forward)
		if next == -1 do return
		focus_set(w.tab_stops[next].id, after)
		// The user could have scrolled away from the cursor.
		w.scroll_to_focused = false
	}
	move :: proc(g: ^Grid_Widget, pos: Grid_Pos, after: ^Event, backward := false) {
		g.cursor^ = pos
		g.state.show_cursor, g.state.backward = true, backward
		focus_set(g.scroll.id, after)
		current_window().scroll_to_focused = false
		focus_cell(g, after)
		refresh()
	}
	// From is where the cursor was before.
	select_row :: proc(g: ^Grid_Widget, row, from: int, extend, command: bool) {
		change := Grid_Selection_Change{.Toggle if command else .Only, row, row + 1}
		if extend {
			anchor := min(g.state.anchor.? or_else from, (g.init.rows.? or_else g.seen_rows) - 1)
			g.state.anchor = anchor
			change = {.Add if command else .Only, min(anchor, row), max(anchor, row) + 1}
		} else {
			g.state.anchor = row
		}
		append(&g.selection, change)
		refresh()
	}
	is_made :: proc(g: ^Grid_Widget, pos: Grid_Pos) -> (made: bool) {
		if pos.col >= len(g.columns) || !g.columns[pos.col].has_cell do return false
		for m in g.made_rows do made ||= m.row == pos.row
		return
	}
	// Returns nil when nothing in the cell can be edited.
	find_editable :: proc(g: ^Grid_Widget, pos: Grid_Pos) -> ^Grid_Editable {
		for &editable in g.editables do if editable.pos == pos do return &editable
		return nil
	}
	// The cell does it in the next frame and it gets also next events from the keyboard.
	edit_cell :: proc(g: ^Grid_Widget, editable: ^Grid_Editable, kind: Grid_Edit_Kind, e: ^Event) {
		g.state.edit_id, g.state.edit_kind = editable.id, kind
		e.handled = kind != .Replace
		if kind != .Clear {
			focus_set(editable.id, e)
			current_window().scroll_to_focused = false
			g.state.show_cursor = true
			e.target = editable.id
		}
		events_postpone(e.index, e.target)
	}

	if !g.edit_again do state.edit_id = 0 // The cell was not made.
	grid_update_focus(g)
	SHIFT :: Mods{.Left_Shift, .Right_Shift}
	CONTROL :: Mods{.Left_Control, .Right_Control}
	if pos, has_pos := g.focused_pos.?; has_pos {
		if pos != cursor^ do refresh()
		cursor^ = pos
	} else if state.focused != 0 && state.focused == w.focused {
		// The widget with focus has disappeared. For example it was scrolled away or its row was removed.
		focus_set(s.id)
		w.scroll_to_focused = false
	}

	// Headers are outside of the content.
	content_clip := clip_get()
	clip_set(s.previous_clip)
	leaving, waiting := false, false
	for &e in events() {
		// Whether the event could edit the cell with the cursor.
		can_edit := !e.handled && cols > 0 && rows > 0
		#partial switch ev in e.kind {
		case Text_Event:
			can_edit &&= by_cell && e.target == s.id
		case Key_Event:
			can_edit &&= ev.action == .Down && ev.mods == {}
			#partial switch ev.key {
			case .F2:
				can_edit &&= focus_is_inside(s, e.target)
			case .Enter, .Kp_Enter, .Backspace, .Delete:
				can_edit &&= by_cell && e.target == s.id
			case:
				can_edit = false
			}
		case:
			can_edit = false
		}
		if can_edit {
			pos := Grid_Pos{clamp(cursor.col, 0, cols - 1), clamp(cursor.row, 0, rows - 1)}
			has_editables := len(g.editables) > 0 || state.writable_id != 0
			if has_editables && !is_made(g, pos) && (state.waiting_for != pos || g.hidden_id != 0) {
				// Scroll to the cell and then find out whether it can be edited.
				state.waiting_for = pos
				state.show_cursor = true
				waiting = true
				events_postpone(e.index, e.target)
				continue
			}
			editable := find_editable(g, pos)
			if editable == nil && !by_cell {
				for &other in g.editables {
					if other.pos.row == pos.row && (editable == nil || other.pos.col < editable.pos.col) do editable = &other
				}
			}
			if editable != nil {
				kind := Grid_Edit_Kind.Keep
				#partial switch ev in e.kind {
				case Text_Event:
					allowed := editable.init.allowed_characters
					// The space bar has another meaning.
					if (ev.composing && ev.text == "") || ev.text == " " ||
					   (!ev.composing && allowed != "" && !strings.contains_any(ev.text, allowed)) {
						e.handled = true
						continue
					}
					kind = .Replace
				case Key_Event:
					if ev.key == .Backspace || ev.key == .Delete do kind = .Clear
				}
				edit_cell(g, editable, kind, &e)
				continue
			}
		}

		#partial switch ev in e.kind {
		case Mouse_Event:
			if !event_match(&e, s.id, s.event_rect) do continue
			touch := button_is_touch(ev.button)
			extend, command := ev.mods & SHIFT != {}, ev.mods & COMMAND_MODS != {}
			#partial switch ev.action {
			case .Focus:
				e.handled = true
				// A finger can start scrolling, so wait until it is released.
				if touch do break
				focus_set(s.id, &e)
				w.scroll_to_focused = false
			case .Press:
				if !button_is_primary(ev.button) do break
				e.handled = true
				mouse_capture(s, &e)
				pos, is_cell := grid_pos_at(g, ev.pos)
				state.pressed, state.double_click = nil, false
				if clicked, ok := state.clicked.?; ok && clicked.row < rows && !extend && !command {
					state.double_click = mouse_press_repeated(ev, state.click_pos, state.click_time)
					// The first click can scroll, so there can be another row under the mouse.
					if state.double_click do pos, is_cell = clicked, true
				}
				state.clicked = nil
				if !is_cell {
					// The empty space next to cells.
					inside := rect_contains(widget_rect_scale(s, .Content).r, ev.pos)
					if g.init.select_rows && inside && !touch && !extend && !command {
						append(&g.selection, Grid_Selection_Change{kind = .Only})
						state.anchor = nil
						refresh()
					}
					break
				}
				state.pressed = pos
				if g.init.select_rows && !touch do select_row(g, pos.row, cursor.row, extend, command)
				if !touch && pos != cursor^ {
					cursor^ = pos
					state.backward = false
					refresh()
				}
			case .Motion:
				// The result is remembered for the release. The area scrolls after it.
				if e.target == s.id do _ = mouse_dragged(&e)
			case .Release:
				if e.target != s.id || !button_is_primary(ev.button) do break
				e.handled = true
				pressed := state.pressed
				state.pressed = nil
				dragged := (touch || state.double_click) && mouse_dragged(&e)
				mouse_release(&e)
				pos, is_cell := grid_pos_at(g, ev.pos)
				if state.double_click do pos, is_cell = pressed.?
				if !is_cell || pressed != pos || dragged do break
				if g.init.select_rows && touch do select_row(g, pos.row, cursor.row, extend, command)
				move(g, pos, &e)
				if !g.init.select_rows || state.double_click {
					if editable := find_editable(g, pos); editable != nil do edit_cell(g, editable, .Keep, &e)
					else do g.activated = pos
				} else if !extend && !command {
					state.clicked, state.click_pos, state.click_time = pos, ev.pos, w.frame_time
				}
			}
		case Key_Event:
			if e.handled || ev.action == .Up || !focus_is_inside(s, e.target) || cols <= 0 || rows <= 0 do continue
			pos := Grid_Pos{clamp(cursor.col, 0, cols - 1), clamp(cursor.row, 0, rows - 1)}
			to := pos
			plain := ev.mods <= SHIFT
			extend := ev.mods & SHIFT != {}
			direction, is_arrow := arrow_direction(ev)
			// Moves only the cursor, so the user can then change the selection by the space bar.
			only_cursor := false
			if g.init.select_rows && ev.mods & CONTROL != {} {
				without_control := ev
				without_control.mods -= CONTROL
				direction, is_arrow = arrow_direction(without_control)
				is_arrow &&= direction.y != 0
				only_cursor = is_arrow
			}
			// Moving in the row does not change the selection.
			selects := g.init.select_rows
			next, previous := keybind_match(ev, .Next_Widget), keybind_match(ev, .Prev_Widget)
			switch {
			case is_arrow && (by_cell || direction.y != 0):
				to.col += int(direction.x)
				to.row += int(direction.y)
				selects &&= direction.y != 0
			case plain && ev.key == .Page_Up:
				to.row = min(pos.row - 1, grid_row_at(g, max(0, grid_row_y(g, pos.row) - f64(s.info.viewport_size.h))))
			case plain && ev.key == .Page_Down:
				to.row = max(pos.row + 1, grid_row_at(g, grid_row_y(g, pos.row) + f64(s.info.viewport_size.h)))
			case keybind_match(ev, .Text_Start) || (!by_cell && plain && ev.key == .Home):
				to = {0 if by_cell else pos.col, 0}
			case keybind_match(ev, .Text_End) || (!by_cell && plain && ev.key == .End):
				to = {cols - 1 if by_cell else pos.col, rows - 1}
			case by_cell && keybind_match(ev, .Line_Start):
				to.col = 0
				selects = false
			case by_cell && keybind_match(ev, .Line_End):
				to.col = cols - 1
				selects = false
			case ev.key == .Tab && ev.mods & {.Left_Control, .Right_Control} != {}:
				// The only way out of a large grid by the keyboard.
				e.handled = true
				focus_set(s.id, &e)
				if ev.mods & {.Left_Shift, .Right_Shift} == {} do focus_next(&e)
				else do focus_prev(&e)
				leaving = true
				continue
			case next || previous:
				// Tab goes first through widgets in the cell or row.
				from := tab_stop_index(w.tab_stops[:], w.focused) if w.focused != s.id else -1
				stop := -1
				if next || from != -1 do stop = grid_find_stop(g, from, .Forward if next else .Backward)
				if stop != -1 {
					e.handled = true
					focus_set(w.tab_stops[stop].id, &e)
					continue
				}
				index := pos.row * cols + pos.col + (1 if next else -1)
				if by_cell && index >= 0 && index < rows * cols {
					e.handled = true
					move(g, {index % cols, index / cols}, &e, previous)
				} else if by_cell || next || w.focused == s.id {
					// The window moves focus out of the grid.
					focus_set(s.id, &e)
					leaving = true
				} else {
					e.handled = true
					focus_set(s.id, &e)
				}
				continue
			case selects && ev.action == .Down && keybind_match(ev, .Select_All):
				e.handled = true
				append(&g.selection, Grid_Selection_Change{.Only, 0, rows})
				refresh()
				continue
			case selects && e.target == s.id && ev.key == .Space && ev.mods <= SHIFT + CONTROL:
				e.handled = true
				if ev.action == .Down do select_row(g, pos.row, pos.row, extend, !extend)
				continue
			case e.target == s.id && by_cell && !key_is_shortcut(ev) && find_editable(g, pos) != nil:
				// The key can write something, so shortcuts of the application must not react to it.
				e.handled = true
				continue
			case e.target == s.id && ev.action == .Down && keybind_match(ev, .Activate):
				g.activated = pos
				append(&g.activation_keys, &e)
				continue
			case:
				continue
			}
			e.handled = true
			to = {clamp(to.col, 0, cols - 1), clamp(to.row, 0, rows - 1)}
			if selects && (extend || !only_cursor) do select_row(g, to.row, pos.row, extend, only_cursor)
			if to != cursor^ {
				move(g, to, &e)
			} else {
				state.show_cursor = true
				// The widget has left also the next events, because focus could have moved.
				if e.target != s.id do events_postpone(e.index + 1, e.target)
			}
		}
	}
	clip_set(content_clip)

	cursor^ = {clamp(cursor.col, 0, max(0, cols - 1)), clamp(cursor.row, 0, max(0, rows - 1))}
	if !leaving do focus_cell(g)
	state.cursor = cursor^
	state.focused = w.focused if w.focused != s.id && focus_is_inside(s, w.focused) else 0
	if !waiting do state.waiting_for = nil

	if len(g.focus_path) > 0 && cursor.col < len(g.columns) && cursor.row < rows {
		r := Rect{0, f32(grid_row_y(g, cursor.row) - g.offset.y), grid_cols_width(g), grid_row_height(g, cursor.row)}
		if by_cell do r.x, r.w = g.columns[cursor.col].x, g.columns[cursor.col].shown
		rs := screen_rect_scale(s, r)
		if by_cell {
			if editable := find_editable(g, cursor^); editable != nil {
				state.writable_id, state.writable = editable.id, editable.init
				state.writable.allowed_characters = ""
			} else if is_made(g, cursor^) {
				state.writable_id = 0
			}
			// Writing starts editing. After a touch it would only show a keyboard on the screen.
			wanted := (w.focused == s.id && !button_is_touch(w.last_pointer)) || state.edit_id != 0
			if state.writable_id != 0 && wanted {
				unit := 1 / w.natural_scale
				area := Rect_Natural{rs.r.x * unit, rs.r.y * unit, rs.r.w * unit, rs.r.h * unit}
				text_input_request({id = state.writable_id, cursor = area, multiline = state.writable.multiline})
			}
		}
		if !w.active do return
		if g.init.select_rows {
			rect_stroke(rect_inset_all(rs.r, rs.s), {}, focus_color(s), 2 * rs.s)
		} else if by_cell && !g.cursor_made {
			// The application did not make this cell, so nothing else would show the cursor.
			rect_fill(rs.r, {}, theme_selection_color(options_theme(s.options)))
		}
	}
}

// Finds the next widget for Tab in the cell or row with the cursor. From is -1 or an index in tab_stops of Window as
// well as the result.
@(private = "file")
grid_find_stop :: proc(g: ^Grid_Widget, from: int, direction: Tab_Direction) -> int {
	w := current_window()
	stops := w.tab_stops[:]
	focus_group := w.focus_group.stop if w.focus_group != nil else -1
	best := -1
	for cell in g.stops {
		if cell.pos.row != g.cursor.row || (g.init.cursor_mode == .Cell && cell.pos.col != g.cursor.col) do continue
		for i in cell.first ..< cell.end {
			stop := stops[i]
			if stop.kind != .Widget || stop.subwindow != w.current_subwindow.id do continue
			if stop.focus_group != focus_group do continue
			if from != -1 && !tab_stop_is_after(stops, from, i, direction) do continue
			if best != -1 && !tab_stop_is_after(stops, i, best, direction) do continue
			best = i
		}
	}
	return best
}

@(private = "file")
grid_pos_at :: proc(g: ^Grid_Widget, p: Point_Physical) -> (pos: Grid_Pos, ok: bool) {
	rs := widget_rect_scale(g.scroll, .Content)
	if !rect_contains(rs.r, p) do return
	inside := (p - rect_top_left(rs.r)) / rs.s
	x, y := g.offset.x + f64(inside.x), g.offset.y + f64(inside.y)
	if x < 0 || y < 0 || x >= f64(grid_cols_width(g)) do return
	pos = {grid_col_at(g, f32(x)), grid_row_at(g, y)}
	return pos, pos.row < (g.init.rows.? or_else max(g.seen_rows, g.state.rows))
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
