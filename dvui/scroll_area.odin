package dvui

import "base:runtime"
import "core:math"
import "core:time"

Scroll_Mode :: enum {
	None, // No scrolling. Children get only the visible space.
	Auto, // Size of the content comes from children.
	Given, // The application sets virtual_size in Scroll_Info. Useful when only visible children are created.
}

Scroll_Bar_Mode :: enum {
	Auto, // Shown when the content does not fit.
	Auto_Overlay, // The same, but drawn over the content.
	Show,
	Hide,
}

Scroll_Area_Init :: struct {
	info:           ^Scroll_Info, // Nil means that the widget remembers the position itself.
	vertical:       Maybe(Scroll_Mode), // The default is Auto.
	horizontal:     Maybe(Scroll_Mode), // The default is None.
	vertical_bar:   Scroll_Bar_Mode,
	horizontal_bar: Scroll_Bar_Mode,
	// Moves the content so that the first visible child stays at its place even when children before it were added
	// or removed. Set it only in the frame with the change.
	lock_visible:   bool,
	// Shows this offset in the current frame. Keeps more areas synchronized when the user scrolls one of them.
	frame_offset:   Maybe([2]f64),
}

Scroll_Area_Widget :: struct {
	// Only the part with the content. See outer for the whole widget.
	using wd:      Widget_Data,
	init:          Scroll_Area_Init,
	info:          ^Scroll_Info, // Never nil.
	modes:         [Direction]Scroll_Mode,
	outer:         ^Box_Widget, // Contains inner and the vertical bar.
	inner:         ^Box_Widget, // Contains the content and the horizontal bar.
	knobs:         [Direction]Maybe(Scroll_Bar_Knob), // Drawn over the content.
	frame_offset:  [2]f64, // Events do not change it, so all children are moved by the same offset.
	previous_clip: Rect_Physical,
	next_size:     Size, // Of children which already ended.
	seen_expanded: bool,
	event_rect:    Rect_Physical, // Where the area reacts to the mouse.
	grid:          ^Grid_Widget, // Whose headers or cells are in the area.
	first_visible: Maybe(Scroll_First_Visible),
	// First visible child of the previous frame. Not nil until the child is found.
	locked:        Maybe(Scroll_First_Visible),
}

@(private)
Scroll_First_Visible :: struct {
	id:           Id,
	hidden:       f32, // Height of its part above the visible area.
	frame_offset: f64,
}

// Of the content. It must be the same at the beginning and at the end, otherwise a smaller area would need frames forever.
@(private = "file")
SCROLL_AREA_MIN_SIZE :: Size{5, 5}

@(private)
scroll_area_procs := Widget_Procs {
	rect_for           = scroll_area_rect_for,
	screen_rect_scale  = scroll_area_screen_rect_scale,
	min_size_for_child = scroll_area_min_size_for_child,
}

// Shows a part of its content and lets the user scroll it by the mouse, a finger or the keyboard:
//
//     if dvui.scroll_area({}, {expand = .Both}) {
//         for item, i in items do dvui.label(item, opts = {id_extra = i})
//     }
//
// Children are placed below each other. The area wants to be as large as its content, so either limit it
// by max_size_content or place it where it cannot be larger than the available space.
@(require_results)
@(deferred_in = scroll_area_end_of_block)
scroll_area :: proc(init: Scroll_Area_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = scroll_area_begin(init, opts, loc)
	return true
}

@(private)
scroll_area_end_of_block :: proc(_: Scroll_Area_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&scroll_area_procs, loc); wd != nil {
		scroll_area_end(container_of(wd, Scroll_Area_Widget, "wd"))
	}
}

