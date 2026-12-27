package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:encoding/json"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

// In the current directory.
LAYOUT_FILE :: "docking_layout.json"
// Layouts have at most a few kilobytes, so a larger file is damaged or somebody wants to exhaust memory.
LAYOUT_MAX_SIZE :: 1 << 20

FILE_ICON := #load("../containers/document.tvg")

Document :: struct {
	name: string,
	text: strings.Builder,
	open: bool, // It is false when the user wants to close the panel.
}

State :: struct {
	layout:    dvui.Dock_Layout,
	documents: [3]Document,
	changes:   int, // How many times the user changed the layout.
	wrap:      bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Docking", size = {900, 600}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state := State {
		wrap = true,
	}
	for name, i in ([?]string{"main.odin", "input.odin", "notes.txt"}) {
		state.documents[i].name = name
		state.documents[i].open = true
		fmt.sbprintf(&state.documents[i].text, "This is %v.\n\nIts panel can be closed, but it asks first.", name)
	}
	load_layout(&state)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame(&state)
			wait = dvui.window_end(&window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

// Panels which the application has.
panels :: proc(state: ^State) -> []dvui.Dock_Panel {
	list := make([dynamic]dvui.Dock_Panel, context.temp_allocator)
	append(&list, dvui.Dock_Panel{name = "files", title = "Files"})
	append(&list, dvui.Dock_Panel{name = "settings", title = "Settings"})
	append(&list, dvui.Dock_Panel{name = "messages", title = "Messages"})
	// Closing a document changes open, so the application can ask first.
	for &d in state.documents do append(&list, dvui.Dock_Panel{name = d.name, icon = FILE_ICON, open = &d.open})
	return list[:]
}

default_layout :: proc(state: ^State) {
	l := &state.layout
	dvui.dock_destroy(l)
	for d in state.documents do dvui.dock_add(l, d.name)
	dvui.dock_show(l, state.documents[0].name)
	dvui.dock_add(l, "files", .Left, size = 0.2)
	dvui.dock_add(l, "settings", .Right, size = 0.3)
	dvui.dock_add(l, "messages", .Bottom, state.documents[0].name, 0.3)
}

load_layout :: proc(state: ^State) {
	dvui.dock_destroy(&state.layout)
	// The file does not exist until the user saves the layout.
	if file, err := os.open(LAYOUT_FILE); err == nil {
		defer os.close(file)
		data := make([]byte, LAYOUT_MAX_SIZE + 1, context.temp_allocator)
		// The error only says that the file is smaller.
		size, _ := os.read_full(file, data)
		if size > LAYOUT_MAX_SIZE {
			log.errorf("%v is too large", LAYOUT_FILE)
		} else if json_err := json.unmarshal(data[:size], &state.layout); json_err != nil {
			log.errorf("Cannot read %v: %v", LAYOUT_FILE, json_err)
		}
	}
	// Something can be loaded also from a damaged file.
	dvui.dock_repair(&state.layout, panels(state))
	if len(state.layout.nodes) == 0 && len(state.layout.floating) == 0 do default_layout(state)
}

save_layout :: proc(state: ^State) {
	data, err := json.marshal(state.layout, {pretty = true}, context.temp_allocator)
	if err != nil {
		log.errorf("Cannot save the layout: %v", err)
	} else if write_err := os.write_entire_file(LAYOUT_FILE, data); write_err != nil {
		log.errorf("Cannot write %v: %v", LAYOUT_FILE, write_err)
	}
}

frame :: proc(state: ^State) {
	free_all(context.temp_allocator)
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(6),
	}
	if dvui.box({}, page) {
		all := panels(state)
		if dvui.menu({dir = .Horizontal}) {
			if dvui.submenu("Panels") {
				// Shows a panel which was closed.
				for p, i in all {
					title := p.title if p.title != "" else p.name
					if !dvui.menu_item(title, opts = {id_extra = i}) do continue
					if !dvui.dock_show(&state.layout, p.name) do dvui.dock_add(&state.layout, p.name)
				}
			}
			if dvui.submenu("Layout") {
				if dvui.menu_item("Save") do save_layout(state)
				if dvui.menu_item("Load") do load_layout(state)
				if dvui.menu_item("Reset") do default_layout(state)
			}
		}

		changed: bool
		init := dvui.Dock_Init {
			panels  = all,
			changed = &changed,
			group   = {border = dvui.rect_all(1), background = true},
		}
		if dvui.dock(&state.layout, init, {expand = .Both, margin = dvui.Rect{0, 6, 0, 0}}) {
			for panel in dvui.dock_panels() {
				switch panel {
				case "files":
					files(state)
				case "settings":
					settings(state)
				case "messages":
					if dvui.dock_header() {
						small := dvui.Options {
							margin    = dvui.rect_all(1),
							padding   = dvui.rect_all(3),
							gravity_y = 0.5,
						}
						if dvui.button("Clear", opts = small) do state.changes = 0
					}
					dvui.labelf("Changes of the layout: %v", state.changes)
				case:
					for &d in state.documents do if d.name == panel {
						dvui.text_entry(&d.text, {multiline = true, break_lines = state.wrap}, {expand = .Both})
					}
				}
			}
		}
		if changed do state.changes += 1
		empty := len(state.layout.nodes) == 0 && len(state.layout.floating) == 0
		if empty do dvui.label("Everything is closed. Open something from the menu.")

		for &d, i in state.documents {
			asked := !d.open
			message := fmt.tprintf("Do you want to close %v?", d.name)
			#partial switch dvui.dialog(&asked, "Close", message, {cancel = "Cancel"}, {id_extra = i}) {
			case .Ok:
				dvui.dock_remove(&state.layout, d.name)
				d.open = true
			case .Cancel:
				d.open = true
			}
		}
	}
}

files :: proc(state: ^State) {
	if dvui.scroll_area({}, {expand = .Both}) {
		for d, i in state.documents {
			if !dvui.label_click(d.name, opts = {id_extra = i}) do continue
			if dvui.dock_show(&state.layout, d.name) do continue
			// Next to another document when there is some.
			next_to := ""
			for other in state.documents do if dvui.dock_contains(&state.layout, other.name) do next_to = other.name
			dvui.dock_add(&state.layout, d.name, .Tab if next_to != "" else .Right, next_to, 0.7)
		}
	}
}

settings :: proc(state: ^State) {
	if dvui.scroll_area({}, {expand = .Both}) {
		dvui.checkbox(&state.wrap, "Break lines in documents")
		dvui.label("Move this panel:")
		for place in dvui.Dock_Place {
			if place == .Tab || place == .Tab_Before do continue
			// The rest of the frame still uses the old layout.
			if dvui.button(fmt.tprint(place), opts = {id_extra = int(place), expand = .Horizontal}) {
				dvui.dock_add(&state.layout, "settings", place, size = 0.3)
			}
		}
		if dvui.button("Float", opts = {expand = .Horizontal}) do dvui.dock_float(&state.layout, "settings")
	}
}
