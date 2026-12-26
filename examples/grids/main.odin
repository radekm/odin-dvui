package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:                    dvui.Window,
	cars:                      [dynamic]Car,
	sort:                      dvui.Grid_Sort,
	shrink:                    bool,
	cursor:                    dvui.Grid_Pos,
	cursor_mode:               dvui.Grid_Cursor_Mode,
	select_rows:               bool,
	activated:                 Maybe(dvui.Grid_Pos),
	cells:                     dvui.Scroll_Info,
	horizontal_lines, banding: bool,
	vertical_lines:            bool,
	padding:                   f32,
	made:                      int, // Cells in the previous frame.
}

Car :: struct {
	id:          int,
	selected:    bool,
	make, model: string, // Allocated as well as the description, because the user can change them.
	year:        int,
	description: string,
}

Car_Column :: enum {
	Selected,
	Make,
	Model,
	Year,
	Description,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Grids", size = {1200, 560}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		horizontal_lines = true,
		vertical_lines   = true,
		cursor_mode      = .Row,
		select_rows      = true,
	}
	defer {
		for car in state.cars {
			delete(car.make)
			delete(car.model)
			delete(car.description)
		}
		delete(state.cars)
	}
	append(
		&state.cars,
		Car{1, false, "Škoda", "Octavia", 2019, "Fits a bicycle, a dog and a wardrobe, but not all at once."},
		Car{2, false, "Tatra", "603", 1967, "The engine is in the back and so is the noise."},
		Car{3, false, "Honda", "Civic", 2022, "Almost new."},
		Car{4, false, "Fiat", "Panda", 2008, "Small outside, larger inside, slow everywhere."},
		Car{5, false, "Volvo", "240", 1989, "Designed with a ruler and nothing else. It will outlive its next owner too."},
		Car{6, false, "Subaru", "Outback", 2017, "Always ready for a camping trip."},
		Car{7, false, "Citroën", "2CV", 1978, "Has a roof which can be rolled up."},
		Car{8, false, "Ford", "Transit", 2014, "Moved eleven households and one piano."},
		Car{9, false, "Mazda", "MX-5", 1996, "Two seats, no worries."},
	)
	for &car in state.cars {
		car.make = strings.clone(car.make)
		car.model = strings.clone(car.model)
		car.description = strings.clone(car.description)
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&state.window) {
			frame(&state)
			wait = dvui.window_end(&state.window)
		}

		free_all(context.temp_allocator)

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &state.window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(6),
	}
	if dvui.box({dir = .Horizontal, equal_space = true}, page) {
		if dvui.group_box("Sorted by clicking on headers", {expand = .Both}) do cars(state)
		if dvui.group_box("Million rows and 200 columns", {expand = .Both}) do many_cells(state)
	}
}