// Like scroll_area, but it must be ended by scroll_area_end.
@(require_results)
scroll_area_begin :: proc(
	init: Scroll_Area_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Scroll_Area_Widget {
	defaults := Options {
		name       = "Scroll_Area",
		background = true,
		// There is usually something straight above it and the bottom of a window below it.
		corners    = Corner_Rect{CORNER_SQUARE, CORNER_SQUARE, CORNER_DEFAULT, CORNER_DEFAULT},
		style      = .Window,
	}
	s := scroll_area_frame_begin(init, options_override(defaults, opts), 0, loc)
	scroll_area_content_begin(s)
	return s
}

// Makes everything around the content. Above is the height of widgets which will be made in inner before the content.
@(private)
scroll_area_frame_begin :: proc(
	init: Scroll_Area_Init,
	opts: Options,
	above: f32,
	loc: runtime.Source_Code_Location,
) -> ^Scroll_Area_Widget {
	s := new(Scroll_Area_Widget, frame_allocator())
	s.init = init
	s.modes = {
		.Vertical   = init.vertical.? or_else .Auto,
		.Horizontal = init.horizontal.? or_else .None,
	}
	s.outer = box_begin({dir = .Horizontal}, opts, loc)
	info := init.info
	if info == nil do info = data_get_ptr_default(s.outer.id, "_scroll_info", Scroll_Info{})
	s.info = info
	info.user_scroll = {}

	// Find which bars are needed. Each bar takes space, so it can make the other one needed.
	previous_viewport := info.viewport_size
	info.viewport_size = rect_size(widget_rect(s.outer, .Content))
	info.viewport_size.h = max(0, info.viewport_size.h - above)
	bar_modes := [Direction]Scroll_Bar_Mode {
		.Vertical   = init.vertical_bar,
		.Horizontal = init.horizontal_bar,
	}
	bars: [Direction]bool
	for dir in ([?]Direction{.Vertical, .Horizontal, .Vertical}) {
		mode := bar_modes[dir]
		if bars[dir] || s.modes[dir] == .None || mode == .Hide do continue
		// The tolerance is for rounding errors.
		if mode != .Show && scroll_max(info^, dir) <= 0.001 do continue
		bars[dir] = true
		if mode == .Auto_Overlay do continue
		if dir == .Vertical {
			info.viewport_size.w -= SCROLL_BAR_SIZE
		} else {
			info.viewport_size.h -= SCROLL_BAR_SIZE
		}
	}

	// The area got larger, so it should show more content instead of an empty space after it. For example text_entry grows
	// one frame after it scrolled to a new line.
	for dir in Direction {
		axis := axis_index(dir)
		before := previous_viewport.h if dir == .Vertical else previous_viewport.w
		now := info.viewport_size.h if dir == .Vertical else info.viewport_size.w
		if before <= 0 || now <= before do continue
		empty := info.offset[axis] - scroll_max(info^, dir)
		if empty > 0 do info.offset[axis] -= min(empty, f64(now - before))
	}

	// Bars are before the content, so they are visible even when there is not enough space.
	stripped := options_strip(s.outer.options)
	focus_id := data_get(s.outer.id, "_content", Id) or_else 0
	for dir in Direction {
		if dir == .Horizontal {
			s.inner = box_begin({}, options_override(stripped, {name = "Scroll_Area_Inner", expand = .Both}))
		}
		if !bars[dir] do continue
		// Box places children with gravity below 1 over others.
		overlay := bar_modes[dir] == .Auto_Overlay
		gravity := f32(0.999999 if overlay else 1)
		o := options_override(stripped, {gravity_x = gravity, expand = .Vertical})
		if dir == .Horizontal do o = options_override(stripped, {gravity_y = gravity, expand = .Horizontal})
		knob := scroll_bar_process(info, dir, focus_id, o, #location())
		if overlay {
			s.knobs[dir] = knob
		} else {
			rect_fill(knob.r, knob.corners, knob.color, fade = 1)
		}
	}

	return s
}

@(private)
scroll_area_content_begin :: proc(s: ^Scroll_Area_Widget) {
	info := s.info
	content_options := Options {
		name             = "Scroll_Area_Content",
		expand           = .Both,
		min_size_content = SCROLL_AREA_MIN_SIZE,
	}
	options := options_override(options_strip(s.outer.options), content_options)
	s.wd = widget_init(options, &scroll_area_procs, s.outer.loc)
	widget_register(s, scroll_when_focused = false)
	data_set(s.outer.id, "_content", s.id)
	info.viewport_size = rect_size(widget_rect(s, .Content))
	if s.modes[.Horizontal] == .None do info.virtual_size.w = f64(info.viewport_size.w)
	if s.modes[.Vertical] == .None do info.virtual_size.h = f64(info.viewport_size.h)
	s.previous_clip = clip(widget_rect_scale(s, .Content).r)

	s.event_rect = widget_rect_scale(s, .Border).r
	first_visible := data_get(s.id, "_first_visible", Maybe(Scroll_First_Visible)) or_else nil
	if s.init.lock_visible do s.locked = first_visible

	for &e in events() {
		if !event_match(&e, s) do continue
		ev, is_mouse := e.kind.(Mouse_Event)
		if !is_mouse || ev.action != .Press || !button_is_touch(ev.button) || info.velocity == {} do continue
		// The finger only stops the movement.
		e.handled = true
		info.velocity = {}
	}
	s.frame_offset = s.init.frame_offset.? or_else info.offset
	parent_set(s)
}

scroll_area_end :: proc(s: ^Scroll_Area_Widget) {
	w := current_window()
	info := s.info
	clip_set(s.previous_clip)

	// It is before scrolling, so the user can reach new children immediately and lock_visible works at the end.
	previous_size := info.virtual_size
	if s.modes[.Horizontal] == .Auto do info.virtual_size.w = f64(s.next_size.w)
	if s.modes[.Vertical] == .Auto do info.virtual_size.h = f64(s.next_size.h)
	if info.virtual_size != previous_size do refresh()

	// Children had the first chance to process events.
	for &e in events() {
		mouse, is_mouse := e.kind.(Mouse_Event)
		if is_mouse && mouse.action == .Release && button_is_touch(mouse.button) && e.target == s.id {
			// End the capture even when somebody has already handled the event.
			mouse_release(&e)
			e.handled = true
		}
		matches := event_match(&e, s.id, s.event_rect)
		// Keys which were not used by the focused child, or by the focused header of a grid.
		if _, is_key := e.kind.(Key_Event); is_key && !e.handled do matches = focus_is_inside(s.outer, e.target)
		if !matches do continue

		switch ev in e.kind {
		case Mouse_Event:
			#partial switch ev.action {
			case .Focus:
				e.handled = true
				focus_set(s.id, &e)
			case .Press:
				if !button_is_touch(ev.button) do break
				e.handled = true
				mouse_capture(s, &e)
			case .Motion:
				if !button_is_touch(ev.button) do break
				e.handled = true
				// The finger was pressed over a child, which then ended its capture.
				if e.target != s.id do mouse_capture(s, &e)
				scroll_by_finger(s, ev.delta)
			}
		case Wheel_Event:
			// At the end of the content the event is left for the outer area.
			if scroll_by_user(info, f64(ev.amount), ev.dir) != 0 do e.handled = true
		case Key_Event:
			// Keys with other modifiers are left for shortcuts of the application.
			if ev.action == .Up || !(ev.mods <= {.Left_Shift, .Right_Shift}) do break
			STEP :: 20
			dir := Direction.Vertical
			amount: f32
			#partial switch ev.key {
			case .Up:
				amount = -STEP
			case .Down:
				amount = STEP
			case .Left:
				dir, amount = .Horizontal, -STEP
			case .Right:
				dir, amount = .Horizontal, STEP
			case .Page_Up:
				amount = -info.viewport_size.h
			case .Page_Down:
				amount = info.viewport_size.h
			}
			if amount == 0 || scroll_max(info^, dir) == 0 do break
			e.handled = true
			scroll_by_user(info, f64(amount), dir)
		case Text_Event:
		}
	}

	finger_down := false
	for pointer in w.pointers do finger_down ||= pointer.pressed
	seconds := f32(time.duration_seconds(w.frame_delta))
	for dir in Direction {
		axis := axis_index(dir)
		offset, velocity := &info.offset[axis], &info.velocity[axis]
		if !finger_down && velocity^ != 0 {
			// It brakes harder when it is slower.
			damping := math.lerp(f32(0.0001), 0.7, min(1, abs(velocity^) / 50))
			velocity^ *= math.pow(damping, seconds)
			if abs(velocity^) > 1 {
				moved := velocity^ * 50 * seconds
				offset^ += f64(moved)
				info.user_scroll[axis] += moved
				refresh()
			} else {
				velocity^ = 0
			}
		}

		// Return back from the space outside of the content.
		inside := clamp(offset^, 0, scroll_max(info^, dir))
		outside := offset^ - inside
		if outside == 0 do continue
		MAX_OUTSIDE :: 20
		distance := min(abs(outside), MAX_OUTSIDE)
		if !finger_down {
			distance = max(0, distance - 250 * f64(seconds))
			refresh()
		}
		velocity^ = 0
		offset^ = inside + math.sign(outside) * distance
	}

	// The locked child no longer exists, so nothing was visible in this frame.
	if s.locked != nil do refresh()
	data_set(s.id, "_first_visible", s.first_visible)

	min_size := options_pad_size(s.options, size_max(s.next_size, SCROLL_AREA_MIN_SIZE))
	if s.modes[.Horizontal] != .Given do s.min_size.w = min_size.w
	if s.modes[.Vertical] != .Given do s.min_size.h = min_size.h
	widget_finish(s)
	parent_reset(s)

	if knob, ok := s.knobs[.Horizontal].?; ok do rect_fill(knob.r, knob.corners, knob.color, fade = 1)
	box_end(s.inner)
	if knob, ok := s.knobs[.Vertical].?; ok do rect_fill(knob.r, knob.corners, knob.color, fade = 1)
	box_end(s.outer)
}

