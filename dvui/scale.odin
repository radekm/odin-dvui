package dvui

import "base:runtime"

Scale_Widget :: struct {
	using stack: Stack_Widget,
	factor:      f32,
}

@(private)
scale_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		s := container_of(widget, Scale_Widget, "wd")
		return basic_layout_rect_for(&s.layout, children_area(s), min_size, expand, gravity)
	},
	screen_rect_scale = proc(widget: ^Widget_Data, r: Rect) -> Rect_Scale {
		rs := widget_rect_scale(widget, .Content)
		rs.s *= container_of(widget, Scale_Widget, "wd").factor
		return rect_to_rect_scale(rs, r)
	},
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		s := container_of(widget, Scale_Widget, "wd")
		basic_layout_min_size_for_child(&s.layout, size)
		children := size_scale(s.layout.min_size_children, s.factor, Size)
		s.min_size = size_max(s.min_size, options_pad_size(s.options, children))
	},
}

// Makes everything inside larger or smaller, also subwindows. Children are placed below each other:
//
//     if dvui.scale(1.5, {expand = .Both}) {
//         dvui.label("Large")
//     }
//
// Its own margin, border and padding are not scaled. Use Window.zoom for the whole GUI. The factor is from 0.001 to
// 1000.
@(require_results)
@(deferred_in = scale_end_of_block)
scale :: proc(factor: f32, opts: Options = {}, loc := #caller_location) -> bool {
	_ = scale_begin(factor, opts, loc)
	return true
}

@(private)
scale_end_of_block :: proc(_: f32, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&scale_procs, loc); wd != nil do scale_end(container_of(wd, Scale_Widget, "wd"))
}

// Like scale, but it must be ended by scale_end.
@(require_results)
scale_begin :: proc(factor: f32, opts: Options = {}, loc := #caller_location) -> ^Scale_Widget {
	s := new(Scale_Widget, frame_allocator())
	s.wd = widget_init(options_override({name = "Scale"}, opts), &scale_procs, loc)
	// Widgets divide by the scale, so it must not be zero. NaN becomes the minimum.
	s.factor = min(factor, 1000) if factor > 0.001 else 0.001
	widget_register(s)
	widget_draw_background(s)
	parent_set(s)
	return s
}

scale_end :: proc(s: ^Scale_Widget) {
	widget_finish(s)
	parent_reset(s)
}