cars :: proc(state: ^State) {
	line := dvui.Options {
		border = dvui.Rect{0, 0, 0, 1},
	}
	header := line
	header.style = .Control // The same as buttons in other headers.
	header.border = dvui.Rect{0, 0, 1, 1} // Shows where the user can drag.
	if dvui.box({dir = .Horizontal}) {
		dvui.checkbox(&state.shrink, "Shrink columns which do not fit")
		dvui.checkbox(&state.select_rows, "Select rows")
	}
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Cursor:", opts = {gravity_y = 0.5})
		if dvui.radio_group({dir = .Horizontal}) {
			for mode in dvui.Grid_Cursor_Mode {
				name := fmt.enum_value_to_string(mode) or_else ""
				chosen := dvui.radio(state.cursor_mode == mode, name, opts = {id_extra = int(mode)})
				if chosen do state.cursor_mode = mode
			}
		}
	}
	cursor_car := state.cars[state.cursor.row]
	dvui.labelf("Cursor is at %v %v, column %v", cursor_car.make, cursor_car.model, Car_Column(state.cursor.col))
	if cell, ok := state.activated.?; ok {
		dvui.labelf("Activated the last time: row %v, column %v", cell.row, Car_Column(cell.col))
	} else {
		dvui.label("Nothing has been activated yet")
	}
	dvui.labelf("%v on a text or press F2 to edit it", "Double click" if state.select_rows else "Click")
	selected := 0
	for car in state.cars do if car.selected do selected += 1
	dvui.labelf("Selected cars: %v", selected)
	init := dvui.Grid_Init {
		cols        = len(Car_Column),
		rows        = len(state.cars),
		shrink      = state.shrink,
		cursor      = &state.cursor,
		cursor_mode = state.cursor_mode,
		select_rows = state.select_rows,
	}
	if dvui.grid(init, {expand = .Both}) {
		if dvui.grid_header(int(Car_Column.Selected), {fixed = true}, header) {
			all := true
			for car in state.cars do all &&= car.selected
			if dvui.checkbox(&all) do for &car in state.cars do car.selected = all
		}
		for column in Car_Column.Make ..= Car_Column.Description {
			o := header
			// The description gets the remaining width.
			if column == .Description do o.expand = .Horizontal
			if dvui.grid_header(int(column), opts = o) {
				if dvui.grid_sort_button(fmt.enum_value_to_string(column) or_else "", &state.sort) {
					context.user_ptr = &state.sort
					slice.stable_sort_by(state.cars[:], proc(a, b: Car) -> bool {
						sort := (^dvui.Grid_Sort)(context.user_ptr)
						a, b := a, b
						if sort.descending do a, b = b, a
						switch Car_Column(sort.col.? or_else 0) {
						case .Selected, .Make:
							return a.make < b.make
						case .Model:
							return a.model < b.model
						case .Year:
							return a.year < b.year
						case .Description:
							return a.description < b.description
						}
						return false
					})
				}
			}
		}

		first, last := dvui.grid_rows()
		hovered, is_hovered := dvui.grid_hovered()
		for row in first ..< last {
			car := &state.cars[row]
			line := line
			if state.cursor_mode == .Row && is_hovered && row == hovered.row {
				line.background = true
				line.color_fill = dvui.theme_color(&state.window.theme, .Window, .Fill)
			}
			// The checkbox keeps keyboard focus when its car moves.
			init := dvui.Grid_Cell_Init{key = car.id, selected = car.selected}
			if dvui.grid_cell(int(Car_Column.Selected), row, init, line) do dvui.checkbox(&car.selected)
			edit :: proc(text: ^string, init: dvui.Grid_Edit_Init = {}) {
				new_text, changed := dvui.grid_editable(text^, init)
				if !changed do return
				delete(text^)
				text^ = strings.clone(new_text)
			}
			if dvui.grid_cell(int(Car_Column.Make), row, init, line) do edit(&car.make)
			if dvui.grid_cell(int(Car_Column.Model), row, init, line) do edit(&car.model)
			if dvui.grid_cell(int(Car_Column.Year), row, init, line) {
				year, changed := dvui.grid_editable(fmt.tprint(car.year), {limit = 4, allowed_characters = "0123456789"})
				// An empty text is ignored, so the previous year returns.
				if changed do car.year = strconv.parse_int(year, 10) or_else car.year
			}
			description := line
			description.max_size_content = dvui.Size{220, dvui.UNLIMITED}
			if dvui.grid_cell(int(Car_Column.Description), row, init, description) {
				edit(&car.description, {multiline = true})
			}
		}
		if cell, ok := dvui.grid_activated(); ok do state.activated = cell
		if state.select_rows {
			if changes, ok := dvui.grid_selection_changed(); ok {
				for &car, row in state.cars do car.selected = dvui.grid_selection_apply(changes, row, car.selected)
			}
		}
	}
}

many_cells :: proc(state: ^State) {
	COLS :: 200
	ROWS :: 1_000_000
	info := &state.cells
	auto_size: Maybe(dvui.Grid_Auto_Size)
	if dvui.box({dir = .Horizontal}) {
		dvui.checkbox(&state.horizontal_lines, "Horizontal lines")
		dvui.checkbox(&state.vertical_lines, "Vertical lines")
		dvui.checkbox(&state.banding, "Banding")
	}
	if dvui.box({dir = .Horizontal}) {
		if dvui.slider_entry(&state.padding, "Padding: %.0f", {min = 0, max = 20, interval = 1}) do auto_size = .Both
		if dvui.button("Auto size") do auto_size = .Both
		if dvui.button("To the end") do dvui.scroll_to(info, max(f64))
	}
	dvui.labelf("Cells made in the previous frame: %v", state.made)

	state.made = 0
	if dvui.grid({cols = COLS, rows = ROWS, info = info}, {expand = .Both}) {
		if which, ok := auto_size.?; ok do dvui.grid_auto_size(which)
		first_col, last_col := dvui.grid_cols()
		for col in first_col ..< last_col {
			if dvui.grid_header(col, opts = {border = dvui.Rect{0, 0, 1, 1}, style = .Window}) {
				dvui.labelf("Column %v", col, opts = {gravity_x = 0.5})
			}
		}
		first_row, last_row := dvui.grid_rows()
		for row in first_row ..< last_row {
			o := dvui.Options {
				border  = dvui.Rect{0, 0, 1 if state.vertical_lines else 0, 1 if state.horizontal_lines else 0},
				padding = dvui.rect_all(state.padding),
			}
			if state.banding && row % 2 == 1 {
				o.background = true
				o.color_fill = dvui.theme_color(&state.window.theme, .Window, .Fill)
			}
			for col in first_col ..< last_col {
				if dvui.grid_cell(col, row, opts = o) {
					if col == 0 do dvui.labelf("Row %v", row)
					else do dvui.labelf("%v", col * row, opts = {gravity_x = 1})
				}
				state.made += 1
			}
		}
	}
}
