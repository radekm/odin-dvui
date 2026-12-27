package dvui

import "base:runtime"
import "core:log"

// How a widget works with its children. Widget is the parent, use container_of to get the struct which contains it.
Widget_Procs :: struct {
	// Returns the position of a child. Coordinates are the same as for screen_rect_scale.
	rect_for:           proc(
		widget: ^Widget_Data,
		id: Id,
		min_size: Size,
		expand: Expand,
		gravity: Gravity,
	) -> Rect,
	// Converts coordinates of children to pixels. Nil means that they start at the top left corner of the content.
	screen_rect_scale:  proc(widget: ^Widget_Data, r: Rect) -> Rect_Scale,
	// Children call it when they end. They come in the same order as for rect_for.
	min_size_for_child: proc(widget: ^Widget_Data, size: Size),
}

// State which all widgets have. It exists only during one frame.
//
// A widget is made in these steps:
//
// 1. widget_init finds its ID, size and position.
// 2. widget_register makes it known to the window. After it the widget can be drawn.
// 3. When it has children, it calls parent_set before them and parent_reset after them.
// 4. widget_finish remembers its minimal size for the next frame.
Widget_Data :: struct {
	id:         Id,
	parent:     ^Widget_Data, // Nil for Window.
	procs:      ^Widget_Procs, // Nil when the widget cannot have children.
	options:    Options,
	rect:       Rect, // Includes margin. Coordinates come from the parent, see subwindow_begin for the exception.
	rect_scale: Rect_Scale, // The same as rect. Known since widget_register.
	// Includes margin, border and padding. It starts with the size from options and the widget can increase it.
	min_size:   Size,
	loc:        runtime.Source_Code_Location,
	duplicate:  bool, // The user forgot to set id_extra.
	subwindow:  bool, // It is in another subwindow than its parent. Set by subwindow_begin and dock.
	last_child: Maybe(Last_Child), // The last finished child which is directly in the widget.
}

Last_Child :: struct {
	id:      Id,
	rect:    Rect_Physical, // Of the border.
	corners: Corner_Rect_Physical,
	// Content of the innermost widget at its end which can have children, but does not have any. Nil means that there is
	// no such widget.
	empty:   Maybe(Rect_Physical),
}

// Parts of a widget from the largest.
Widget_Part :: enum {
	Margin,
	Border,
	Background,
	Content,
}

@(require_results)
widget_init :: proc(options: Options, procs: ^Widget_Procs = nil, loc := #caller_location) -> (wd: Widget_Data) {
	w := current_window()
	parent := w.current_parent
	id, first := id_find(options.id_extra, loc)
	options := options
	if len(w.option_edits) > 0 {
		if w.edited_id != id do options = option_edits_apply(w, id, options)
		w.edited_id = 0
	}
	wd = {
		id        = id,
		parent    = parent,
		procs     = procs,
		options   = options,
		loc       = loc,
		duplicate = first.widget_count > 0,
	}
	first.widget_count += 1

	theme := options_theme(options)
	if corners, ok := options.corners.?; ok do wd.options.corners = corner_rect_finalize(corners, theme.corner)
	if shadow, ok := options.box_shadow.?; ok && shadow.corners != nil {
		shadow.corners = corner_rect_finalize(shadow.corners.?, theme.corner)
		wd.options.box_shadow = shadow
	}

	unlimited := Size{UNLIMITED, UNLIMITED}
	content := size_min(options.min_size_content.? or_else {}, options.max_size_content.? or_else unlimited)
	wd.min_size = options_pad_size(options, content)
	// The size from options can miss width or height which is known from the previous frame.
	min_size := size_max(wd.min_size, min_size_get(id).? or_else {})

	expand := options.expand.? or_else .None
	if r, ok := options.rect.?; ok {
		available := children_area(parent)
		if r.w == 0 do r.w = min_size.w
		if r.h == 0 do r.h = min_size.h
		if expand == .Horizontal || expand == .Both do r.w = available.w
		if expand == .Vertical || expand == .Both do r.h = available.h
		wd.rect = r
	} else {
		gravity := Gravity{options.gravity_x.? or_else 0, options.gravity_y.? or_else 0}
		wd.rect = parent.procs.rect_for(parent, id, min_size, expand, gravity)
	}
	return
}