// Scrolls all areas around the current place in the code, so that the rect is visible. It can be outside of
// the clipping rect. When it is larger than the area, at least the area is filled by it. Areas outside of the current
// subwindow are not scrolled.
scroll_to_rect :: proc(r: Rect_Physical) {
	r := r
	for wd := parent_get(); wd != nil && !wd.subwindow; wd = wd.parent {
		if wd.procs != &scroll_area_procs do continue
		s := container_of(wd, Scroll_Area_Widget, "wd")
		// Positions are not known yet.
		if s.locked != nil do return
		// Outer areas should show the same rect at its new position.
		r = scroll_area_show(s, r)
		if rect_empty(r) do return
	}
}

// Like scroll_to_rect, but only for one area. Returns which part of the rect will be visible and where.
@(private)
scroll_area_show :: proc(s: ^Scroll_Area_Widget, r: Rect_Physical) -> Rect_Physical {
	r := r
	rs := widget_rect_scale(s, .Content)
	for dir in Direction {
		if s.modes[dir] == .None do continue
		axis := axis_index(dir)
		before := rect_top_left(rs.r)[axis] - rect_top_left(r)[axis]
		after := rect_bottom_right(r)[axis] - rect_bottom_right(rs.r)[axis]
		amount := max(0, min(after, -before)) - max(0, min(before, -after))
		if amount == 0 do continue
		moved := scroll_by_user(s.info, f64(amount / rs.s), dir) * rs.s
		if dir == .Vertical {
			r.y -= moved
		} else {
			r.x -= moved
		}
	}
	return rect_intersect(r, rs.r)
}

