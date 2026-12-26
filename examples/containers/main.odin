package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:slice"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Containers", size = {560, 640}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame()
			wait = dvui.window_end(&window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc() {
	if dvui.scroll_area({}, {expand = .Both, padding = dvui.rect_all(10)}) {
		heading := dvui.Options{expand = .Horizontal}
		if dvui.expander("Flexbox", {default_expanded = true}, heading) do flexboxes()
		if dvui.expander("Grid layout", {default_expanded = true}, heading) do form()
		if dvui.expander("Overlay", {default_expanded = true}, heading) do overlays()
		if dvui.expander("Scale", {default_expanded = true}, heading) do scaled()
		if dvui.expander("Paned", {default_expanded = true}, heading) do panes()
		if dvui.expander("Tabs", {default_expanded = true}, heading) do tab_pages()
		if dvui.expander("Reorder", {default_expanded = true}, heading) do reorder_list()
		if dvui.expander("Reorder between lists", {default_expanded = true}, heading) do reorder_board()
		if dvui.expander("Drag and drop", {default_expanded = true}, heading) do drag_and_drop()
		if dvui.expander("Tree", {default_expanded = true}, heading) do trees()
		if dvui.expander("Virtual parent", opts = heading) do virtual_parents()
		_ = dvui.expander("Disabled expander", {disabled = true}, heading)
	}
}

flexboxes :: proc() {
	WORDS :: "Children are placed next to each other and continue in a new row"
	@(static) justify: dvui.Flexbox_Justify
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Rows are in the", opts = {gravity_y = 0.5})
		dvui.dropdown_enum(&justify)
	}
	if dvui.flexbox({justify_content = justify}, {expand = .Horizontal}) {
		for word, i in strings.fields(WORDS, dvui.frame_allocator()) do dvui.button(word, opts = {id_extra = i})
	}

	dvui.label("Cells with a common border and a different color in each row and column:")
	border := dvui.rect_all(1)
	flexbox := dvui.flexbox_begin({justify, {1, 1}}, {expand = .Horizontal})
	defer dvui.flexbox_end(flexbox)
	for i in 0 ..< 16 {
		// The position is known after the cell starts.
		if dvui.box({}, {id_extra = i, border = border}) {
			style := dvui.Style.Content if (flexbox.row + flexbox.col) % 2 == 0 else .Control
			cell := dvui.Options {
				background       = true,
				style            = style,
				min_size_content = dvui.Size{60, 0},
			}
			dvui.labelf("%v\n(%v, %v)", i, flexbox.row, flexbox.col, init = {align = {0.5, 0.5}}, opts = cell)
		}
	}
}

form :: proc() {
	Animal :: enum {
		Cat,
		Dog,
		Axolotl,
	}
	@(static) name, comments: strings.Builder
	@(static) animal: Animal
	@(static) age: int
	@(static) subscribe: bool
	theme := &dvui.current_window().theme
	title := dvui.Options{gravity_y = 0.5}
	section := dvui.Options{font = theme.font_heading}
	field := dvui.Options{expand = .Horizontal}
	if dvui.grid_layout({cols = 4}, {expand = .Horizontal}) {
		dvui.grid_layout_span()
		dvui.label("About you", opts = section)

		dvui.label("Name", opts = title)
		dvui.text_entry(&name, opts = field)
		dvui.label("Age", opts = title)
		dvui.text_entry_number(&age, {min = 0, max = 150}, {min_size_content = dvui.Size{40, 0}})

		dvui.label("Favorite animal", opts = title)
		dvui.dropdown_enum(&animal, opts = field)
		dvui.grid_layout_span()
		dvui.checkbox(&subscribe, "Send me its photos", opts = title)

		dvui.grid_layout_span()
		dvui.label("About the program", opts = section)

		dvui.label("Comments")
		dvui.grid_layout_span()
		dvui.text_entry(&comments, {multiline = true}, {expand = .Horizontal, min_size_content = dvui.Size{0, 60}})

		dvui.spacer() // Empty cell.
		dvui.grid_layout_span()
		if dvui.button("Clear") {
			strings.builder_reset(&name)
			strings.builder_reset(&comments)
			animal, age, subscribe = nil, 0, false
		}
	}
}

