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
	text:      strings.Builder,
	path:      string, // File from which the text is.
	opening:   bool,
	saving:    bool,
	choosing:  bool,
	in_folder: bool,
	chosen:    [dynamic]string,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "File dialogs", size = {800, 600}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)
	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state: State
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

frame :: proc(state: ^State) {
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(6),
	}
	if dvui.box({}, page) {
		more_files(state)
		text_file(state)
	}
}

// The user can choose more files or folders.
more_files :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Choose images") do state.choosing, state.in_folder = true, false
		if dvui.button("Choose folders") do state.choosing, state.in_folder = true, true
	}
	filters := []dvui.File_Filter{{"Images", "png;jpg;jpeg"}, {"All files", "*"}}
	init := dvui.File_Dialog_Init {
		title    = "Choose folders" if state.in_folder else "Choose images",
		filters  = filters,
		multiple = true,
	}
	paths, response := dvui.file_dialog(&state.choosing, .Folder if state.in_folder else .Open, init)
	if response == .Ok {
		for path in state.chosen do delete(path)
		clear(&state.chosen)
		for path in paths do append(&state.chosen, strings.clone(path))
	}
	for path, i in state.chosen do dvui.label(path, opts = {id_extra = i})
}

text_file :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Open text") do state.opening = true
		if dvui.button("Save as") do state.saving = true
		dvui.label(state.path, opts = {gravity_y = 0.5})
	}
	dvui.text_entry(&state.text, {multiline = true}, {expand = .Both})

	filters := []dvui.File_Filter{{"Texts", "txt;md"}, {"All files", "*"}}
	paths, response := dvui.file_dialog(&state.opening, .Open, {filters = filters, path = state.path})
	if response == .Ok {
		data, error := os.read_entire_file(paths[0], context.allocator)
		if error == nil {
			strings.builder_reset(&state.text)
			strings.write_bytes(&state.text, data)
			delete(data)
			set_path(state, paths[0])
		} else {
			message := fmt.aprintf("%v cannot be read: %v", paths[0], error, allocator = dvui.frame_allocator())
			dvui.dialog_add("Error", message)
		}
	}

	save_path := state.path if state.path != "" else "text.txt"
	paths, response = dvui.file_dialog(&state.saving, .Save, {filters = filters, path = save_path})
	if response == .Ok {
		error := os.write_entire_file(paths[0], state.text.buf[:])
		if error == nil {
			set_path(state, paths[0])
			dvui.toast("Saved")
		} else {
			message := fmt.aprintf("%v cannot be saved: %v", paths[0], error, allocator = dvui.frame_allocator())
			dvui.dialog_add("Error", message)
		}
	}
}

set_path :: proc(state: ^State, path: string) {
	delete(state.path)
	state.path = strings.clone(path)
}
