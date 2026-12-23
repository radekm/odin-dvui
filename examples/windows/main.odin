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
	window:         dvui.Window,
	show_note:      bool,
	note_rect:      dvui.Rect, // Remembered when the window is closed.
	note:           strings.Builder,
	show_tools:     bool,
	show_colors:    bool,
	red, green:     f32,
	show_log:       bool,
	log_count:      int,
	confirm_delete: bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Windows", size = {800, 600}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		show_note  = true,
		note       = strings.builder_make(),
		show_tools = true,
		red        = 0.8,
		green      = 0.4,
		log_count  = 3,
	}
	defer strings.builder_destroy(&state.note)
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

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
		dvui.checkbox(&state.show_note, "Note")
		dvui.checkbox(&state.show_tools, "Tools")
		dvui.checkbox(&state.show_log, "Log")
		order := &state.window.button_order
		if dvui.radio_group() {
			if dvui.radio(order^ == .Cancel_Ok, "Close on the left") do order^ = .Cancel_Ok
			if dvui.radio(order^ == .Ok_Cancel, "Close on the right") do order^ = .Ok_Cancel
		}
	}
	if state.show_note do note(state)
	if state.show_tools do tools(state)
	if state.show_log do messages(state)
}

// The first rect is in options and the window remembers later ones in the state.
note :: proc(state: ^State) {
	if dvui.floating_window({rect = &state.note_rect}, {rect = dvui.Rect{230, 40, 300, 220}}) {
		characters := strings.rune_count(strings.to_string(state.note))
		size := fmt.aprintf("%v characters", characters, allocator = dvui.frame_allocator())
		dvui.window_header("Note", &state.show_note, size)
		// Widgets with gravity 1 are at the bottom.
		if dvui.box({dir = .Horizontal}, {expand = .Horizontal, gravity_y = 1}) {
			if dvui.button("Delete", {disabled = characters == 0}, {gravity_x = 1}) do state.confirm_delete = true
		}
		dvui.text_entry(&state.note, {multiline = true, placeholder = "Write something"}, {expand = .Both})
		// It is centered on the note, because it is made in it.
		if state.confirm_delete do confirm_deleting(state)
	}
}

confirm_deleting :: proc(state: ^State) {
	if dvui.floating_window({modal = true, no_resize = true}) {
		dvui.window_header("Delete", &state.confirm_delete)
		dvui.label("Do you want to delete the note?")
		if dvui.box({dir = .Horizontal}, {gravity_x = 1}) {
			// Systems differ in the order of buttons.
			cancel_first := dvui.current_window().button_order == .Cancel_Ok
			if dvui.button("Cancel", opts = {gravity_x = 0 if cancel_first else 1}) do state.confirm_delete = false
			if dvui.button("Delete", opts = {style = .Err}) {
				strings.builder_reset(&state.note)
				state.confirm_delete = false
			}
		}
		for &e in dvui.events() {
			key, is_key := e.kind.(dvui.Key_Event)
			if !is_key || e.handled || key.action != .Down || key.key != .Escape do continue
			e.handled = true
			state.confirm_delete = false
			dvui.refresh()
		}
	}
}

// Without a header the window can be moved by any empty place.
tools :: proc(state: ^State) {
	if dvui.floating_window({no_resize = true}, {rect = dvui.Rect{560, 60, 0, 0}, padding = dvui.rect_all(6)}) {
		dvui.label("Tools")
		if dvui.button("Colors", opts = {expand = .Horizontal}) do state.show_colors = !state.show_colors
		if dvui.button("Reset", opts = {expand = .Horizontal}) do state.red, state.green = 0.8, 0.4
		if state.show_colors {
			// It moves to the front together with tools.
			if dvui.floating_window({above_parent = true}, {rect = dvui.Rect{560, 230, 200, 0}}) {
				dvui.window_header("Colors", &state.show_colors)
				dvui.slider(&state.red, opts = {expand = .Horizontal})
				dvui.slider(&state.green, opts = {expand = .Horizontal})
				color := dvui.Color{u8(state.red * 255), u8(state.green * 255), 60, 255}
				sample := dvui.Options {
					expand           = .Both,
					margin           = dvui.rect_all(6),
					min_size_content = dvui.Size{0, 40},
					background       = true,
					color_fill       = color,
				}
				dvui.spacer(sample)
			}
		}
	}
}

// The window is centered and its size changes only when the application or the user wants it.
messages :: proc(state: ^State) {
	window := dvui.floating_window_begin()
	defer dvui.floating_window_end(window)
	dvui.window_header("Log", &state.show_log)
	if dvui.box({dir = .Horizontal}, {gravity_y = 1}) {
		if dvui.button("Add") do state.log_count += 1
		if dvui.button("Fit") do dvui.floating_window_auto_size(window)
		if dvui.button("Center") do dvui.floating_window_center(window)
	}
	if dvui.scroll_area({}, {expand = .Both}) {
		for i in 0 ..< state.log_count do dvui.labelf("Message %v", i + 1, opts = {id_extra = i})
	}
}
