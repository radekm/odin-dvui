package dvui

import "base:runtime"

@(private)
virtual_parent_procs := Widget_Procs {
	rect_for           = pass_rect_for,
	screen_rect_scale  = pass_screen_rect_scale,
	min_size_for_child = pass_min_size_for_child,
}

// Changes IDs of widgets inside, but not their layout. Useful for a procedure which makes more widgets without
// a common parent and is called more times from the same place:
//
//     for person, i in people {
//         if dvui.virtual_parent({id_extra = i}) do person_widgets(person)
//     }
//
// Only id_extra, name, tag and data_out are used from options.
@(require_results)
@(deferred_in = virtual_parent_end_of_block)
virtual_parent :: proc(opts: Options = {}, loc := #caller_location) -> bool {
	_ = virtual_parent_begin(opts, loc)
	return true
}

@(private)
virtual_parent_end_of_block :: proc(_: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&virtual_parent_procs, loc); wd != nil do virtual_parent_end(wd)
}

// Like virtual_parent, but it must be ended by virtual_parent_end.
@(require_results)
virtual_parent_begin :: proc(opts: Options = {}, loc := #caller_location) -> ^Widget_Data {
	opts := opts
	opts = options_edited(opts, loc)
	options := Options {
		id_extra = opts.id_extra,
		name     = opts.name if opts.name != "" else "Virtual_Parent",
		tag      = opts.tag,
		data_out = opts.data_out,
		rect     = children_area(parent_get()),
	}
	wd := new(Widget_Data, frame_allocator())
	wd^ = widget_init(options, &virtual_parent_procs, loc)
	widget_register(wd, scroll_when_focused = false)
	parent_set(wd)
	return wd
}

virtual_parent_end :: proc(wd: ^Widget_Data) {
	widget_finish(wd)
	parent_reset(wd)
}

// Procedures of widgets which do no layout. Their children are placed by the parent.

@(private)
pass_rect_for :: proc(widget: ^Widget_Data, id: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	return widget.parent.procs.rect_for(widget.parent, id, min_size, expand, gravity)
}

@(private)
pass_screen_rect_scale :: proc(widget: ^Widget_Data, r: Rect) -> Rect_Scale {
	return screen_rect_scale(widget.parent, r)
}

@(private)
pass_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	widget.parent.procs.min_size_for_child(widget.parent, size)
}
