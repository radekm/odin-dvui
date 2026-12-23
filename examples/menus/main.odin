package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:      dvui.Window,
	message:     string,
	text:        strings.Builder,
	files:       [dynamic]string,
	show_files:  bool,
	dark:        bool,
	color:       dvui.Color,
}

Named_Color :: struct {
	name:  string,
	color: dvui.Color,
}

COLORS :: [?]Named_Color{{"Red", {220, 60, 60, 255}}, {"Green", {60, 160, 80, 255}}, {"Blue", {60, 110, 220, 255}}}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Menus", size = {640, 460}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		message    = "Choose something from a menu.",
		text       = strings.builder_make(),
		show_files = true,
		color      = {60, 110, 220, 255},
	}
	defer strings.builder_destroy(&state.text)
	defer delete(state.files)
	append(&state.files, "notes.txt", "picture.png", "report.md", "todo.txt")
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)
	state.dark = state.window.theme.dark

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&state.window) {
			frame(&state)
			wait = dvui.window_end(&state.window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &state.window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	// The menu only shows the shortcut.
	for &e in dvui.events() {
		key := e.kind.(dvui.Key_Event) or_continue
		if key.action != .Down || !dvui.keybind_match(key, dvui.Keybind{key = .F5}) do continue
		e.handled = true
		restore_files(state)
	}

	if dvui.box({}, {expand = .Both, background = true, style = .Window}) {
		main_menu(state)
		dvui.separator({expand = .Horizontal})
		if dvui.box({}, {expand = .Both, padding = dvui.rect_all(6)}) {
			dvui.label(state.message)
			// Writing can continue immediately after choosing something from the menu.
			dvui.text_entry(&state.text, {placeholder = "Write something"}, {expand = .Horizontal})
			if dvui.box({dir = .Horizontal}, {expand = .Both}) {
				side_menu(state)
				if state.show_files do files(state)
			}
		}
	}
}

main_menu :: proc(state: ^State) {
	if dvui.menu({dir = .Horizontal}, {expand = .Horizontal}) {
		if dvui.submenu("File") {
			if dvui.menu_item("New", {icon = #load("../icons/check.tvg")}) do state.message = "New file."
			if dvui.submenu("Open recent", {disabled = len(state.files) == 0}) {
				for name, i in state.files {
					if dvui.menu_item(name, opts = {id_extra = i}) do open_file(state, i)
				}
			}
			if dvui.menu_item("Restore files", {shortcut = "F5"}) do restore_files(state)
			dvui.separator({expand = .Horizontal, margin = dvui.Rect{0, 4, 0, 4}})
			dvui.menu_item("Print", {shortcut = "Ctrl+P", disabled = true})
		}
		if dvui.submenu("Edit") {
			if dvui.menu_item("Clear text", {disabled = strings.builder_len(state.text) == 0}) {
				strings.builder_reset(&state.text)
			}
			if dvui.menu_item("Add an exclamation mark", {keep_open = true}) do strings.write_byte(&state.text, '!')
			if dvui.submenu("Long menu") {
				for i in 1 ..= 40 {
					text := fmt.aprintf("Item %v", i, allocator = dvui.frame_allocator())
					if dvui.menu_item(text, opts = {id_extra = i}) do state.message = "Item from the long menu."
				}
			}
		}
		if dvui.submenu("View") {
			// Other widgets do not close the menu.
			dvui.checkbox(&state.show_files, "Files")
			if dvui.checkbox(&state.dark, "Dark theme") {
				state.window.theme = dvui.theme_adwaita_dark if state.dark else dvui.theme_adwaita_light
			}
		}
		if dvui.menu_item("About") do state.message = "This is an example of menus."
	}
}

// Submenus of a vertical menu are next to it.
side_menu :: proc(state: ^State) {
	swatch := dvui.Options {
		background       = true,
		min_size_content = dvui.Size{16, 16},
		margin           = dvui.Rect{0, 0, 6, 0},
	}
	if dvui.menu({}, {margin = dvui.rect_all(4), border = dvui.rect_all(1), padding = dvui.rect_all(4)}) {
		if dvui.submenu("Color") {
			for sample, i in COLORS {
				// Items can have any content.
				item := dvui.menu_item_begin(opts = {id_extra = i})
				swatch.color_fill = sample.color
				dvui.spacer(swatch)
				dvui.label(sample.name, opts = item.content_options)
				dvui.menu_item_end(item)
				if item.chosen do state.color = sample.color
			}
		}
		if dvui.menu_item("Hello") do state.message = "Hello."
		dvui.separator({expand = .Horizontal, margin = dvui.Rect{0, 4, 0, 4}})
		swatch.color_fill, swatch.expand, swatch.margin = state.color, .Horizontal, nil
		dvui.spacer(swatch)
	}
}

files :: proc(state: ^State) {
	if dvui.scroll_area({}, {expand = .Both, border = dvui.rect_all(1), margin = dvui.rect_all(4)}) {
		removed := -1
		for name, i in state.files {
			row: dvui.Widget_Data
			dvui.label(name, opts = {id_extra = i, expand = .Horizontal, data_out = &row})
			// The label cannot have children, so the place must be given.
			if dvui.context_menu({rect = row.rect_scale.r}, {id_extra = i}) {
				if dvui.menu_item("Open") do open_file(state, i)
				if dvui.menu_item("Remove") do removed = i
			}
		}
		if removed != -1 do ordered_remove(&state.files, removed)
		dvui.label("Click with the right button or hold a finger.")
		// It is used only outside of files, because they have their own menus before this one.
		if dvui.context_menu() {
			if dvui.menu_item("Restore files") do restore_files(state)
			if dvui.menu_item("Remove all") do clear(&state.files)
		}
	}
}

open_file :: proc(state: ^State, index: int) {
	state.message = state.files[index]
}

restore_files :: proc(state: ^State) {
	clear(&state.files)
	append(&state.files, "notes.txt", "picture.png", "report.md", "todo.txt")
}
