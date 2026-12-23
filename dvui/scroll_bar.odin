package dvui

import "base:runtime"

Scroll_Bar_Init :: struct {
	dir: Direction,
}

// Thickness without padding.
SCROLL_BAR_SIZE :: 10

@(private)
Scroll_Bar_Knob :: struct {
	r:       Rect_Physical,
	corners: Corner_Rect_Physical,
	color:   Color,
}

// Shows the position and lets the user change it. A widget with scroll_area already has it.
scroll_bar :: proc(info: ^Scroll_Info, init: Scroll_Bar_Init = {}, opts: Options = {}, loc := #caller_location) {
	knob := scroll_bar_process(info, init, 0, opts, loc)
	rect_fill(knob.r, knob.corners, knob.color, fade = 1)
}

// Does everything except drawing. Clicking gives keyboard focus to focus_id when it is not zero.
@(private)
scroll_bar_process :: proc(
	info: ^Scroll_Info,
	init: Scroll_Bar_Init,
	focus_id: Id,
	opts: Options,
	loc: runtime.Source_Code_Location,
) -> Scroll_Bar_Knob {
	defaults := Options {
		name             = "Scroll_Bar",
		min_size_content = Size{SCROLL_BAR_SIZE, SCROLL_BAR_SIZE},
	}
	wd := widget_init(options_override(defaults, opts), loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	defer widget_finish(&wd)

	MIN_KNOB_LENGTH :: 20
	knob := widget_rect(&wd, .Content)
	offset, visible := scroll_fractions(info^, init.dir)
	switch init.dir {
	case .Vertical:
		length := min(knob.h, max(MIN_KNOB_LENGTH, knob.h * visible))
		knob.y += (knob.h - length) * offset
		knob.h = length
	case .Horizontal:
		length := min(knob.w, max(MIN_KNOB_LENGTH, knob.w * visible))
		knob.x += (knob.w - length) * offset
		knob.w = length
	}

	axis := axis_index(init.dir)
	bar := widget_rect_scale(&wd, .Content)
	knob_rs := screen_rect_scale(wd.parent, knob)
	center := rect_center(knob_rs.r)[axis]
	half := (knob_rs.r.h if init.dir == .Vertical else knob_rs.r.w) / 2
	// Between the center of the knob and the place where the user holds it.
	grab_offset := data_get(wd.id, "_grab_offset", f32) or_else 0
	hovered := false
	for &e in events() {
		if !event_match(&e, &wd) do continue
		#partial switch ev in e.kind {
		case Mouse_Event:
			switch ev.action {
			case .Focus:
				if focus_id == 0 do break
				e.handled = true
				focus_set(focus_id, &e)
			case .Press:
				if !button_is_primary(ev.button) do break
				e.handled = true
				if rect_contains(knob_rs.r, ev.pos) {
					grab_offset = ev.pos[axis] - center
					data_set(wd.id, "_grab_offset", grab_offset)
					mouse_capture(&wd, &e)
				} else {
					pages := f32(-1 if ev.pos[axis] < center else 1)
					size := info.viewport_size.h if init.dir == .Vertical else info.viewport_size.w
					scroll_by_user(info, pages * size, init.dir)
				}
			case .Release:
				if !button_is_primary(ev.button) || e.target != wd.id do break
				e.handled = true
				mouse_release(&e)
			case .Motion:
				if e.target != wd.id do break
				e.handled = true
				start := rect_top_left(bar.r)[axis] + half
				end := rect_bottom_right(bar.r)[axis] - half
				if end <= start do break
				wanted := (ev.pos[axis] - grab_offset - start) / (end - start) * scroll_max(info^, init.dir)
				scroll_by_user(info, wanted - info.offset[axis], init.dir)
			case .Position:
				hovered = true
				cursor_set(.Arrow)
			}
		case Wheel_Event:
			// The common vertical wheel is useful over a horizontal bar too.
			if ev.dir == .Horizontal && init.dir == .Vertical do break
			e.handled = true
			scroll_by_user(info, ev.amount, init.dir)
		}
	}

	text := options_color(wd.options, .Text)
	opacity := 0.5 - 0.2 * hover_fade(wd.id, hovered)
	if mouse_captured(wd.id) do opacity = 0.3
	corners := corner_rect_finalize(corner_rect_all(100), options_theme(wd.options).corner)
	return {
		rect_inset_all(knob_rs.r, 2 * knob_rs.s),
		corner_rect_to_physical(corners, knob_rs.s),
		color_opacity(text, opacity),
	}
}