overlays :: proc() {
	if dvui.overlay({min_size_content = dvui.Size{240, 110}, background = true, border = dvui.rect_all(1)}) {
		dvui.label("Top left")
		dvui.label("Bottom right", opts = {gravity_x = 1, gravity_y = 1})
		large := dvui.Options {
			gravity_x  = 0.4,
			gravity_y  = 0.4,
			padding    = dvui.rect_all(20),
			background = true,
			style      = .Highlight,
		}
		dvui.label("Under", opts = large)
		dvui.button("Over", opts = {gravity_x = 0.65, gravity_y = 0.7})
	}
}

scaled :: proc() {
	@(static) factor: f32 = 1.5
	@(static) checked: bool
	@(static) value: f32 = 0.5
	@(static) expand: dvui.Expand
	dvui.slider_entry(&factor, "Factor: %.2f", {min = 0.2, max = 4}, {min_size_content = dvui.Size{200, 0}})
	if dvui.scale(factor) {
		if dvui.box({dir = .Horizontal}, {background = true, border = dvui.rect_all(1), padding = dvui.rect_all(4)}) {
			dvui.checkbox(&checked, "Checkbox", opts = {gravity_y = 0.5})
			dvui.slider(&value, opts = {gravity_y = 0.5, min_size_content = dvui.Size{80, 16}})
			dvui.dropdown_enum(&expand, opts = {gravity_y = 0.5})
		}
	}
}

panes :: proc() {
	@(static) collapsed_size: f32 = 400
	@(static) pane: dvui.Pane
	@(static) chosen := 0
	border := dvui.Options{background = true, border = dvui.rect_all(1)}
	size := dvui.Options {
		expand           = .Horizontal,
		min_size_content = dvui.Size{0, 130},
		max_size_content = dvui.Size{dvui.UNLIMITED, 130},
	}

	dvui.label("The handle between panes is shown under the mouse. Drag it, or make the window narrower.")
	slider := dvui.Options{expand = .Horizontal}
	dvui.slider_entry(&collapsed_size, "Collapse under %.0f", {min = 0, max = 800, interval = 10}, slider)
	if dvui.paned({collapsed_size = collapsed_size, pane = &pane, default_ratio = 0.3, handle_margin = 4}, size) {
		if dvui.paned_first(border) {
			if dvui.scroll_area({}, {expand = .Both}) {
				for i in 0 ..< 10 {
					text := fmt.aprintf("Item %v", i + 1, allocator = dvui.frame_allocator())
					if !dvui.label_click(text, opts = {id_extra = i}) do continue
					chosen = i
					pane = .Second
				}
			}
		}
		if dvui.paned_second(border) {
			if dvui.paned_collapsed() && dvui.button("Back") do pane = .First
			dvui.labelf("Details of item %v", chosen + 1)
		}
	}

	size.min_size_content, size.max_size_content = dvui.Size{0, 180}, nil
	dvui.label("The first pane has the size of its content:")
	if dvui.paned({vertical = true, handle_show_distance = 60, autofit = dvui.Paned_Autofit{max_ratio = 0.8}}, size) {
		if dvui.paned_first(border) {
			dvui.label("First line\nSecond line")
			if dvui.button("Hide") do dvui.paned_animate_ratio(0)
		}
		if dvui.paned_second(border) {
			dvui.label("The handle appears when the mouse is near.")
			if dvui.button("Fit the first pane") do dvui.paned_autofit()
		}
	}
}

