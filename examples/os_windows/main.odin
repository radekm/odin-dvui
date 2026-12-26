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
	window:        dvui.Window,
	show_colors:   bool,
	colors_popped: bool,
	colors_rect:   dvui.Rect,
	red, green:    f32,
	notes:         [dynamic]^Note,
	note_count:    int, // How many were made since the beginning.
}

// Each one is in its own window.
Note :: struct {
	number:        int,
	open:          bool,
	confirm_close: bool,
	text:          strings.Builder,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "OS windows", size = {480, 320}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		red   = 0.8,
		green = 0.4,
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

	// It is the same as with one window.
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
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(6),
	}
	if dvui.box({}, page) {
		// All windows have the theme of the main one.
		dark := state.window.theme.dark
		if dvui.checkbox(&dark, "Dark theme") {
			state.window.theme = dvui.theme_adwaita_dark if dark else dvui.theme_adwaita_light
		}
		dvui.checkbox(&state.show_colors, "Colors")
		// It works for all windows.
		dvui.checkbox(&state.window.debug.open, "Debug window")
		if dvui.button("New note") {
			state.note_count += 1
			note := new(Note)
			note.number = state.note_count
			note.open = true
			append(&state.notes, note)
		}
		dvui.spacer({
			expand     = .Both,
			margin     = dvui.rect_all(6),
			background = true,
			color_fill = dvui.Color{u8(state.red * 255), u8(state.green * 255), 60, 255},
		})
	}
	if state.show_colors do colors(state)
	for i := 0; i < len(state.notes); {
		note := state.notes[i]
		if note.open {
			note_window(state, note)
			i += 1
		} else {
			ordered_remove(&state.notes, i)
			strings.builder_destroy(&note.text)
			free(note)
		}
	}
}

// Everything is in one frame, so changes are immediately visible in all windows. The window starts inside of the main
// one and the button in its header changes it to a window of the operating system.
colors :: proc(state: ^State) {
	init := dvui.Pop_Window_Init {
		title  = "Colors",
		open   = &state.show_colors,
		popped = &state.colors_popped, // It stays the same after the window is closed.
		rect   = &state.colors_rect,
	}
	if dvui.pop_window(init, {rect = dvui.Rect{200, 60, 240, 160}}) {
		dvui.slider(&state.red, opts = {expand = .Horizontal})
		dvui.slider(&state.green, opts = {expand = .Horizontal})
		if dvui.button("Close") do state.show_colors = false
	}
}

note_window :: proc(state: ^State, note: ^Note) {
	characters := strings.rune_count(strings.to_string(note.text))
	title := fmt.aprintf("Note %v (%v characters)", note.number, characters, allocator = dvui.frame_allocator())
	init := dvui.Os_Window_Init {
		title    = title,
		open     = &note.open,
		size     = {360, 240},
		min_size = dvui.Size{200, 100},
	}
	// Notes can be closed in any order, so an index would give the window to another note.
	if dvui.os_window(init, {id_extra = note.number}) {
		dvui.text_entry(&note.text, {multiline = true, placeholder = "Write something"}, {expand = .Both})
		// The window stays until the user confirms it.
		if !note.open && characters > 0 do note.open, note.confirm_close = true, true
		response := dvui.dialog(&note.confirm_close, "Close", "Do you want to delete the note?", {cancel = "Cancel"})
		if response == .Ok do note.open = false
	}
}
