package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:math"
import "core:math/ease"
import "core:os"
import "core:reflect"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:   dvui.Window,
	kind:     dvui.Animate_Kind,
	easing:   ease.Ease,
	duration: f32, // From 0 to 1, which is 2 seconds.
	visible:  bool,
	centered: bool,
	ticks:    int,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Animations", size = {560, 460}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		easing   = .Cubic_Out,
		duration = 0.25,
		visible  = true,
	}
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
		padding    = dvui.rect_all(10),
	}
	if dvui.box({}, page) {
		if dvui.box({dir = .Horizontal}) {
			wiggle_button()
			dvui.checkbox(&state.window.reduce_motion, "Reduce motion", opts = {gravity_y = 0.5})
		}
		clock(state)
		dvui.separator({expand = .Horizontal, margin = dvui.Rect{0, 4, 0, 4}})
		settings(state)
		// The centered message is placed into the whole box.
		if dvui.box({}, {expand = .Both}) do message(state)
	}
}

// Any value can be animated. Here it is the margin.
wiggle_button :: proc() {
	id := dvui.id_get()
	offset: f32
	if a, ok := dvui.animation_get(id, "wiggle"); ok {
		t := dvui.animation_value(a)
		offset = 20 * (1 - t) * (1 - t) * math.sin(t * math.PI * 50)
	}
	if dvui.button("Wiggle", opts = {margin = dvui.Rect{24 + offset, 4, 24 - offset, 4}}) {
		dvui.animation_start(id, "wiggle", 500 * time.Millisecond)
	}
}

// Changes once per second. Without the spinner the application would sleep between changes.
clock :: proc(state: ^State) {
	id := dvui.id_get()
	if dvui.timer_done_or_none(id) {
		state.ticks += 1
		dvui.timer_start(id, time.Second)
	}
	if dvui.box({dir = .Horizontal}) {
		dvui.labelf("Timer: %v s", state.ticks - 1, opts = {gravity_y = 0.5})
		dvui.spinner(opts = {min_size_content = dvui.Size{30, 30}, gravity_y = 0.5})
	}
}

settings :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Animate:", opts = {gravity_y = 0.5})
		if dvui.radio_group() do for kind in dvui.Animate_Kind {
			if dvui.radio(state.kind == kind, reflect.enum_string(kind), opts = {id_extra = int(kind)}) do state.kind = kind
		}
		dvui.checkbox(&state.centered, "Centered")
	}
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Easing:", opts = {gravity_y = 0.5})
		count := len(ease.Ease)
		if dvui.button("<") do state.easing = ease.Ease((int(state.easing) + count - 1) % count)
		name := dvui.Options {
			min_size_content = dvui.Size{130, 0},
			gravity_y        = 0.5,
		}
		dvui.label(reflect.enum_string(state.easing), {align = {0.5, 0.5}}, name)
		if dvui.button(">") do state.easing = ease.Ease((int(state.easing) + 1) % count)
		dvui.slider(&state.duration, opts = {min_size_content = dvui.Size{120, 20}, gravity_y = 0.5})
		dvui.labelf("%.0f ms", state.duration * 2000, opts = {gravity_y = 0.5})
	}
}

message :: proc(state: ^State) {
	if !state.visible {
		if dvui.button("Show") do state.visible = true
		return
	}
	gravity: f32 = 0.5 if state.centered else 0
	init := dvui.Animate_Init {
		kind     = state.kind,
		easing   = state.easing,
		duration = time.Duration(state.duration * 2 * f32(time.Second)),
	}
	a := dvui.animate_begin(init, {expand = .Both, gravity_x = gravity, gravity_y = gravity})
	panel := dvui.Options {
		expand     = .Both,
		border     = dvui.rect_all(1),
		corners    = dvui.CORNER_RECT_DEFAULT,
		background = true,
		padding    = dvui.rect_all(6),
	}
	if dvui.box({}, panel) {
		easing_plot(state.easing)
		if dvui.button("Hide", opts = {gravity_x = 0.5}) do dvui.animate_hide(a)
	}
	dvui.animate_end(a)
	if a.hidden {
		state.visible = false
		dvui.refresh()
	}
}

easing_plot :: proc(easing: ease.Ease, loc := #caller_location) {
	plot: dvui.Widget_Data
	dvui.spacer({expand = .Both, min_size_content = dvui.Size{100, 60}, data_out = &plot}, loc)
	rs := dvui.widget_rect_scale(&plot, .Content)
	POINTS :: 100
	curve: dvui.Path
	for i in 0 ..= POINTS {
		t := f32(i) / POINTS
		// Some easings go outside of the range from 0 to 1.
		value := (ease.ease(easing, t) + 0.5) / 2
		dvui.path_add_point(&curve, {rs.r.x + rs.r.w * t, rs.r.y + rs.r.h * (1 - value)})
	}
	for value in ([?]f32{0.25, 0.75}) {
		dvui.rect_fill({rs.r.x, rs.r.y + rs.r.h * value, rs.r.w, rs.s}, {}, dvui.options_color({}, .Border))
	}
	dvui.path_stroke({curve}, dvui.options_color({style = .Highlight}, .Fill), 2 * rs.s)
}
