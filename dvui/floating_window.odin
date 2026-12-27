package dvui

import "base:runtime"
import "core:math"

Floating_Window_Init :: struct {
	// Widgets below the window cannot be used and are dimmed.
	modal:        bool,
	modal_alpha:  Maybe(u8), // Of the dimming, whose color is the text color. The default is 80, or 60 in dark themes.
	// Position and size, which are otherwise forgotten when the window is not shown. When it is not zero, it is used
	// instead of rect from options. The application can change it at any time.
	rect:         ^Rect,
	// Where the window is centered, in logical units of the whole operating system window. The default is the subwindow
	// in which it was made.
	center_on:    Maybe(Rect),
	no_resize:    bool, // The user cannot change the size.
	above_parent: bool, // It always stays right above the subwindow in which it was made.
}

Floating_Window :: struct {
	using box:            Box_Widget,
	outside:              Subwindow_Previous,
	// Where the user can start moving the window. The default is the whole window, window_header sets it to itself.
	drag_area:            Rect_Physical,
	settings:             Floating_Window_Init,
	state:                ^Floating_Window_State,
	hidden:               bool, // The size is not known yet.
	previous_alpha:       f32,
	previously_refreshed: bool,
}

@(private)
Floating_Window_State :: struct {
	rect:                     Rect, // In logical units of the whole operating system window.
	// They are true until the content stops changing or until the user changes the rect.
	auto_w, auto_h, centered: bool,
	edges:                    Window_Edges, // What the user is dragging. No edge means the whole window.
	grab:                     Point, // From the mouse to the dragged corner or edge.
}

@(private)
Window_Edge :: enum {
	Left,
	Right,
	Top,
	Bottom,
}

@(private)
Window_Edges :: bit_set[Window_Edge]

// The user cannot make the window smaller.
@(private)
FLOATING_WINDOW_MIN_SIZE :: Size{40, 10}

@(private)
floating_window_procs := Widget_Procs {
	rect_for           = box_rect_for,
	min_size_for_child = box_min_size_for_child,
}

// Window inside of the operating system window. The user can move it, change its size and bring it to the front:
//
//     if show_settings {
//         if dvui.floating_window() {
//             dvui.window_header("Settings", &show_settings)
//             dvui.checkbox(&dark, "Dark theme")
//         }
//     }
//
// - Children are placed as in a vertical box.
// - Rect from options is only the initial one. It is in logical units of the whole operating system window. Zero width
//   or height comes from children. When both x and y are zero, the window is centered.
// - It gets keyboard focus when it appears.
@(require_results)
@(deferred_in = floating_window_end_of_block)
floating_window :: proc(init: Floating_Window_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = floating_window_begin(init, opts, loc)
	return true
}

@(private)
floating_window_end_of_block :: proc(_: Floating_Window_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&floating_window_procs, loc); wd != nil {
		floating_window_end(container_of(wd, Floating_Window, "wd"))
	}
}

