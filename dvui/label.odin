package dvui

import "core:fmt"
import "core:math"
import "core:strings"

Label_Init :: struct {
	align:       Gravity, // Position of the text when the label is larger. Also aligns shorter lines.
	no_ellipsis: bool, // Do not end lines which are too long with "...". Rotated text never does it.
}

// Shows text which can have more lines.
label :: proc(text: string, init: Label_Init = {}, opts: Options = {}, loc := #caller_location) {
	o := options_override({name = "Label", padding = rect_all(6)}, opts)
	font := options_font(o)
	text_size := font_text_size(font, text)
	rotation := o.rotation.? or_else 0
	sin, cos := math.sincos(rotation)
	size := Size {
		text_size.w * abs(cos) + text_size.h * abs(sin),
		text_size.w * abs(sin) + text_size.h * abs(cos),
	}
	o.min_size_content = size_max(size, o.min_size_content.? or_else {})

	wd := widget_init(o, loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	defer widget_finish(&wd)
	if !widget_visible(&wd) do return

	content := widget_rect(&wd, .Content)
	color := options_color(o, .Text)
	rs := screen_rect_scale(wd.parent, place_in(content, size, .None, init.align))

	if rotation != 0 {
		center := rect_center(rs.r)
		y: f32
		rest := text
		for line in strings.split_iterator(&rest, "\n") {
			line_size := font_text_size(font, line)
			// Position in text which is not rotated, relative to its center.
			d := Point{(text_size.w - line_size.w) * init.align.x, y} - Point{text_size.w, text_size.h} / 2
			d *= rs.s
			pos := center + {d.x * cos - d.y * sin, d.x * sin + d.y * cos}
			render_text(font, line, rs, color, pos, rotation = rotation)
			y += line_size.h * font.line_height_factor
		}
		return
	}

	// Some capital letters with diacritics, for example Ů, are higher than the line. Do not cut them off when
	// the label has enough space.
	clip_rect := rs.r
	if size.h <= content.h + 0.001 do clip_rect.y, clip_rect.h = clip_get().y, clip_get().h
	previous_clip := clip(clip_rect)
	defer clip_set(previous_clip)
	y: f32
	rest := text
	for line in strings.split_iterator(&rest, "\n") {
		ELLIPSIS :: "..."
		line := line
		line_size := font_text_size(font, line)
		x := (content.w - line_size.w) * init.align.x
		// The tolerance is for labels which are exactly as wide as their text.
		too_long := line_size.w > content.w + 0.001
		if too_long {
			x = 0
			if !init.no_ellipsis {
				end: int
				ellipsis_width := font_text_size(font, ELLIPSIS).w
				line_size, end, _ = font_text_size_line(font, line, content.w - ellipsis_width)
				line = line[:end]
			}
		}
		line_rs := screen_rect_scale(wd.parent, {content.x + x, content.y, line_size.w, line_size.h})
		line_rs.r.y = rs.r.y + y
		render_text(font, line, line_rs, color)
		if too_long && !init.no_ellipsis {
			line_rs.r.x += line_rs.r.w
			line_rs.r.w = rs.r.w
			render_text(font, ELLIPSIS, line_rs, color)
		}
		y += line_size.h * font.line_height_factor * rs.s
	}
}

// Like label, but formats text as procedures from core:fmt do.
labelf :: proc(format: string, args: ..any, init: Label_Init = {}, opts: Options = {}, loc := #caller_location) {
	label(fmt.aprintf(format, ..args, allocator = frame_allocator()), init, opts, loc)
}
