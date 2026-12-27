package dvui

import "base:runtime"

// Box with a border and a title in it:
//
//     if dvui.group_box("Network") {
//         dvui.checkbox(&use_proxy, "Use a proxy")
//     }
//
// All sides of the border have the same width. When they are different in options, the largest one is used.
@(require_results)
@(deferred_in = group_box_end_of_block)
group_box :: proc(title: string, opts: Options = {}, loc := #caller_location) -> bool {
	_ = group_box_begin(title, opts, loc)
	return true
}

@(private)
group_box_end_of_block :: proc(_: string, _: Options, loc: runtime.Source_Code_Location) {
	box_end_of_block({}, {}, loc)
}

// Like group_box, but it must be ended by box_end.
@(require_results)
group_box_begin :: proc(title: string, opts: Options = {}, loc := #caller_location) -> ^Box_Widget {
	defaults := Options {
		name    = "Group_Box",
		margin  = rect_all(6),
		border  = rect_all(1),
		padding = rect_all(6),
		corners = corner_rect_all(3),
	}
	o := options_override(defaults, options_edited(opts, loc))
	sides := o.border.?
	border := max(sides.x, sides.y, sides.w, sides.h)
	o.border = rect_all(border)

	TITLE_PADDING :: 6
	title_size: Size
	if title != "" {
		title_size = font_text_size(options_font(o), title)
		title_size.w += 2 * TITLE_PADDING
	}
	// The title is in the middle of the border, so half of it is outside.
	half := max((title_size.h - border) / 2, 0)
	margin, padding := o.margin.?, o.padding.?
	margin.y += half
	padding.y += half
	o.margin, o.padding = margin, padding
	min_size := o.min_size_content.? or_else {}
	o.min_size_content = Size{max(min_size.w, title_size.w), min_size.h}

	b := box_register({}, o, loc)
	// The border is drawn later because it is interrupted by the title.
	background := b.wd
	background.options.margin = Rect{margin.x + border, margin.y + border, margin.w + border, margin.h + border}
	background.options.border = Rect{}
	widget_draw_background(&background)
	parent_set(b)

	content := widget_rect(b, .Content)
	title_width := min(title_size.w, content.w)
	if title_width > 0 {
		title_options := options_strip(o)
		title_options.rect = Rect{0, -padding.y - (border + title_size.h) / 2, title_width, title_size.h}
		title_options.padding = Rect{TITLE_PADDING, 0, TITLE_PADDING, 0}
		title_options.background = o.background
		title_options.corners = o.corners
		label(title, opts = title_options)
	}

	if border > 0 && widget_visible(b) {
		rs := widget_rect_scale(b, .Border)
		r := rect_inset_all(rs.r, border * rs.s / 2)
		corners := corner_rect_to_physical(b.options.corners.? or_else {}, rs.s)
		color := options_paint(o, .Border)
		if title_width > 0 {
			left := widget_rect_scale(b, .Content).r.x
			path: Path
			path_add_point(&path, {left, r.y})
			path_add_rect(&path, r, corners)
			path_add_point(&path, {left + title_width * rs.s, r.y})
			path_stroke({path}, color, border * rs.s)
		} else {
			rect_stroke(r, corners, color, border * rs.s)
		}
	}
	return b
}