// Like floating_window, but it must be ended by floating_window_end.
@(require_results)
floating_window_begin :: proc(
	init: Floating_Window_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Window {
	opts := opts
	opts = options_edited(opts, loc)
	w := current_window()
	defaults := Options {
		name       = "Floating_Window",
		margin     = rect_all(2),
		border     = rect_all(1),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
		style      = .Window,
	}
	options := options_override(defaults, opts)
	options.rect = Rect{}
	options.expand = nil

	f := new(Floating_Window, frame_allocator())
	f.wd = widget_init(options, &floating_window_procs, loc)
	if previous, ok := data_get(f.id, "_box", Box_Children); ok do f.box.previous = previous
	f.settings = init
	f.state = data_get_ptr(f.id, "_floating_window", Floating_Window_State)
	state := f.state
	appeared := state == nil
	if appeared {
		r := opts.rect.? or_else {}
		if init.rect != nil && init.rect^ != {} do r = init.rect^
		state = data_get_ptr_default(f.id, "_floating_window", Floating_Window_State{rect = r})
		state.centered = r.x == 0 && r.y == 0
		f.state = state
	} else if init.rect != nil && init.rect^ != {} {
		state.rect = init.rect^
	}
	if state.rect.w == 0 do state.auto_w = true
	if state.rect.h == 0 do state.auto_h = true

	for &e in events() {
		if _, is_mouse := e.kind.(Mouse_Event); is_mouse && e.target == f.id do floating_window_drag(f, &e)
	}

	// Children are as large as if they were directly in the parent.
	scale := screen_rect_scale(f.parent, {}).s / w.rect_scale.s
	if scale <= 0 do scale = 1
	r := &state.rect
	measured_size, measured := min_size_get(f.id).?
	size := size_scale(size_max(measured_size, f.min_size), scale, Size)
	if state.auto_w do r.w = min(size.w, w.rect.w)
	if state.auto_h do r.h = min(size.h, w.rect.h)
	f.hidden = !measured && (state.auto_w || state.auto_h)

	if state.centered && !f.hidden {
		around, given := init.center_on.?
		if !given {
			around = rect_from_physical(w.rect_scale, w.current_subwindow.rect)
			if rect_empty(around) do around = w.rect
		}
		r.x = around.x + (around.w - r.w) / 2
		r.y = around.y + (around.h - r.h) / 2
		// Do not cover another subwindow exactly, the user would not know about it.
		for i := 1; i < len(w.subwindows); i += 1 {
			other := w.subwindows[i]
			if other.id == f.id || rect_empty(other.rect) do continue
			distance := point_from_physical(w.rect_scale, rect_top_left(other.rect)) - rect_top_left(r^)
			if max(abs(distance.x), abs(distance.y)) >= 2 do continue
			r.x += 24
			r.y += 24
			i = 0
		}
	}
	r^ = floating_window_keep_visible(r^)
	f.rect = rect_scale(r^, 1 / scale, Rect)

	f.outside = subwindow_begin(f, {modal = init.modal, raisable = !init.above_parent})
	// The margin belongs to the window, so its edges can be dragged more easily.
	w.current_subwindow.rect = f.rect_scale.r
	f.drag_area = f.rect_scale.r
	if appeared do subwindow_focus(f.id)
	for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		if ev.action == .Focus {
			// Subwindows which stay above this one belong to it.
			for id := e.subwindow; id != 0; {
				if id == f.id {
					subwindow_raise(id)
					break
				}
				above: Id
				for s in w.subwindows do if s.id == id do above = s.above
				id = above
			}
			// Do not mark it as handled, because widgets need it too.
			if e.subwindow == f.id do subwindow_focus(f.id, &e)
			continue
		}
		// There are often scroll bars in the corner, so it has priority over children.
		if e.target != 0 || !event_match(&e, f.id, f.rect_scale.r) do continue
		edges, _ := floating_window_edges(f, ev)
		if edges == {.Right, .Bottom} do floating_window_grab(f, &e, edges)
	}

	if init.modal {
		color := options_color(options, .Text)
		color.a = init.modal_alpha.? or_else (60 if options_theme(options).dark else 80)
		rect_fill(w.rect_pixels, {}, color)
	}
	if f.hidden {
		// Only measure children, otherwise the user would see the window at a wrong place.
		w.current_subwindow.rect = {}
		clip_set({})
	}
	f.previous_alpha = alpha(state_fade(f.id, "_fade_in", true, w.fade_duration))
	f.previously_refreshed = w.refresh_requested
	w.refresh_requested = false
	widget_draw_background(f)
	parent_set(f)
	return f
}

floating_window_end :: proc(f: ^Floating_Window) {
	w := current_window()
	box_end(f)
	if !w.refresh_requested do f.state.auto_w, f.state.auto_h, f.state.centered = false, false, false
	w.refresh_requested ||= f.previously_refreshed
	alpha_set(f.previous_alpha)

	for &e in events() {
		if !event_match(&e, f.id, f.rect_scale.r) do continue
		ev := e.kind.(Mouse_Event) or_continue
		if e.target == f.id {
			// Dragging started in this frame.
			floating_window_drag(f, &e)
			refresh()
		} else if ev.action == .Focus {
			// The user clicked on something that does not want focus.
			e.handled = true
			if w.focused_subwindow.id == f.id do focus_set(0, &e)
		} else if edges, ok := floating_window_edges(f, ev); ok && e.target == 0 {
			floating_window_grab(f, &e, edges)
		}
	}
	if f.settings.rect != nil && !f.hidden do f.settings.rect^ = f.state.rect
	toasts_show(f.id, f.rect_scale.r)
	subwindow_end(f.outside)
}

// Moves the window so that a part which can be dragged stays visible. Repeating it changes nothing.
@(private)
floating_window_keep_visible :: proc(r: Rect) -> Rect {
	r := r
	w := current_window()
	if !rect_empty(w.rect) {
		visible := Size{min(r.w, 48), min(r.h, 24)}
		r.x = max(min(r.x, w.rect.w - visible.w), visible.w - r.w)
		r.y = max(min(r.y, w.rect.h - visible.h), 0)
	}
	return rect_snap_position(r, w.rect_scale.s)
}

// Changes the size of the window according to its content in the next frame. Useful when the content has changed,
// because otherwise the window keeps its size.
floating_window_auto_size :: proc(f: ^Floating_Window) {
	f.state.auto_w, f.state.auto_h = true, true
	refresh()
}

// Centers the window in the next frame.
floating_window_center :: proc(f: ^Floating_Window) {
	f.state.centered = true
	refresh()
}

