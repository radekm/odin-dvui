package dvui

import "base:runtime"
import "core:math"

Floating_Widget_Init :: struct {
	// Point next to which the widget is placed. The widget is moved or made smaller when it does not fit into
	// the operating system window. Nil means to use only rect from options.
	from:         Maybe(Point_Physical),
	// Where the widget is relative to from. Zero is to the left or above, one is to the right or below.
	// The default is {0.5, 0.5}, so from is in the middle.
	from_gravity: Maybe(Gravity),
	ignore_mouse: bool, // See Subwindow_Init.
	raisable:     bool, // See Subwindow_Init.
}

Floating_Widget :: struct {
	using wd: Widget_Data,
	previous: Subwindow_Previous,
	layout:   Basic_Layout,
}

@(private)
floating_widget_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		f := container_of(widget, Floating_Widget, "wd")
		content := rect_just_size(widget_rect(widget, .Content))
		return basic_layout_rect_for(&f.layout, content, min_size, expand, gravity)
	},
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		f := container_of(widget, Floating_Widget, "wd")
		basic_layout_min_size_for_child(&f.layout, size)
		widget.min_size = size_max(widget.min_size, options_pad_size(widget.options, f.layout.min_size_children))
	},
}

// Shows its children over other widgets:
//
//     if dvui.floating_widget({from = pos}, {background = true}) {
//         dvui.label("Loading")
//     }
//
// - The application decides when it is shown. The parent does not count with its size and does not clip it.
// - Position in rect from options is relative to the operating system window. Zero width or height comes from children.
// - It does not take keyboard focus when it appears, but its widgets can get it.
@(require_results)
@(deferred_in = floating_widget_end_of_block)
floating_widget :: proc(init: Floating_Widget_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = floating_widget_begin(init, opts, loc)
	return true
}

@(private)
floating_widget_end_of_block :: proc(_: Floating_Widget_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&floating_widget_procs, loc); wd != nil {
		floating_widget_end(container_of(wd, Floating_Widget, "wd"))
	}
}

// Like floating_widget, but it must be ended by floating_widget_end.
@(require_results)
floating_widget_begin :: proc(
	init: Floating_Widget_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Widget {
	// Children are as large as if they were directly in the parent.
	window := window_rect_scale()
	own := Rect_Scale{window.r, screen_rect_scale(parent_get(), {}).s}
	wanted := opts.rect.? or_else {}
	options := options_override({name = "Floating_Widget"}, opts)
	options.rect = rect_scale(wanted, window.s / own.s if own.s > 0 else 1, Rect)

	f := new(Floating_Widget, frame_allocator())
	f.wd = widget_init(options, &floating_widget_procs, loc)
	if from, ok := init.from.?; ok && own.s > 0 {
		gravity := init.from_gravity.? or_else {0.5, 0.5}
		pos := point_from_physical(own, from)
		f.rect.x = pos.x - f.rect.w * (1 - gravity.x)
		f.rect.y = pos.y - f.rect.h * (1 - gravity.y)
		f.rect = place_on_screen(rect_from_physical(own, own.r), {}, f.rect)
		if current_window().snap_to_pixels {
			f.rect.x = math.round(f.rect.x * own.s) / own.s
			f.rect.y = math.round(f.rect.y * own.s) / own.s
		}
	}

	size_unknown := min_size_get(f.id) == nil && (wanted.w == 0 || wanted.h == 0)
	f.previous = subwindow_begin(f, {ignore_mouse = init.ignore_mouse, raisable = init.raisable})
	if size_unknown {
		// Only measure children in the first frame, otherwise the user would see it at a wrong place.
		current_window().current_subwindow.rect = {}
		clip_set({})
	}
	widget_draw_background(f)
	parent_set(f)
	return f
}

floating_widget_end :: proc(f: ^Floating_Widget) {
	widget_finish(f)
	parent_reset(f)
	subwindow_end(f.previous)
}