tab_pages :: proc() {
	@(static) vertical: bool
	@(static) numbers: [dynamic]int
	@(static) next_number := 1
	@(static) active := 0 // Zero is the first tab, which cannot be closed.
	for next_number <= 4 {
		append(&numbers, next_number)
		next_number += 1
	}
	if dvui.box({dir = .Horizontal}) {
		dvui.checkbox(&vertical, "Vertical", opts = {gravity_y = 0.5})
		if dvui.button("Add tab") {
			append(&numbers, next_number)
			active = next_number
			next_number += 1
		}
	}

	// Vertical tabs are next to the content.
	size := dvui.Options {
		expand           = .Horizontal,
		min_size_content = dvui.Size{0, 150},
		max_size_content = dvui.Size{dvui.UNLIMITED, 150},
	}
	if dvui.box({dir = .Horizontal if vertical else .Vertical}, size) {
		if dvui.tabs({vertical = vertical}, {expand = .Vertical if vertical else .Horizontal}) {
			// Children of a tab are next to each other.
			home := dvui.tab_begin(active == 0)
			color := dvui.current_window().theme.focus
			dot := dvui.Options {
				background       = true,
				color_fill       = color,
				corners          = dvui.corner_rect_all(5, .Round),
				margin           = dvui.Rect{0, 0, 6, 0},
				min_size_content = dvui.Size{10, 10},
				gravity_y        = 0.5,
			}
			dvui.spacer(dot)
			dvui.label("Home", opts = home.content_options)
			if dvui.tab_end(home) do active = 0
			_ = dvui.tab(false, "Disabled", {disabled = true})

			closed := -1
			for number, i in numbers {
				text := fmt.aprintf("Tab %v", number, allocator = dvui.frame_allocator())
				open := true
				if dvui.tab(active == number, text, {open = &open}, {id_extra = number}) do active = number
				if !open do closed = i
			}
			if closed != -1 {
				was_active := numbers[closed] == active
				ordered_remove(&numbers, closed)
				if was_active do active = numbers[min(closed, len(numbers) - 1)] if len(numbers) > 0 else 0
			}
		}
		page := dvui.Options {
			expand     = .Both,
			background = true,
			style      = .Window,
			border     = dvui.Rect{0, 1, 1, 1} if vertical else dvui.Rect{1, 0, 1, 1},
			padding    = dvui.rect_all(6),
		}
		if dvui.box({}, page) {
			if active == 0 {
				dvui.label("Close other tabs by the cross, the middle button of the mouse or the Delete key.")
			} else {
				dvui.labelf("Content of tab %v", active)
			}
		}
	}
}

reorder_list :: proc() {
	Layout :: enum {
		Vertical,
		Horizontal,
		Flexbox,
	}
	Item :: struct {
		number:  int,
		name:    string,
		checked: bool,
	}
	@(static) layout: Layout
	@(static) items := [?]Item {
		{1, "One", false},
		{2, "Two", false},
		{3, "Three", false},
		{4, "Number four", false},
		{5, "Five", false},
		{6, "Six", false},
	}
	item_widgets :: proc(item: ^Item) {
		opts := dvui.Options {
			id_extra   = item.number,
			expand     = .Horizontal if layout == .Vertical else .None,
			margin     = dvui.rect_all(2),
			border     = dvui.rect_all(1),
			corners    = dvui.CORNER_RECT_DEFAULT,
			background = true,
			style      = .Window,
		}
		if dvui.reorder_item({dir = .Horizontal}, opts) {
			dvui.reorder_handle()
			dvui.checkbox(&item.checked, item.name, opts = {gravity_y = 0.5})
		}
	}

	if dvui.box({dir = .Horizontal}) {
		dvui.label("Drag the lines to move items in the layout", opts = {gravity_y = 0.5})
		dvui.dropdown_enum(&layout)
	}
	move: dvui.Reorder_Move
	border := dvui.Options {
		expand     = .None if layout == .Vertical else .Horizontal,
		background = true,
		border     = dvui.rect_all(1),
		padding    = dvui.rect_all(4),
	}
	switch layout {
	case .Vertical:
		border.min_size_content = dvui.Size{200, 0}
		if dvui.reorder(&move, border) do for &item in items do item_widgets(&item)
	case .Horizontal:
		if dvui.reorder(&move, border) {
			if dvui.scroll_area({horizontal = .Auto}, {expand = .Horizontal}) {
				if dvui.box({dir = .Horizontal}) do for &item in items do item_widgets(&item)
			}
		}
	case .Flexbox:
		if dvui.reorder(&move, border) {
			if dvui.flexbox({justify_content = .Start}, {expand = .Horizontal}) {
				for &item in items do item_widgets(&item)
			}
		}
	}
	dvui.reorder_slice(items[:], move)
}