// Large widgets with their own scrolling should not be scrolled into view when they get keyboard focus.
widget_register :: proc(wd: ^Widget_Data, scroll_when_focused := true) {
	w := current_window()
	wd.rect_scale = screen_rect_scale(wd.parent, wd.rect)
	if wd.subwindow do wd.rect_scale = rect_to_rect_scale({w.rect_pixels, wd.rect_scale.s}, wd.rect)
	if wd.options.data_out != nil do wd.options.data_out^ = wd^
	if wd.options.tag != "" do tag_set(wd)
	if w.inspector.active && !w.inspector.showing do debug_register(wd)
	for &pointer in w.pointers {
		if pointer.captured_by != wd.id do continue
		blocked := false // A modal subwindow is over the current one.
		#reverse for s in w.subwindows {
			if s == w.current_subwindow do break
			blocked ||= s.modal
		}
		if blocked {
			pointer.captured_by = 0
			for &e in w.events do if _, is_mouse := e.kind.(Mouse_Event); is_mouse && e.target == wd.id do e.target = 0
			continue
		}
		pointer.capture_rect = widget_rect_scale(wd, .Border).r
		pointer.capture_seen = true
	}
	if w.focused == wd.id && w.scroll_to_focused {
		w.scroll_to_focused = false
		if scroll_when_focused do scroll_to_rect(wd.rect_scale.r)
	}
	if wd.duplicate do error_outline(wd.rect_scale.r)
}

// Remembers the minimal size and reports it to the parent. Requests another frame when the size could change
// the layout.
widget_finish :: proc(wd: ^Widget_Data) {
	if max_content, ok := wd.options.max_size_content.?; ok {
		wd.min_size = size_min(wd.min_size, options_pad_size(wd.options, max_content))
	}

	state := &current_window().ids.states[wd.id]
	if previous, ok := state.min_size.?; ok {
		// When the widget got exactly its previous minimal size, that size was a limit for the layout.
		if (wd.rect.w == previous.w && previous.w != wd.min_size.w) ||
		   (wd.rect.h == previous.h && previous.h != wd.min_size.h) {
			refresh()
		}
	} else {
		refresh()
	}
	state.min_size = wd.min_size
	state.min_size_is_new = true

	if wd.options.rect == nil do wd.parent.procs.min_size_for_child(wd.parent, wd.min_size)
	passes := wd.procs == &focus_group_procs || wd.procs == &virtual_parent_procs || wd.procs == &reorder_group_procs
	if passes {
		// Its children are placed as if they were directly in its parent.
		wd.parent.last_child = wd.last_child
	} else if !wd.subwindow && wd.procs != &context_menu_procs {
		corners := corner_rect_to_physical(wd.options.corners.? or_else {}, wd.rect_scale.s)
		child := Last_Child{wd.id, widget_rect_scale(wd, .Border).r, corners, nil}
		if inner, ok := wd.last_child.?; ok do child.empty = inner.empty
		else if wd.procs != nil do child.empty = widget_rect_scale(wd, .Content).r
		wd.parent.last_child = child
	}
}

// Coordinates are the same as for the field rect.
@(require_results)
widget_rect :: proc(wd: ^Widget_Data, part: Widget_Part) -> (r: Rect) {
	r = wd.rect
	if part >= .Border do r = rect_inset(r, wd.options.margin.? or_else {})
	if part >= .Background do r = rect_inset(r, wd.options.border.? or_else {})
	if part >= .Content do r = rect_inset(r, wd.options.padding.? or_else {})
	return
}

@(require_results)
widget_rect_scale :: proc(wd: ^Widget_Data, part: Widget_Part) -> Rect_Scale {
	return rect_to_rect_scale(wd.rect_scale, rect_offset(widget_rect(wd, part), -rect_top_left(wd.rect)))
}

// Whether at least a part of the widget is inside of the clipping rect.
@(require_results)
widget_visible :: proc(wd: ^Widget_Data) -> bool {
	return !rect_empty(rect_intersect(clip_get(), widget_rect_scale(wd, .Border).r))
}

