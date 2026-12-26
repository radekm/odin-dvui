package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"
import sdl "vendor:sdl3"

Size :: enum {
	Small,
	Medium,
	Large,
}

State :: struct {
	window:           dvui.Window,
	message:          string,
	grayed, disabled: bool,
	checked:          bool,
	name:             strings.Builder,
	number:           f32,
	size:             Size,
	color:            [3]f32,
	job:              ^thread.Thread,
	job_progress:     f32, // Accessed atomically.
	cancel_job:       bool, // Accessed atomically.
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Controls", size = {620, 510}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		message = "Click something or use Tab, arrows, Enter and Space.",
		grayed  = true,
		checked = true,
		number  = 0.5,
		color   = {0.2, 0.5, 0.9},
	}
	defer strings.builder_destroy(&state.name)
	strings.write_string(&state.name, "Name")
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)
	defer job_stop(&state)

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
		padding    = dvui.rect_all(10),
	}
	if dvui.box({}, page) {
		dvui.label(state.message)
		dvui.separator({expand = .Horizontal, margin = dvui.Rect{0, 4, 0, 4}})
		buttons(state)
		choices(state)
		toolbar(state)
		sliders(state)
		background_job(state)
		links(state)
		dvui.checkbox(&state.window.debug.open, "Debug window")
	}
}

buttons :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		center := dvui.Options{gravity_y = 0.5}
		if dvui.button("Button", opts = center) do state.message = "Button was clicked."
		if dvui.button("Button with\nmore lines", opts = center) do state.message = "Button with more lines was clicked."
		if dvui.button("Default", opts = {gravity_y = 0.5, style = .Highlight}) {
			state.message = "Default button was clicked."
		}
		if dvui.button("Delete", opts = {gravity_y = 0.5, style = .Err}) do state.message = "Nothing was deleted."

		// Buttons can have any content.
		b := dvui.button_begin(opts = center)
		if dvui.box({dir = .Horizontal}, {gravity_y = 0.5}) {
			color_swatch(color_from_sliders(state), {gravity_y = 0.5, margin = dvui.Rect{0, 0, 6, 0}})
			dvui.label("Reset color", opts = b.content_options)
		}
		dvui.button_end(b)
		if b.clicked {
			state.color = {0.2, 0.5, 0.9}
			state.message = "Color was reset."
		}
	}

	if dvui.group_box("States") {
		if dvui.box({dir = .Horizontal}) {
			if dvui.button("Save", {grayed = state.grayed, disabled = state.disabled}, {gravity_y = 0.5}) {
				state.message = "There is nothing to save." if state.grayed else "Saved."
			}
			dvui.checkbox(&state.grayed, "Grayed", opts = {gravity_y = 0.5})
			dvui.checkbox(&state.disabled, "Disabled", opts = {gravity_y = 0.5})
		}
		if dvui.box({dir = .Horizontal}) {
			disabled := state.disabled
			dvui.checkbox(&state.checked, "Checkbox", {disabled = disabled}, {gravity_y = 0.5})
			if dvui.radio(state.size == .Medium, "Medium", {disabled = disabled}, {gravity_y = 0.5}) {
				state.size = .Medium
			}
			slider := dvui.Options {
				min_size_content = dvui.Size{80, 20},
				gravity_y        = 0.5,
			}
			dvui.slider(&state.number, {disabled = disabled}, slider)
			dvui.slider_entry(&state.number, "%.2f", {min = 0, max = 1, disabled = disabled}, {gravity_y = 0.5})
			dvui.text_entry(&state.name, {disabled = disabled}, {gravity_y = 0.5})
		}
	}
}

choices :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Size:", opts = {gravity_y = 0.5})
		names := [Size]string {
			.Small  = "Small",
			.Medium = "Medium",
			.Large  = "Large",
		}
		// Tab goes to the chosen one and arrows choose another one.
		if dvui.radio_group() {
			for name, size in names {
				if dvui.radio(state.size == size, name, opts = {id_extra = int(size)}) do state.size = size
			}
		}
	}
}

