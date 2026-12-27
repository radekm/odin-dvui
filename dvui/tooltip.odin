package dvui

import "base:runtime"
import "core:time"

Tooltip_Init :: struct {
	// The tooltip is shown when the mouse is there. Nil means the previous widget in the same parent. Nothing is shown
	// when it is empty.
	rect:        Maybe(Rect_Physical),
	position:    Tooltip_Position, // Ignored when options have rect.
	interactive: bool, // The mouse can move into the tooltip and use widgets in it.
	delay:       Maybe(time.Duration), // Nil means the setting from Window.
}

Tooltip_Position :: enum {
	Below, // Or above when there is not enough space.
	Right, // Or to the left when there is not enough space.
	Mouse, // Where the mouse or finger was when the tooltip appeared.
}

Floating_Tooltip :: struct {
	using stack:    Stack_Widget,
	previous:       Subwindow_Previous,
	state:          ^Tooltip_State,
	previous_alpha: f32,
}

// Exists only when the mouse is over the widget or its interactive tooltip, or when a finger has shown the tooltip.
@(private)
Tooltip_State :: struct {
	start:     time.Duration, // When the mouse came. In the same time as frame_time in Window.
	mouse:     Point_Physical, // Its last position before the tooltip appeared.
	touch:     bool, // Shown by a finger, so the position of the mouse does not matter.
	hide_at:   time.Duration, // When it disappears after a touch. Zero while the finger is down and when interactive.
	soon:      bool, // It appears without the delay.
	dismissed: bool, // The user has pressed a button of the mouse over the widget.
	shown:     bool,
	measured:  bool, // The size is known, so the user can see the tooltip.
	frames:    int, // In which the tooltip was measured.
}

@(private)
floating_tooltip_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

// Shows text when the mouse stays over the previous widget or when the user holds a finger there:
//
//     if dvui.button("Save") do save()
//     dvui.tooltip("Writes changes to the disk")
//
// Long text is broken into lines, set max_size_content to change the width. See floating_tooltip for other content.
tooltip :: proc(text: string, init: Tooltip_Init = {}, opts: Options = {}, loc := #caller_location) {
	defaults := Options {
		padding          = rect_all(6),
		max_size_content = Size{400, UNLIMITED},
	}
	o := options_override(defaults, options_edited(opts, loc))
	f := floating_tooltip_begin(init, o, loc)
	if f == nil do return
	tl := text_layout_begin({}, options_strip(o))
	text_add(text)
	text_layout_end(tl)
	floating_tooltip_end(f)
}

// Tooltip with any content:
//
//     dvui.label("Disk")
//     if dvui.floating_tooltip({interactive = true}) {
//         dvui.label("Almost full")
//         if dvui.button("Clean") do clean()
//     }
//
// - It disappears when the mouse leaves the widget or when the user presses a button over it. Then the mouse must leave
//   and return to show it again.
// - After another tooltip it appears without the delay.
// - A finger must be held on the widget. The tooltip then stays for a moment after releasing it. An interactive one
//   stays until the user taps elsewhere.
// - It does not take keyboard focus when it appears, but its widgets can get it.
// - Tooltips can be nested. The outer one must be interactive.
@(require_results)
@(deferred_in_out = floating_tooltip_end_of_block)
floating_tooltip :: proc(init: Tooltip_Init = {}, opts: Options = {}, loc := #caller_location) -> (shown: bool) {
	return floating_tooltip_begin(init, opts, loc) != nil
}

@(private)
floating_tooltip_end_of_block :: proc(_: Tooltip_Init, _: Options, loc: runtime.Source_Code_Location, shown: bool) {
	if !shown do return
	if wd := parent_find(&floating_tooltip_procs, loc); wd != nil {
		floating_tooltip_end(container_of(wd, Floating_Tooltip, "wd"))
	}
}