// Scrolls the area around the current place in the code when the user drags something and pos is outside of the area.
// It ends when all of r was shown. Call it in every frame during dragging. Areas outside of the current subwindow
// are not scrolled.
//
// With edge it scrolls also when pos is inside, but closer to the end of the area. It is in logical units.
scroll_drag :: proc(pos: Point_Physical, r: Rect_Physical, edge: f32 = 0) {
	SPEED :: 200 // Logical units per second.
	// The time includes waiting for events, so the first step could be too long.
	step := SPEED * min(f32(time.duration_seconds(current_window().frame_delta)), 0.05)
	for wd := parent_get(); wd != nil && !wd.subwindow; wd = wd.parent {
		if wd.procs != &scroll_area_procs do continue
		s := container_of(wd, Scroll_Area_Widget, "wd")
		visible := widget_rect_scale(s, .Content).r
		scrolled := false
		for dir in Direction {
			if s.modes[dir] == .None do continue
			axis := axis_index(dir)
			start, end := rect_top_left(visible)[axis], rect_bottom_right(visible)[axis]
			// Most of a small area must stay usable.
			inset := min(edge * s.rect_scale.s, (end - start) / 4)
			amount: f32
			if pos[axis] <= start + inset && rect_top_left(r)[axis] < start do amount = -step
			if pos[axis] >= end - inset && rect_bottom_right(r)[axis] > end do amount = step
			if amount != 0 && scroll_by_user(s.info, f64(amount), dir) != 0 do scrolled = true
		}
		if scrolled do return
	}
}

