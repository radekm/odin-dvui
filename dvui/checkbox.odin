package dvui

import "core:math"

Checkbox_Init :: struct {
	disabled: bool, // It is grayed and ignores all events.
}

// Box which can be checked. Clicking it or its text changes the value. Returns whether the value changed.
checkbox :: proc(
	value: ^bool,
	text := "",
	init: Checkbox_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) {
	mark_and_text(value^, false, text, init.disabled, options_override({name = "Checkbox"}, opts), loc) or_return
	value^ = !value^
	return true
}

Radio_Init :: struct {
	disabled: bool, // It is grayed and ignores all events.
}

// One of more choices. Returns whether it was clicked or chosen by an arrow in radio_group:
//
//     if dvui.radio_group() {
//         if dvui.radio(size == .Small, "Small") do size = .Small
//         if dvui.radio(size == .Large, "Large") do size = .Large
//     }
radio :: proc(
	active: bool,
	text := "",
	init: Radio_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	clicked: bool,
) {
	return mark_and_text(active, true, text, init.disabled, options_override({name = "Radio"}, opts), loc)
}

@(private = "file")
mark_and_text :: proc(
	active, is_radio: bool,
	text: string,
	disabled: bool,
	opts: Options,
	loc := #caller_location,
) -> (
	clicked: bool,
) {
	PADDING :: 6
	o := options_override({corners = corner_rect_all(2), padding = rect_all(PADDING)}, opts)
	if disabled do o = options_disabled(o)
	b := box_begin({dir = .Horizontal}, o, loc)
	defer box_end(b)
	hovered: bool
	if !disabled {
		tab_index_set(b)
		clicked, hovered = widget_clicked(b)
	}
	if group := current_window().focus_group; is_radio && !disabled && group != nil && group.radio {
		if group.chosen == b.id && !clicked {
			clicked = true
			refresh()
		}
		if active || clicked do group.active = b.id
	}

	mark: Widget_Data
	size := size_all(font_text_height(options_font(b.options)))
	spacer({min_size_content = size, gravity_y = 0.5, data_out = &mark})
	if text != "" {
		spacer({min_size_content = Size{PADDING, 0}})
		label(text, opts = options_override(options_strip(b.options), {gravity_y = 0.5}))
	}
	if !widget_visible(b) do return

	// Show the new state immediately.
	active := active
	if clicked do active = is_radio || !active

	rs := mark.rect_scale
	if current_window().snap_to_pixels {
		rs.r = {math.round(rs.r.x), math.round(rs.r.y), math.round(rs.r.w), math.round(rs.r.h)}
	}
	corners := corner_rect_to_physical(b.options.corners.?, rs.s)
	if is_radio do corners = corner_rect_to_physical(corner_rect_all(1000, .Round), 1)
	rect_fill(rs.r, corners, options_paint(b.options, .Border), fade = 1)
	if focused_id() == b.id && !disabled do rect_stroke(rs.r, corners, focus_color(b), 2 * rs.s)

	o = b.options
	if active {
		o.style = .Highlight
		if disabled do o.color_fill = color_average(options_color(o, .Fill), options_color(b.options, .Fill))
	}
	fill := paint_lerp(options_paint(o, .Fill), options_paint(o, .Fill_Hover), hover_fade(b.id, hovered))
	if mouse_captured(b.id) && !disabled do fill = options_paint(o, .Fill_Press)
	r := rect_inset_all(rs.r, 0.5 * rs.s if active else rs.s)
	rect_fill(r, corners, fill, fade = 1)
	if !active do return

	color := options_paint(o, .Text)
	path: Path
	if is_radio {
		path_add_point(&path, rect_center(rs.r))
		path_stroke({path}, color, 2 * max(1, rs.r.w / 6), end_cap = .Round)
		return
	}
	padding := max(1, r.w / 6)
	thickness := max(1, r.w / 5)
	mark_size := r.w - thickness / 2 - 2 * padding
	third := mark_size / 3
	bottom := rect_top_left(r) + padding + thickness / 4 + {third, mark_size - third / 2}
	width := thickness / 1.5 + 0.5
	cap := width / 2 / math.SQRT_TWO // Square ends are longer by half of the width.
	path_add_point(&path, bottom - third - cap)
	path_add_point(&path, bottom)
	path_add_point(&path, bottom + (2 * third + cap) * Point_Physical{1, -1})
	path_stroke({path}, color, width, end_cap = .Square)
	return
}
