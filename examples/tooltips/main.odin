package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

TOOLS := [][2]string {
	{"New", "Creates an empty document"},
	{"Open", "Opens a document from the disk"},
	{
		"Check",
		"Checks spelling in the whole document. Words from your own dictionary are skipped, and so are links, " +
		"numbers and parts of the text which are marked as source code.",
	},
}

State :: struct {
	window:          dvui.Window,
	autosave:        bool,
	used_space:      f32,
	mouse_is_finger: bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Tooltips", size = {560, 420}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		used_space = 0.9,
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&state.window) {
			frame(&state)
			wait = dvui.window_end(&state.window)
		}
		backend.mouse_is_finger = state.mouse_is_finger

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
		if dvui.group_box("Toolbar", {expand = .Horizontal}) do toolbar()
		if dvui.group_box("Position", {expand = .Horizontal}) do positions()
		if dvui.group_box("Other content", {expand = .Horizontal}) do disk(state)
		if dvui.text_layout({}, {expand = .Horizontal, margin = dvui.rect_all(6)}) {
			dvui.text_add("Parts of a text can have a tooltip too, for example ")
			dvui.text_tooltip("this one", "The tooltip is below the line with the mouse.", {font = underlined()})
			dvui.text_add(".")
		}
		dvui.checkbox(&state.mouse_is_finger, "Use the mouse as a finger")
	}
}

// When one tooltip is shown, others appear without the delay.
toolbar :: proc() {
	if dvui.box({dir = .Horizontal}) {
		for item, i in TOOLS {
			_ = dvui.button(item[0], opts = {id_extra = i})
			dvui.tooltip(item[1], opts = {id_extra = i})
		}
		_ = dvui.button("Save", {disabled = true})
		dvui.tooltip("There is nothing to save")
	}
}

positions :: proc() {
	if dvui.box({dir = .Horizontal}) {
		_ = dvui.button("Right")
		dvui.tooltip("Next to the button", {position = .Right})
		_ = dvui.button("Mouse")
		dvui.tooltip("Next to the mouse", {position = .Mouse})
		_ = dvui.button("Without the delay")
		dvui.tooltip("Shown immediately", {delay = 0})
	}
}

// The mouse can move into this tooltip.
disk :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Disk", opts = {gravity_y = 0.5})
		dvui.progress(state.used_space, opts = {min_size_content = dvui.Size{150, 12}, gravity_y = 0.5})
	}
	if dvui.floating_tooltip({interactive = true}, {padding = dvui.rect_all(6)}) {
		dvui.labelf("%.0f %% is used", state.used_space * 100)
		dvui.checkbox(&state.autosave, "Save automatically")
		dvui.tooltip("Tooltips can be nested", {position = .Right})
		if dvui.button("Remove temporary files") do state.used_space = 0.4
	}
}

underlined :: proc() -> dvui.Font {
	font := dvui.font_make()
	font.underline = 0.1
	return font
}