reorder_board :: proc() {
	Card :: struct {
		number: int,
		name:   string,
	}
	Column :: struct {
		name:  string,
		cards: [dynamic]Card,
	}
	@(static) columns := [?]Column{{name = "To do"}, {name = "In progress"}, {name = "Done"}}
	@(static) filled: bool
	if !filled {
		filled = true
		append(&columns[0].cards, Card{1, "Paint the door"}, Card{2, "Fix the lamp"}, Card{3, "Buy a chair"})
		append(&columns[1].cards, Card{4, "Clean windows"})
	}

	dvui.label("Drag cards inside of columns and between them")
	move: dvui.Reorder_Group_Move
	if dvui.reorder_group(&move) {
		if dvui.box({dir = .Horizontal, equal_space = true}, {expand = .Horizontal}) {
			for column, i in columns {
				// The minimal height lets the user drop a card into an empty column.
				list := dvui.Options {
					id_extra         = i,
					expand           = .Both,
					margin           = dvui.rect_all(2),
					padding          = dvui.rect_all(4),
					border           = dvui.rect_all(1),
					background       = true,
					min_size_content = dvui.Size{0, 120},
				}
				if dvui.reorder_list(list) {
					dvui.labelf("%v (%v)", column.name, len(column.cards))
					for card in column.cards {
						opts := dvui.Options {
							id_extra   = card.number,
							expand     = .Horizontal,
							margin     = dvui.rect_all(2),
							border     = dvui.rect_all(1),
							corners    = dvui.CORNER_RECT_DEFAULT,
							background = true,
							style      = .Window,
						}
						if dvui.reorder_item({dir = .Horizontal}, opts) {
							dvui.reorder_handle()
							dvui.label(card.name, opts = {gravity_y = 0.5})
						}
					}
				}
			}
		}
	}
	dvui.reorder_dynamic(&columns[move.from_list].cards, &columns[move.to_list].cards, move)
}

drag_and_drop :: proc() {
	File :: struct {
		number: int,
		name:   string,
		folder: int, // -1 is outside of all folders.
	}
	@(static) files := [?]File{{0, "Notes", -1}, {1, "Photo", -1}, {2, "Song", -1}}
	@(static) folders := [?]string{"Documents", "Pictures"}
	@(static) color := dvui.LIME

	file_button :: proc(file: File) {
		if dvui.button(file.name, opts = {id_extra = file.number}) do dvui.toast("Dragging does not click the button")
		if dvui.drag_source(file) {
			if dvui.drag_image() do dvui.label(file.name)
		}
	}
	dvui.label("Drag files to a folder or outside. With a finger hold them first.")
	area := dvui.Options {
		margin           = dvui.rect_all(2),
		padding          = dvui.rect_all(4),
		border           = dvui.rect_all(1),
		corners          = dvui.CORNER_RECT_DEFAULT,
		background       = true,
		min_size_content = dvui.Size{140, 70},
	}
	if dvui.flexbox({justify_content = .Start}, {expand = .Horizontal}) {
		file, is_dragged := dvui.dragged(File)
		for i in -1 ..< len(folders) {
			area.id_extra = i
			// Folders which accept the file have a different color during dragging.
			accepts := is_dragged && file.folder != i
			area.style = .Window if accepts else .Content
			if dvui.box({}, area) {
				dvui.label(folders[i] if i >= 0 else "Outside")
				if dvui.box({dir = .Horizontal}) {
					for other in files do if other.folder == i do file_button(other)
				}
			}
			if dropped, ok := dvui.drop_target(File, disabled = !accepts); ok do files[dropped.number].folder = i
		}
	}

	dvui.label("Targets accept only values of their type, so a color cannot be dropped on a folder:")
	if dvui.box({dir = .Horizontal}) {
		swatch := dvui.Options {
			background       = true,
			margin           = dvui.rect_all(4),
			min_size_content = dvui.Size{24, 24},
			gravity_y        = 0.5,
		}
		for source, i in ([?]dvui.Color{dvui.RED, dvui.LIME, dvui.BLUE}) {
			swatch.id_extra, swatch.color_fill = i, source
			dvui.spacer(swatch)
			dvui.drag_source(source)
		}
		dvui.spacer({expand = .Horizontal, min_size_content = dvui.Size{20, 0}})
		swatch.min_size_content, swatch.color_fill = dvui.Size{80, 40}, color
		swatch.border = dvui.rect_all(1)
		dvui.spacer(swatch)
		if dropped, ok := dvui.drop_target(dvui.Color); ok do color = dropped
	}
}