@(private = "file")
scroll_by_finger :: proc(s: ^Scroll_Area_Widget, delta: Point_Physical) {
	s := s
	for s != nil {
		outer: ^Scroll_Area_Widget
		for wd := s.parent; wd != nil && outer == nil && !wd.subwindow; wd = wd.parent {
			if wd.procs == &scroll_area_procs do outer = container_of(wd, Scroll_Area_Widget, "wd")
		}
		// The outer area scrolls when this one cannot scroll in the main direction of the movement. Small movements
		// in the other direction are common, so they do not matter.
		stuck := false
		for dir in Direction {
			axis := axis_index(dir)
			amount := -delta[axis] / s.rect_scale.s
			offset, maximum := s.info.offset[axis], scroll_max(s.info^, dir)
			can_scroll := (amount < 0 && offset > 0) || (amount > 0 && offset < maximum)
			if can_scroll || (outer == nil && maximum > 0) {
				// It can go outside of the content.
				s.info.offset[axis] += f64(amount)
				s.info.user_scroll[axis] += amount
				s.info.velocity[axis] = amount
				refresh()
			} else if abs(delta[axis]) > abs(delta[1 - axis]) {
				stuck = true
			}
		}
		if !stuck do return
		s = outer
	}
}

@(private)
scroll_area_rect_for :: proc(widget: ^Widget_Data, id: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	s := container_of(widget, Scroll_Area_Widget, "wd")
	if s.grid != nil do parents_error(s, "Only headers and cells can be directly in grid. Parents:")
	if s.seen_expanded {
		parents_error(s, "Widget is after an expanded one, which has all the remaining space. Parents:")
	}
	if expand == .Vertical || expand == .Both do s.seen_expanded = true

	viewport, virtual := s.info.viewport_size, s.info.virtual_size
	available := Rect{0, s.next_size.h, viewport.w, max(0, viewport.h - s.next_size.h)}
	switch s.modes[.Vertical] {
	case .None:
	case .Auto:
		available.h = max(available.h, min_size.h)
	case .Given:
		available.h = f32(max(0, virtual.h - f64(s.next_size.h)))
	}
	switch s.modes[.Horizontal] {
	case .None:
	case .Auto:
		available.w = max(available.w, min_size.w)
	case .Given:
		available.w = f32(virtual.w)
	}
	placed := place_in(available, min_size, expand, gravity)

	if locked, ok := s.locked.?; ok && locked.id == id {
		s.locked = nil
		scrolled := s.frame_offset.y - locked.frame_offset
		s.frame_offset.y = f64(placed.y + locked.hidden) + scrolled
		s.info.offset.y = s.frame_offset.y
	}
	if s.locked == nil && s.first_visible == nil && s.frame_offset.y < f64(placed.y + placed.h) {
		s.first_visible = Scroll_First_Visible{id, f32(s.frame_offset.y - f64(placed.y)), s.frame_offset.y}
	}
	return placed
}

@(private)
scroll_area_screen_rect_scale :: proc(widget: ^Widget_Data, r: Rect) -> Rect_Scale {
	s := container_of(widget, Scroll_Area_Widget, "wd")
	content := widget_rect_scale(widget, .Content)
	if s.locked != nil {
		// Hide children before the locked one, because their positions are not known.
		FAR_AWAY :: 10000
		return rect_to_rect_scale(content, {FAR_AWAY, FAR_AWAY, r.w, r.h})
	}
	x, y := f32(f64(r.x) - s.frame_offset.x), f32(f64(r.y) - s.frame_offset.y)
	return rect_to_rect_scale(content, {x, y, r.w, r.h})
}

@(private)
scroll_area_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	s := container_of(widget, Scroll_Area_Widget, "wd")
	s.next_size = {max(s.next_size.w, size.w), s.next_size.h + size.h}
}