// Finds what the user can drag at the position of the event. No edge means the whole window.
@(private = "file")
floating_window_edges :: proc(f: ^Floating_Window, ev: Mouse_Event) -> (edges: Window_Edges, ok: bool) {
	if !f.settings.no_resize {
		rs := f.rect_scale
		touch := button_is_touch(ev.button)
		distances := [Window_Edge]f32 {
			.Left   = ev.pos.x - rs.r.x,
			.Right  = rs.r.x + rs.r.w - ev.pos.x,
			.Top    = ev.pos.y - rs.r.y,
			.Bottom = rs.r.y + rs.r.h - ev.pos.y,
		}
		// Corners are larger than edges. The right and bottom edges win in a small window.
		for limit, i in ([2]f32{30, 16} if touch else [2]f32{15, 4}) {
			horizontal, vertical: Window_Edges
			if distances[.Left] < limit * rs.s do horizontal = {.Left}
			if distances[.Right] < limit * rs.s do horizontal = {.Right}
			if distances[.Top] < limit * rs.s do vertical = {.Top}
			if distances[.Bottom] < limit * rs.s do vertical = {.Bottom}
			if i == 0 && (horizontal == {} || vertical == {}) do continue
			if horizontal + vertical != {} do return horizontal + vertical, true
		}
	}
	return {}, rect_contains(f.drag_area, ev.pos)
}

// Starts dragging or shows that it is possible.
@(private = "file")
floating_window_grab :: proc(f: ^Floating_Window, e: ^Event, edges: Window_Edges) {
	ev := e.kind.(Mouse_Event)
	#partial switch ev.action {
	case .Press:
		if !button_is_primary(ev.button) do return
		e.handled = true
		// Another finger is already dragging it.
		if mouse_captured(f.id) do return
		mouse_capture(f, e)
		r := f.state.rect
		corner := Point{r.x + r.w if .Right in edges else r.x, r.y + r.h if .Bottom in edges else r.y}
		f.state.edges = edges
		f.state.grab = corner - point_from_physical(window_rect_scale(), ev.pos)
	case .Position:
		// Widgets below the corner should not react.
		if edges != {} do e.handled = true
		cursor_set(window_edges_cursor(edges))
	}
}

// Processes an event of the pointer which drags the window.
@(private = "file")
floating_window_drag :: proc(f: ^Floating_Window, e: ^Event) {
	ev := e.kind.(Mouse_Event)
	state := f.state
	e.handled = true
	#partial switch ev.action {
	case .Release:
		if button_is_primary(ev.button) do mouse_release(e)
	case .Position:
		cursor_set(window_edges_cursor(state.edges))
	case .Motion:
		// Do not move the window when the user only wants to bring it to the front.
		if state.edges == {} && !mouse_dragged(e) do return
		w := current_window()
		to := point_from_physical(w.rect_scale, ev.pos) + state.grab
		if w.snap_to_pixels {
			to.x = math.round(to.x * w.rect_scale.s) / w.rect_scale.s
			to.y = math.round(to.y * w.rect_scale.s) / w.rect_scale.s
		}
		MIN_SIZE :: FLOATING_WINDOW_MIN_SIZE
		r := &state.rect
		state.centered = false
		if state.edges == {} {
			r.x, r.y = to.x, to.y
			return
		}
		state.auto_w, state.auto_h = false, false
		right, bottom := r.x + r.w, r.y + r.h
		if .Left in state.edges {
			r.x = min(to.x, right - MIN_SIZE.w)
			r.w = right - r.x
		}
		if .Right in state.edges do r.w = max(to.x - r.x, MIN_SIZE.w)
		if .Top in state.edges {
			// The top edge cannot leave the operating system window.
			r.y = min(max(to.y, 0), bottom - MIN_SIZE.h)
			r.h = bottom - r.y
		}
		if .Bottom in state.edges do r.h = max(to.y - r.y, MIN_SIZE.h)
	}
}

@(private = "file")
window_edges_cursor :: proc(edges: Window_Edges) -> Cursor {
	switch edges {
	case {.Left, .Top}, {.Right, .Bottom}:
		return .Resize_NW_SE
	case {.Right, .Top}, {.Left, .Bottom}:
		return .Resize_NE_SW
	case {.Left}, {.Right}:
		return .Resize_W_E
	case {.Top}, {.Bottom}:
		return .Resize_N_S
	}
	return .Move
}