trees :: proc() {
	Entry :: struct {
		number:   int,
		name:     string,
		folder:   bool,
		expanded: bool, // Held here, so moved folders do not forget it.
		outer:    ^Entry, // Nil only for the root.
		children: [dynamic]^Entry,
	}
	@(static) root: ^Entry
	@(static) selected: ^Entry
	@(static) buttons, lines, only_into: bool
	if root == nil {
		add :: proc(outer: ^Entry, name: string, folder := false) -> ^Entry {
			@(static) number: int
			number += 1
			e := new(Entry)
			e^ = {
				number = number,
				name   = name,
				folder = folder,
				outer  = outer,
			}
			if outer != nil do append(&outer.children, e)
			return e
		}
		root = add(nil, "", true)
		source := add(root, "source", true)
		source.expanded = true
		add(source, "main.odin")
		shapes := add(source, "shapes", true)
		add(shapes, "circle.odin")
		add(shapes, "square.odin")
		add(source, "colors.odin")
		documentation := add(root, "documentation", true)
		add(documentation, "manual.md")
		add(documentation, "license.txt")
		add(root, "empty", true)
		add(root, "build.sh")
		add(root, "readme.md")
	}

	entry_rows :: proc(outer: ^Entry) {
		FOLDER_COLOR :: dvui.Color{0xe0, 0xa0, 0x30, 0xff}
		for entry in outer.children {
			opts := dvui.Options {
				id_extra = entry.number,
			}
			if !entry.folder {
				init := dvui.Tree_Leaf_Init {
					icon       = #load("document.tvg"),
					selected   = selected == entry,
					drag_value = entry,
				}
				if dvui.tree_leaf(entry.name, init, opts) do selected = entry
				continue
			}
			// Folders can be selected too, so their click is needed.
			init := dvui.Tree_Branch_Init {
				expanded      = &entry.expanded,
				no_arrow      = len(entry.children) == 0,
				icon          = #load("folder.tvg"),
				icon_expanded = #load("folder_open.tvg"),
				icon_init     = {fill_color = FOLDER_COLOR},
				selected      = selected == entry,
				drag_value    = entry,
			}
			branch := dvui.tree_branch_begin(init, opts)
			dvui.label(entry.name, opts = branch.row.content_options)
			count_opts := dvui.options_override(branch.row.content_options, {gravity_x = 1})
			dvui.labelf("%v", len(entry.children), opts = count_opts)
			// Rows with own content also have their own image.
			if branch.row.dragged {
				if dvui.drag_image() do dvui.labelf("%v (%v)", entry.name, len(entry.children))
			}
			if dvui.tree_branch_content(branch) do entry_rows(entry)
			dvui.tree_branch_end(branch)
			if branch.clicked do selected = entry
		}
	}
	dvui.label("Drag rows to move them. With a finger hold them first.")
	dvui.checkbox(&buttons, "Rows look like buttons")
	dvui.checkbox(&lines, "Lines next to content of folders")
	dvui.checkbox(&only_into, "Move only into folders")
	border := dvui.Options {
		min_size_content = dvui.Size{250, 0},
		background       = true,
		border           = dvui.rect_all(1),
		padding          = dvui.rect_all(4),
	}
	init := dvui.Tree_Init {
		buttons = buttons,
	}
	if lines do init.content.border = dvui.Rect{x = 1}
	if dvui.tree(init, border) {
		entry_rows(root)
		if drop, ok := dvui.tree_drop(^Entry, only_into); ok {
			index :: proc(e: ^Entry) -> int {
				i, _ := slice.linear_search(e.outer.children[:], e)
				return i
			}
			entry, target := drop.value, drop.target.? or_else root
			ordered_remove(&entry.outer.children, index(entry))
			if drop.place == .Into {
				entry.outer = target
				append(&target.children, entry)
			} else {
				entry.outer = target.outer
				inject_at(&target.outer.children, index(target) + (1 if drop.place == .After else 0), entry)
			}
		}
	}
	dvui.labelf("Selected: %v", selected.name if selected != nil else "nothing")
}

virtual_parents :: proc() {
	@(static) names := [?]string{"First", "Second", "Third"}
	@(static) enabled: [len(names)]bool
	// All widgets are directly in the box, but rows have different IDs.
	row :: proc(name: string, enabled: ^bool) {
		dvui.checkbox(enabled, name)
		if enabled^ do dvui.labelf("%v is enabled", name, opts = {margin = dvui.Rect{20, 0, 0, 0}})
	}
	for name, i in names {
		if dvui.virtual_parent({id_extra = i}) do row(name, &enabled[i])
	}
}
