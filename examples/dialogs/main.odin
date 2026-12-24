package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:sync"
import "core:thread"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:      dvui.Window,
	files:       int,
	confirm:     bool,
	show_notes:  bool,
	job:         ^thread.Thread,
	job_running: bool, // Accessed atomically.
	notes:       dvui.Id, // Area for toasts from the job. Accessed atomically.
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Dialogs", size = {800, 600}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		files      = 5,
		show_notes = true,
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)
	// The job uses the window, so it must end before the window is destroyed.
	defer if state.job != nil do thread.destroy(state.job)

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
		deleting(state)
		added_dialogs(state)
		toasts()
		background_job(state)
		dvui.checkbox(&state.show_notes, "Notes")
	}
	sync.atomic_store(&state.notes, 0)
	if state.show_notes do notes(state)
}

// The dialog is a part of the GUI, so the code after it can use local variables.
deleting :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		dvui.labelf("Files: %v", state.files, opts = {gravity_y = 0.5})
		if dvui.button("Add") do state.files += 1
		if dvui.button("Delete all", {disabled = state.files == 0}) do state.confirm = true
	}
	init := dvui.Dialog_Init {
		ok             = "Delete",
		cancel         = "Cancel",
		default_button = .Cancel,
	}
	message := fmt.aprintf("Do you want to delete %v files?", state.files, allocator = dvui.frame_allocator())
	if dvui.dialog(&state.confirm, "Delete all", message, init) == .Ok do state.files = 0
}

// These dialogs are only added. Nothing has to remember that they are shown.
added_dialogs :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Error") do dvui.dialog_add("Error", "The file cannot be saved, because the disk is full.")
		if dvui.button("Long text") {
			text :: #load("main.odin", string)
			dvui.dialog_add("main.odin", text, {not_modal = true, max_size_content = dvui.Size{500, 300}})
		}
		if dvui.button("Question") {
			answered :: proc(response: dvui.Dialog_Response, user_data: rawptr) {
				state := (^State)(user_data)
				if response == .Ok do state.files += 10
				dvui.toast("Files were added" if response == .Ok else "Nothing was added")
			}
			init := dvui.Dialog_Add_Init {
				ok        = "Add",
				cancel    = "Cancel",
				on_close  = answered,
				user_data = state,
			}
			dvui.dialog_add("Question", "Do you want to add 10 files?", init)
		}
	}
}

toasts :: proc() {
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Toast") do dvui.toast("Saved")
		if dvui.button("Another toast") {
			dvui.toast("This message is so long that it does not fit into one line, so it is broken into more of them.")
		}
		if dvui.button("Until a click") do dvui.toast("Click here", {until_click = true})
	}
	area := dvui.box_begin({}, {border = dvui.rect_all(1), min_size_content = dvui.Size{250, 80}})
	if dvui.button("Toast in the box") do dvui.toast("Copied", {area = area.id})
	dvui.toasts_show(area.id, dvui.widget_rect_scale(area, .Content).r)
	dvui.box_end(area)
}

background_job :: proc(state: ^State) {
	running := sync.atomic_load(&state.job_running)
	if !dvui.button("Job in another thread", {disabled = running}) do return
	if state.job != nil do thread.destroy(state.job)
	sync.atomic_store(&state.job_running, true)
	job :: proc(data: rawptr) {
		state := (^State)(data)
		for i in 1 ..= 3 {
			time.sleep(500 * time.Millisecond)
			text := fmt.aprintf("Part %v of the job is done", i)
			defer delete(text)
			dvui.toast(text, {window = &state.window, area = sync.atomic_load(&state.notes)})
		}
		sync.atomic_store(&state.job_running, false)
		dvui.dialog_add("Job", "Everything is done.", {window = &state.window, not_modal = true})
	}
	state.job = thread.create_and_start_with_data(state, job)
}

// Toasts can be also in a floating window. When the user closes it, they move to the whole window.
notes :: proc(state: ^State) {
	window := dvui.floating_window_begin(opts = {rect = dvui.Rect{420, 40, 340, 260}})
	defer dvui.floating_window_end(window)
	sync.atomic_store(&state.notes, window.id)
	dvui.window_header("Notes", &state.show_notes)
	dvui.label("Toasts from the job are shown here.")
	if dvui.button("Toast") do dvui.toast("Toast in the window", {area = window.id})
	// It is centered on this window.
	if dvui.button("Dialog") do dvui.dialog_add("Notes", "This dialog was added from the window.")
}