// Title of a floating window, which can then be moved only by it. Call it as the first widget of the window.
//
// When open is given, the header has a button which sets it to false. Window.button_order says on which side it is.
// Text is on the right side. When popped is given, the header has a button which changes it, see pop_window. The button
// is not there when the backend does not support more windows of the operating system.
window_header :: proc(title: string, open: ^bool = nil, text := "", popped: ^bool = nil, loc := #caller_location) {
	header := box_begin({}, {name = "Window_Header", expand = .Horizontal}, loc)
	defer box_end(header)
	row := box_begin({dir = .Horizontal}, {expand = .Horizontal})
	w := current_window()
	close_first := w.button_order == .Cancel_Ok

	// The title is the last one, so it is shortened when there is not enough space.
	close, pop: Widget_Data
	if open != nil && header_button("Close_Button", 0 if close_first else 1, &close, cross_draw) do open^ = false
	if popped != nil && w.backend.window_create != nil {
		if header_button("Pop_Button", 1, &pop, pop_in_draw if popped^ else pop_out_draw) do popped^ = !popped^
	}
	if text != "" {
		label(text, opts = {gravity_x = 1, gravity_y = 0.5})
	} else if close_first {
		// Keeps the title in the middle.
		difference := close.rect.w - pop.rect.w
		spacer({min_size_content = Size{abs(difference), 0}, gravity_x = 1 if difference > 0 else 0})
	}
	title_opts := Options {
		expand  = .Horizontal,
		font    = options_theme({}).font_heading,
		padding = Rect{6, 6, 6, 4},
	}
	label(title, {align = {0.5 if close_first else 0, 0}}, title_opts)

	for &e in events() {
		// A click on the title should not take focus from widgets in the window.
		ev := e.kind.(Mouse_Event) or_continue
		if ev.action == .Focus && event_match(&e, row) do e.handled = true
	}
	box_end(row)
	separator({expand = .Horizontal})

	for wd := header.parent; wd != nil; wd = wd.parent {
		if wd.procs == &floating_window_procs do container_of(wd, Floating_Window, "wd").drag_area = header.rect_scale.r
		if wd.subwindow do break
	}
}

@(private = "file")
header_button :: proc(
	name: string,
	gravity_x: f32,
	data_out: ^Widget_Data,
	draw: proc(square: Rect_Physical, color: Paint),
	loc := #caller_location,
) -> (
	clicked: bool,
) {
	opts := Options {
		name      = name,
		margin    = rect_all(2),
		padding   = rect_all(2),
		corners   = corner_rect_all(1000),
		expand    = .Ratio,
		gravity_x = gravity_x,
		gravity_y = 0.5,
		data_out  = data_out,
	}
	b := button_begin(opts = opts, loc = loc)
	size := font_text_height(options_font(opts))
	symbol: Widget_Data
	spacer({min_size_content = size_all(size), expand = .Ratio, data_out = &symbol})
	if widget_visible(&symbol) do draw(symbol.rect_scale.r, options_paint(b.content_options, .Text))
	button_end(b)
	return b.clicked
}

// Symbol for closing in the middle of the square.
@(private)
cross_draw :: proc(square: Rect_Physical, color: Paint) {
	r := rect_inset_all(square, square.w * 0.28)
	lines: [2]Path
	path_add_point(&lines[0], rect_top_left(r))
	path_add_point(&lines[0], rect_bottom_right(r))
	path_add_point(&lines[1], rect_top_right(r))
	path_add_point(&lines[1], rect_bottom_left(r))
	path_stroke(lines[:], color, square.w * 0.11, end_cap = .Round)
}

// Symbol of a window with an arrow which leaves it.
@(private = "file")
pop_out_draw :: proc(square: Rect_Physical, color: Paint) {
	pop_draw(square, color, {0.52, 0.48}, {0.82, 0.18})
}

// The arrow goes into the window.
@(private = "file")
pop_in_draw :: proc(square: Rect_Physical, color: Paint) {
	pop_draw(square, color, {0.82, 0.18}, {0.46, 0.54})
}

// Positions of the arrow are relative to the square.
@(private = "file")
pop_draw :: proc(square: Rect_Physical, color: Paint, from, to: [2]f32) {
	add :: proc(path: ^Path, square: Rect_Physical, pos: [2]f32) {
		path_add_point(path, {square.x + square.w * pos.x, square.y + square.h * pos.y})
	}
	lines: [3]Path
	// The window is open where the arrow is.
	for pos in ([?][2]f32{{0.46, 0.24}, {0.2, 0.24}, {0.2, 0.8}, {0.76, 0.8}, {0.76, 0.54}}) {
		add(&lines[0], square, pos)
	}
	add(&lines[1], square, from)
	add(&lines[1], square, to)
	head := math.sign(to.x - from.x) * 0.24
	add(&lines[2], square, {to.x - head, to.y})
	add(&lines[2], square, to)
	add(&lines[2], square, {to.x, to.y + head})
	path_stroke(lines[:], color, square.w * 0.09, end_cap = .Round)
}