// Like floating_tooltip, but it must be ended by floating_tooltip_end unless the result is nil.
@(require_results)
floating_tooltip_begin :: proc(
	init: Tooltip_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Tooltip {
	w := current_window()
	parent := parent_get()
	area, has_area := init.rect.?
	if !has_area {
		child, has_child := parent.last_child.?
		area, has_area = child.rect, has_child
	}
	if !has_area {
		parents_error(parent, "Tooltip has no widget before it. Set rect in its settings. Parents:")
		return nil
	}

	// Children are as large as if they were directly in the parent.
	own := Rect_Scale{w.rect_pixels, screen_rect_scale(parent, {}).s}
	if own.s <= 0 do own.s = w.rect_scale.s
	defaults := Options {
		name       = "Tooltip",
		style      = .Content,
		border     = rect_all(1),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
	}
	options := options_override(defaults, opts)
	wanted, has_rect := opts.rect.?
	options.rect = rect_scale(wanted, w.rect_scale.s / own.s, Rect)
	wd := widget_init(options, &floating_tooltip_procs, loc)
	if wd.duplicate do error_outline(area)

	state := data_get_ptr(wd.id, "_tooltip", Tooltip_State)
	if init.interactive && state != nil && state.shown {
		// Rounding can make a gap between the area and the tooltip.
		area = rect_outset_all(area, 1)
	}
	hovered, pressed := false, false
	mouse: Point_Physical
	for &e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		#partial switch ev.action {
		case .Press:
			// The widget has already handled it.
			if e.subwindow != w.current_subwindow.id do break
			if rect_contains(area, ev.pos) && rect_contains(input_clip_get(), ev.pos) do pressed = true
		case .Position:
			if button_is_touch(ev.button) do break
			mouse = ev.pos
			hovered = !rect_empty(area) && event_match(&e, wd.id, area)
			if init.interactive && state != nil && state.shown {
				hovered ||= id_is_inside(e.subwindow, wd.id) || id_is_inside(e.target, wd.id)
			}
		}
	}
	if pos, held := finger_held(wd.id, area, last = true); held {
		data_remove(wd.id, "_tooltip")
		state = data_get_ptr_default(wd.id, "_tooltip", Tooltip_State{mouse = pos, touch = true, shown = true})
		refresh()
	}
	if state != nil && state.touch {
		hovered = !rect_empty(rect_intersect(area, input_clip_get()))
		pressed = false
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if ev.action == .Press && !id_is_inside(e.subwindow, wd.id) do hovered = false
			if e.target != wd.id || ev.action == .Position do continue
			e.handled = true
			if ev.action == .Release do mouse_release(&e)
		}
		if !init.interactive && !mouse_captured(wd.id) {
			if state.hide_at == 0 do state.hide_at = w.frame_time + 1500 * time.Millisecond
			left := state.hide_at - w.frame_time
			if left > 0 do widget_timer_start(wd.id, left)
			else do hovered = false
		}
	}
	if !hovered {
		if state != nil {
			animation_stop(wd.id, WIDGET_TIMER)
			data_remove(wd.id, "_tooltip")
			refresh() // The stopped timer could belong to a finger which is held now.
		}
		return nil
	}
	if state == nil {
		soon := w.frame_time < w.tooltip_soon_until
		state = data_get_ptr_default(wd.id, "_tooltip", Tooltip_State{start = w.frame_time, soon = soon})
	}
	if pressed do state.dismissed = true
	if state.dismissed {
		animation_stop(wd.id, WIDGET_TIMER)
		return nil
	}
	if !state.shown {
		state.mouse = mouse
		left := state.start + (init.delay.? or_else w.tooltip_delay) - w.frame_time
		if left > 0 && !state.soon {
			widget_timer_start(wd.id, left)
			return nil
		}
		state.shown = true
	}
	w.tooltip_shown = true

	f := new(Floating_Tooltip, frame_allocator())
	f.wd = wd
	f.state = state
	if !has_rect {
		screen, spawner := rect_from_physical(own, own.r), rect_from_physical(own, area)
		switch init.position {
		case .Below, .Right:
			f.rect = rect_from_point_size(rect_top_left(spawner), rect_size(f.rect))
			avoid := Place_Avoid.Vertical if init.position == .Below else .Horizontal
			if above := spawner.y - f.rect.h; state.touch && above >= 0 {
				// The finger would cover it elsewhere.
				f.rect.y = above
				avoid = .None
			}
			f.rect = place_on_screen(screen, spawner, f.rect, avoid)
		case .Mouse:
			distance := f32(30 if state.touch else 10)
			pos := point_from_physical(own, state.mouse)
			f.rect.x = pos.x + distance
			f.rect.y = pos.y - distance - f.rect.h
			f.rect = place_on_screen(screen, {}, f.rect)
		}
		f.rect = rect_snap_position(f.rect, own.s)
	}

	f.previous = subwindow_begin(f, {ignore_mouse = !init.interactive})
	f.previous_alpha = w.alpha
	if state.measured {
		_ = alpha(state_fade(f.id, "_tooltip_fade", true, 0 if state.soon else w.fade_duration))
	} else {
		w.current_subwindow.rect = {}
		clip_set({})
	}
	widget_draw_background(f)
	parent_set(f)
	return f
}

floating_tooltip_end :: proc(f: ^Floating_Tooltip) {
	alpha_set(f.previous_alpha)
	previous_size := min_size_get(f.id)
	widget_finish(f)
	if state := f.state; !state.measured {
		// Broken lines change the height again. Do not wait forever for content which changes in every frame.
		state.frames += 1
		state.measured = previous_size == f.min_size || state.frames == 4
		refresh()
	}
	parent_reset(f)
	subwindow_end(f.previous)
}