// Tab goes to the whole toolbar and arrows move inside of it.
toolbar :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Toolbar:", opts = {gravity_y = 0.5})
		if dvui.focus_group({dir = .Horizontal, wrap = true}) {
			for name, i in ([?]string{"New", "Open", "Print", "Close"}) {
				if dvui.button(name, opts = {id_extra = i}) do state.message = "The toolbar was used."
			}
		}
	}
}

sliders :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
		if dvui.box({}, {expand = .Horizontal}) {
			alignment := dvui.alignment_begin()
			defer dvui.alignment_end(&alignment)
			for name, i in ([3]string{"Red", "Green", "Blue"}) {
				if dvui.box({dir = .Horizontal}, {id_extra = i, expand = .Horizontal}) {
					dvui.label(name, opts = {gravity_y = 0.5})
					dvui.alignment_spacer(&alignment)
					options := dvui.Options {
						expand    = .Horizontal,
						gravity_y = 0.5,
						corners   = dvui.corner_rect_all(100),
					}
					dvui.slider(&state.color[i], opts = options)
					value := dvui.Options {
						gravity_y        = 0.5,
						min_size_content = dvui.Size{30, 0},
					}
					dvui.labelf("%.2f", state.color[i], init = {align = {1, 0.5}}, opts = value)
				}
			}
		}
		for i in 0 ..< 3 {
			options := dvui.Options {
				id_extra = i,
				expand   = .Vertical,
				corners  = dvui.corner_rect_all(100),
			}
			dvui.slider(&state.color[i], {vertical = true, color_bar = dvui.GRAY}, options)
		}
	}
}

links :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		if dvui.label_click("Clickable text") do state.message = "The text was clicked."
		dvui.link("https://github.com/radekm/odin-dvui")
		dvui.link("https://github.com/david-vanderson/dvui", "DVUI")
	}
}

background_job :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
		// It is one button with two texts, so it keeps keyboard focus.
		running := state.job != nil
		if dvui.button("Cancel" if running else "Start a background job") {
			if running {
				job_stop(state)
				state.message = "The job was canceled."
			} else {
				state.message = "The job runs in another thread."
				sync.atomic_store(&state.job_progress, 0)
				sync.atomic_store(&state.cancel_job, false)
				state.job = thread.create_and_start_with_data(state, job)
			}
		}
		progress := sync.atomic_load(&state.job_progress)
		if state.job != nil && progress == 1 {
			job_stop(state)
			state.message = "The job is done."
			dvui.refresh() // The message was already shown.
		}
		options := dvui.Options {
			expand    = .Horizontal,
			gravity_y = 0.5,
			corners   = dvui.corner_rect_all(100),
		}
		dvui.progress(progress, opts = options)
	}
}

job :: proc(data: rawptr) {
	state := (^State)(data)
	for i in 1 ..= 100 {
		if sync.atomic_load(&state.cancel_job) do return
		time.sleep(20 * time.Millisecond)
		sync.atomic_store(&state.job_progress, f32(i) / 100)
		dvui.window_wake(&state.window)
	}
}

job_stop :: proc(state: ^State) {
	if state.job == nil do return
	sync.atomic_store(&state.cancel_job, true)
	thread.destroy(state.job)
	state.job = nil
}

color_from_sliders :: proc(state: ^State) -> dvui.Color {
	c := state.color * 255
	return {u8(c.r), u8(c.g), u8(c.b), 0xff}
}

color_swatch :: proc(color: dvui.Color, opts: dvui.Options, loc := #caller_location) {
	defaults := dvui.Options {
		min_size_content = dvui.Size{14, 14},
		border           = dvui.rect_all(1),
		background       = true,
		color_fill       = color,
	}
	dvui.spacer(dvui.options_override(defaults, opts), loc)
}
