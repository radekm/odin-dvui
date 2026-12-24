package dvui

import "base:runtime"

Flexbox_Justify :: enum {
	Center, // All rows together are in the middle, each of them starts at the same position.
	Start,
}

Flexbox_Init :: struct {
	justify_content: Flexbox_Justify,
	// How much children overlap the previous one in the row and the previous row. Use the width of the border
	// to have only one border between children.
	border_collapse: Point,
}

Flexbox_Widget :: struct {
	using wd:           Widget_Data,
	init:               Flexbox_Init,
	// Position of the current child. After its end col is already larger by one.
	row, col:           int,
	pos:                Point, // Where the next child starts if it fits into the row.
	row_size:           Size,
	widest_row:         f32,
	previous_widest:    Maybe(f32), // Widest row in the previous frame.
	single_row_width:   f32, // How wide it would be if all children were in one row.
	previous_clip_rect: Rect_Physical,
}

@(private)
flexbox_procs := Widget_Procs {
	rect_for           = flexbox_rect_for,
	min_size_for_child = flexbox_min_size_for_child,
}

// Places children next to each other and starts a new row when the next one does not fit:
//
//     if dvui.flexbox({justify_content = .Start}, {expand = .Horizontal}) {
//         for tag, i in tags do if dvui.button(tag, opts = {id_extra = i}) do remove(tag)
//     }
//
// - Children have their minimal size, their expand and gravity are ignored.
// - It wants to be wide enough for a single row.
@(require_results)
@(deferred_in = flexbox_end_of_block)
flexbox :: proc(init: Flexbox_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = flexbox_begin(init, opts, loc)
	return true
}

@(private)
flexbox_end_of_block :: proc(_: Flexbox_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&flexbox_procs, loc); wd != nil do flexbox_end(container_of(wd, Flexbox_Widget, "wd"))
}

// Like flexbox, but it must be ended by flexbox_end. Useful for reading row and col.
@(require_results)
flexbox_begin :: proc(init: Flexbox_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Flexbox_Widget {
	f := new(Flexbox_Widget, frame_allocator())
	f.wd = widget_init(options_override({name = "Flexbox"}, opts), &flexbox_procs, loc)
	f.init = init
	if widest, ok := data_get(f.id, "_widest_row", f32); ok do f.previous_widest = widest
	widget_register(f)
	widget_draw_background(f)
	parent_set(f)
	f.previous_clip_rect = clip(widget_rect_scale(f, .Content).r)
	return f
}

flexbox_end :: proc(f: ^Flexbox_Widget) {
	clip_set(f.previous_clip_rect)
	// Children were centered according to the previous frame.
	if f.init.justify_content == .Center && f.widest_row != f.previous_widest do refresh()
	data_set(f.id, "_widest_row", f.widest_row)
	size := Size{f.single_row_width, f.pos.y + f.row_size.h}
	f.min_size = size_max(f.min_size, options_pad_size(f.options, size))
	widget_finish(f)
	parent_reset(f)
}

@(private = "file")
flexbox_rect_for :: proc(widget: ^Widget_Data, _: Id, min_size: Size, _: Expand, _: Gravity) -> Rect {
	f := container_of(widget, Flexbox_Widget, "wd")
	content_width := widget_rect(f, .Content).w
	width := content_width
	if width == 0 {
		// It is probably the first frame, so guess the width to have a reasonable height.
		width = (f.options.min_size_content.? or_else {}).w
		if width == 0 do width = 500
	}

	// The tolerance is for rounding errors when the width is exactly for a single row.
	if f.pos.x > 0 && f.pos.x + min_size.w > width + 0.01 {
		f.pos = {0, f.pos.y + f.row_size.h - f.init.border_collapse.y}
		f.row_size = {}
		f.row += 1
		f.col = 0
	}
	f.row_size.h = max(f.row_size.h, min_size.h)

	r := Rect{f.pos.x, f.pos.y, min(min_size.w, width), min_size.h}
	if widest, ok := f.previous_widest.?; ok && f.init.justify_content == .Center {
		r.x += max(0, content_width - widest) / 2
	}
	f.pos.x += min_size.w - f.init.border_collapse.x
	return r
}

@(private = "file")
flexbox_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	f := container_of(widget, Flexbox_Widget, "wd")
	collapse := f.init.border_collapse.x
	f.row_size.w += size.w - (collapse if f.col > 0 else 0)
	f.widest_row = max(f.widest_row, f.row_size.w)
	f.single_row_width += size.w - (collapse if f.row > 0 || f.col > 0 else 0)
	f.col += 1
}
