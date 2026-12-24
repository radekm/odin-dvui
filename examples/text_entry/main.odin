package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

NOTE :: `Multiline text can have more lines.
A line which is too long is either broken or the text scrolls horizontally.

Příliš žluťoučký kůň úpěl ďábelské ódy.`

State :: struct {
	name, code, password, note: strings.Builder,
	code_buffer:                [8]u8,
	show_password, break_lines: bool,
	submitted:                  strings.Builder,
	mouse_is_finger:            bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Text entry", size = {460, 480}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state: State
	state.code = strings.builder_from_bytes(state.code_buffer[:])
	state.break_lines = true
	strings.write_string(&state.note, NOTE)
	defer {
		strings.builder_destroy(&state.name)
		strings.builder_destroy(&state.password)
		strings.builder_destroy(&state.note)
		strings.builder_destroy(&state.submitted)
	}
	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame(&state)
			wait = dvui.window_end(&window)
		}
		backend.mouse_is_finger = state.mouse_is_finger

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(10),
	}
	if dvui.box({}, page) {
		if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
			dvui.label("Name", opts = {gravity_y = 0.5})
			_, enter := dvui.text_entry(&state.name, {placeholder = "Write and press Enter"}, {expand = .Horizontal})
			if enter {
				strings.builder_reset(&state.submitted)
				strings.write_string(&state.submitted, strings.to_string(state.name))
				strings.builder_reset(&state.name)
			}
		}
		dvui.labelf("Submitted: %s", strings.to_string(state.submitted))

		if dvui.box({dir = .Horizontal}) {
			dvui.label("At most 8 bytes", opts = {gravity_y = 0.5})
			dvui.text_entry(&state.code, opts = {min_size_content = dvui.Size{80, 0}})
			dvui.labelf("%v used", len(state.code.buf), opts = {gravity_y = 0.5})
		}

		if dvui.box({dir = .Horizontal}) {
			dvui.label("Password", opts = {gravity_y = 0.5})
			dvui.text_entry(&state.password, {password_char = 0 if state.show_password else '•'})
			dvui.checkbox(&state.show_password, "Show", opts = {gravity_y = 0.5})
		}

		if dvui.box({dir = .Horizontal}) {
			dvui.checkbox(&state.break_lines, "Break lines")
			dvui.checkbox(&state.mouse_is_finger, "Use the mouse as a finger")
		}
		dvui.text_entry(&state.note, {multiline = true, break_lines = state.break_lines}, {expand = .Both})
	}
}