// Draws shadow, border and background when they are set in options, and the ninepatch. Zero fade is for widgets which
// touch each other, so there are no gaps between them.
widget_draw_background :: proc(wd: ^Widget_Data, fade: f32 = 1) {
	if !widget_visible(wd) do return
	rs := widget_rect_scale(wd, .Border)
	corners := wd.options.corners.? or_else {}
	physical_corners := corner_rect_to_physical(corners, rs.s)
	if shadow, ok := wd.options.box_shadow.?; ok do render_box_shadow(rs, corners, shadow)

	background := wd.options.background.? or_else false
	border := wd.options.border.? or_else {}
	if border != {} {
		color := options_paint(wd.options, .Border)
		if border == rect_all(border.x) {
			thickness := border.x * rs.s
			rect_stroke(rect_inset_all(rs.r, thickness / 2), physical_corners, color, thickness)
		} else {
			// The background covers everything except the border.
			background = true
			// Sides without a border would be visible because of the fade.
			fade_inset := Rect_Physical {
				fade / 2 if border.x == 0 else 0,
				fade / 2 if border.y == 0 else 0,
				fade / 2 if border.w == 0 else 0,
				fade / 2 if border.h == 0 else 0,
			}
			rect_fill(rect_inset(rs.r, fade_inset), physical_corners, color, fade = fade)
		}
	}

	inside := widget_rect_scale(wd, .Background)
	if rect_empty(inside.r) do return
	ninepatch := options_ninepatch(wd.options, .Fill)
	if background {
		// The image has its own edges.
		inside_fade := 0 if ninepatch.source != nil else fade
		rect_fill(inside.r, physical_corners, options_paint(wd.options, .Fill), fade = inside_fade)
	}
	render_ninepatch(ninepatch^, inside, wd.loc)
}

// Shows that the widget has keyboard focus. The border is drawn over everything else in the subwindow.
widget_draw_focus :: proc(wd: ^Widget_Data) {
	if !focus_is_shown(wd.id) || !widget_visible(wd) do return
	rs := widget_rect_scale(wd, .Border)
	corners := corner_rect_to_physical(wd.options.corners.? or_else {}, rs.s)
	rect_stroke(rs.r, corners, focus_color(wd), 2 * rs.s, after = true)
}

// Appears gradually after the widget got keyboard focus. Call it only for a widget with focus and once per frame.
@(private)
focus_color :: proc(wd: ^Widget_Data) -> Color {
	fade := state_fade(wd.id, "_focus_fade", true, current_window().fade_duration)
	return color_opacity(options_theme(wd.options).focus, fade)
}

// Content of the widget in coordinates of its children.
@(private)
children_area :: proc(wd: ^Widget_Data) -> Rect {
	r := rect_just_size(widget_rect(wd, .Content))
	inside, outside := screen_rect_scale(wd, {}).s, wd.rect_scale.s
	return r if inside == outside || inside <= 0 else rect_scale(r, outside / inside, Rect)
}

// Converts coordinates of children to pixels.
@(require_results)
screen_rect_scale :: proc(parent: ^Widget_Data, r: Rect) -> Rect_Scale {
	if parent.procs.screen_rect_scale != nil do return parent.procs.screen_rect_scale(parent, r)
	return rect_to_rect_scale(widget_rect_scale(parent, .Content), r)
}

// Widget to which new widgets are added.
@(require_results)
parent_get :: proc() -> ^Widget_Data {
	return current_window().current_parent
}

// Finds the widget made by a procedure whose widget ends at the end of the block. Children which were not ended
// are skipped, parent_reset reports them.
@(private)
parent_find :: proc(procs: ^Widget_Procs, loc: runtime.Source_Code_Location) -> ^Widget_Data {
	for wd := parent_get(); wd != nil; wd = wd.parent {
		if wd.procs == procs && wd.loc == loc do return wd
	}
	log.error("The widget was already ended", location = loc)
	return nil
}

parent_set :: proc(wd: ^Widget_Data) {
	current_window().current_parent = wd
}

// Ends adding children to wd.
parent_reset :: proc(wd: ^Widget_Data) {
	w := current_window()
	if w.current_parent != wd {
		parents_error(w.current_parent, "Widget has a child which was not ended. Widgets from the inside:")
	}
	w.current_parent = wd.parent
}

// Highlights the widget and all its parents and logs them after the message. An error which repeats in each frame
// is logged only once.
@(private)
parents_error :: proc(wd: ^Widget_Data, message: string) {
	_, logged := data_get(wd.id, message, bool)
	data_set(wd.id, message, true)
	if !logged do log.error(message)
	for wd := wd; wd != nil; wd = wd.parent {
		if !logged do log.errorf("  %v %v", wd.options.name, wd.id, location = wd.loc)
		error_outline(wd.rect_scale.r)
	}
}

// Draws a red outline over everything else in the subwindow.
@(private)
error_outline :: proc(r: Rect_Physical) {
	previous := clip_get()
	defer clip_set(previous)
	visible := rect_intersect(r, previous)
	visible.w, visible.h = max(visible.w, 1), max(visible.h, 1)
	scale := window_rect_scale()
	clip_set(scale.r)
	rect_stroke(rect_inset_all(visible, scale.s / 2), {}, RED, scale.s, after = true)
}
