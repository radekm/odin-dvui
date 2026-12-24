package dvui

import "base:runtime"

Overlay_Widget :: struct {
	using wd: Widget_Data,
}

@(private)
overlay_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		return place_in(rect_just_size(widget_rect(widget, .Content)), min_size, expand, gravity)
	},
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		widget.min_size = size_max(widget.min_size, options_pad_size(widget.options, size))
	},
}

// Places each child into its whole content, so they can overlap. Later children are over the previous ones:
//
//     if dvui.overlay() {
//         dvui.image(photo)
//         dvui.label("New", opts = {gravity_x = 1, background = true})
//     }
@(require_results)
@(deferred_in = overlay_end_of_block)
overlay :: proc(opts: Options = {}, loc := #caller_location) -> bool {
	_ = overlay_begin(opts, loc)
	return true
}

@(private)
overlay_end_of_block :: proc(_: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&overlay_procs, loc); wd != nil do overlay_end(container_of(wd, Overlay_Widget, "wd"))
}

// Like overlay, but it must be ended by overlay_end.
@(require_results)
overlay_begin :: proc(opts: Options = {}, loc := #caller_location) -> ^Overlay_Widget {
	o := new(Overlay_Widget, frame_allocator())
	o.wd = widget_init(options_override({name = "Overlay"}, opts), &overlay_procs, loc)
	widget_register(o)
	widget_draw_background(o)
	parent_set(o)
	return o
}

overlay_end :: proc(o: ^Overlay_Widget) {
	widget_finish(o)
	parent_reset(o)
}
