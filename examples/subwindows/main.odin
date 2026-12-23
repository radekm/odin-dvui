package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:       dvui.Window,
	names:        [2]strings.Builder,
	show_loading: bool,
	follow_mouse: bool,
	show_modal:   bool,
	deleted:      bool,
	show_details: bool,
	details:      dvui.Widget_Data,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Subwindows", size = {640, 420}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		names        = {strings.builder_make(), strings.builder_make()},
		show_loading = true,
	}
	defer for &name in state.names do strings.builder_destroy(&name)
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
	if dvui.box({dir = .Horizontal, equal_space = true}, page) {
		if dvui.group_box("Messages", {expand = .Both}) do messages(state)
		if dvui.group_box("Cards", {expand = .Both}) do cards(state)
	}
	if state.show_modal do confirm_deleting(state)
	if state.follow_mouse do label_next_to_mouse()
}

messages :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Delete all") do state.show_modal = true
		button: dvui.Widget_Data
		if dvui.button("Details", opts = {data_out = &button}) do state.show_details = !state.show_details
		if state.show_details do details(state, button)
	}
	dvui.checkbox(&state.show_loading, "Loading")
	dvui.checkbox(&state.follow_mouse, "Label next to the mouse")

	area: dvui.Widget_Data
	if dvui.scroll_area({}, {expand = .Both, data_out = &area}) {
		for i in 0 ..< 30 do if !state.deleted do dvui.labelf("Message %v", i, opts = {id_extra = i})
	}
	if state.show_loading {
		// The middle of the bottom edge.
		r := area.rect_scale.r
		init := dvui.Floating_Widget_Init {
			from         = dvui.Point_Physical{r.x + r.w / 2, r.y + r.h - 6 * area.rect_scale.s},
			from_gravity = dvui.Gravity{0.5, 0},
			ignore_mouse = true,
		}
		opts := dvui.Options {
			background = true,
			style      = .Highlight,
			corners    = dvui.corner_rect_all(1000, .Round),
			padding    = dvui.Rect{8, 0, 8, 0},
		}
		if dvui.floating_widget(init, opts) do dvui.label("Loading more messages")
	}
}

// Shown below the button, or above it when there is not enough space.
details :: proc(state: ^State, button: dvui.Widget_Data) {
	window := dvui.current_window()
	button_rect := dvui.rect_from_physical(window.rect_scale, button.rect_scale.r)
	// The size is from the previous frame. In the first frame it is zero and nothing is shown.
	size := dvui.rect_size(state.details.rect)
	wanted := dvui.Rect{button_rect.x, button_rect.y + button_rect.h, size.w, size.h}
	r := dvui.place_on_screen(window.rect, button_rect, wanted, .Vertical)

	opts := card_options()
	opts.rect = dvui.Rect{r.x, r.y, 0, 0}
	opts.data_out = &state.details
	if dvui.floating_widget({}, opts) {
		dvui.label("30 messages, 2 unread")
		if dvui.button("Close") do state.show_details = false
	}
}

// Cards overlap each other. The user can write into them and move them to the front.
cards :: proc(state: ^State) {
	dvui.label("Tab stays in the card with focus.")
	area := dvui.rect_from_physical(dvui.window_rect_scale(), dvui.parent_get().rect_scale.r)
	for &name, i in state.names {
		opts := card_options()
		opts.id_extra = i
		opts.rect = dvui.Rect{area.x + 20 + 60 * f32(i), area.y + 70 + 70 * f32(i), 200, 0}
		card := dvui.floating_widget_begin({raisable = true}, opts)
		dvui.labelf("Card %v", i + 1)
		dvui.text_entry(&name, {placeholder = "Name"}, {expand = .Horizontal})
		if dvui.button("Move to the front") do dvui.subwindow_raise(card.id)
		dvui.floating_widget_end(card)
	}
}

card_options :: proc() -> dvui.Options {
	return {
		background = true,
		style = .Window,
		border = dvui.rect_all(1),
		corners = dvui.corner_rect_all(5, .Round),
		padding = dvui.rect_all(6),
		box_shadow = dvui.Box_Shadow{fade = 8, offset = dvui.Point{0, 2}, alpha = 0.2},
	}
}

// Ignores the mouse, so widgets below it still react.
label_next_to_mouse :: proc() {
	for &e in dvui.events() {
		mouse, is_mouse := e.kind.(dvui.Mouse_Event)
		if !is_mouse || mouse.action != .Position do continue
		init := dvui.Floating_Widget_Init {
			from         = mouse.pos + 12,
			from_gravity = dvui.Gravity{1, 1},
			ignore_mouse = true,
			raisable     = true,
		}
		if dvui.floating_widget(init, card_options()) do dvui.labelf("%.0f, %.0f", mouse.pos.x, mouse.pos.y)
	}
}

confirm_deleting :: proc(state: ^State) {
	modal := modal_begin()
	defer modal_end(modal)
	if dvui.box({}, card_options()) {
		dvui.label("Delete all messages?")
		if dvui.box({dir = .Horizontal}, {gravity_x = 1}) {
			if dvui.button("Cancel") do state.show_modal = false
			if dvui.button("Delete") do state.deleted, state.show_modal = true, false
		}
	}
	for &e in dvui.events() {
		key, is_key := e.kind.(dvui.Key_Event)
		if is_key && !e.handled && key.action == .Down && key.key == .Escape {
			e.handled = true
			state.show_modal = false
			dvui.refresh()
		}
	}
}

// Custom widget with its own subwindow. It dims the window and shows its child in the middle. Nothing else can be used
// until it disappears.
Modal :: struct {
	using wd: dvui.Widget_Data,
	previous: dvui.Subwindow_Previous,
}

modal_procs := dvui.Widget_Procs {
	rect_for = proc(
		widget: ^dvui.Widget_Data,
		_: dvui.Id,
		min_size: dvui.Size,
		expand: dvui.Expand,
		_: dvui.Gravity,
	) -> dvui.Rect {
		return dvui.place_in(dvui.rect_just_size(widget.rect), min_size, expand, {0.5, 0.5})
	},
	min_size_for_child = proc(_: ^dvui.Widget_Data, _: dvui.Size) {},
}

modal_begin :: proc(loc := #caller_location) -> ^Modal {
	opts := dvui.Options {
		name       = "Modal",
		rect       = dvui.current_window().rect,
		background = true,
		color_fill = dvui.Color{0, 0, 0, 80},
	}
	modal := new(Modal, dvui.frame_allocator())
	modal.wd = dvui.widget_init(opts, &modal_procs, loc)
	modal.previous = dvui.subwindow_begin(modal, {modal = true, raisable = true})
	dvui.widget_draw_background(modal)
	dvui.parent_set(modal)
	return modal
}

modal_end :: proc(modal: ^Modal) {
	dvui.widget_finish(modal)
	dvui.parent_reset(modal)
	dvui.subwindow_end(modal.previous)
}
