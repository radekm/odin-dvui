package dvui

import "base:runtime"
import "core:math"
import "core:math/ease"
import "core:time"

Animate_Kind :: enum {
	Alpha,
	Vertical, // Changes the height. Gravity of the widget says which edge stays in its place.
	Horizontal, // The same for the width.
	None, // Nothing is visible, but hiding still takes the duration.
}

Animate_Init :: struct {
	kind:     Animate_Kind,
	duration: Maybe(time.Duration), // The default is 300 ms.
	easing:   ease.Ease,
}

Animate_Widget :: struct {
	using wd:       Widget_Data,
	init:           Animate_Init,
	value:          Maybe(f32), // From 0 for hidden to 1 for shown. Nil when nothing is changing.
	hidden:         bool, // True only in the frame in which animate_hide is done. The next frame shows children again.
	layout:         Basic_Layout,
	previous_alpha: f32,
}

@(private)
animate_procs := Widget_Procs {
	rect_for = proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
		a := container_of(widget, Animate_Widget, "wd")
		content := rect_just_size(widget_rect(widget, .Content))
		return basic_layout_rect_for(&a.layout, content, min_size, expand, gravity)
	},
	min_size_for_child = proc(widget: ^Widget_Data, size: Size) {
		a := container_of(widget, Animate_Widget, "wd")
		basic_layout_min_size_for_child(&a.layout, size)
		widget.min_size = size_max(widget.min_size, options_pad_size(widget.options, a.layout.min_size_children))
	},
}

// Shows its children gradually when it appears:
//
//     if dvui.animate({kind = .Vertical}) {
//         dvui.label("Saved")
//     }
@(require_results)
@(deferred_in = animate_end_of_block)
animate :: proc(init: Animate_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = animate_begin(init, opts, loc)
	return true
}

@(private)
animate_end_of_block :: proc(_: Animate_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&animate_procs, loc); wd != nil do animate_end(container_of(wd, Animate_Widget, "wd"))
}

// Like animate, but it must be ended by animate_end. Useful for hiding:
//
//     a := dvui.animate_begin()
//     dvui.label("Saved")
//     if dvui.button("Close") do dvui.animate_hide(a)
//     dvui.animate_end(a)
//     if a.hidden do show_message = false
@(require_results)
animate_begin :: proc(init: Animate_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Animate_Widget {
	a := new(Animate_Widget, frame_allocator())
	a.wd = widget_init(options_override({name = "Animate"}, opts), &animate_procs, loc)
	a.init = init
	a.previous_alpha = current_window().alpha
	previous_size, not_first := min_size_get(a.id).?
	if !not_first && init.kind != .None do animate_show(a)

	if animation, ok := animation_get(a.id, "_animate"); ok {
		value := animation_value(animation)
		a.value = value
		a.hidden = animation.to == 0 && animation_done(animation)
		// The minimal size already changes. When the widget is larger, for example expanded, change also its rect.
		size := max(value, 0)
		switch init.kind {
		case .Alpha:
			_ = alpha(clamp(value, 0, 1))
		case .Vertical:
			if not_first && a.rect.h > previous_size.h + 0.001 {
				a.rect.y += (a.options.gravity_y.? or_else 0) * a.rect.h * (1 - size)
				a.rect.h *= size
			}
		case .Horizontal:
			if not_first && a.rect.w > previous_size.w + 0.001 {
				a.rect.x += (a.options.gravity_x.? or_else 0) * a.rect.w * (1 - size)
				a.rect.w *= size
			}
		case .None:
		}
	}

	widget_register(a)
	widget_draw_background(a)
	parent_set(a)
	return a
}

animate_end :: proc(a: ^Animate_Widget) {
	alpha_set(a.previous_alpha)
	size := max(a.value.? or_else 1, 0)
	if a.init.kind == .Vertical do a.min_size.h *= size
	if a.init.kind == .Horizontal do a.min_size.w *= size
	widget_finish(a)
	parent_reset(a)
}

// Shows children gradually. It happens automatically in the first frame. Does nothing when it is already running.
animate_show :: proc(a: ^Animate_Widget) {
	animate_to(a, 1)
}

// Hides children gradually. Watch the field hidden to stop making the widget at the end. Does nothing when it is
// already running.
animate_hide :: proc(a: ^Animate_Widget) {
	animate_to(a, 0)
}

@(private = "file")
animate_to :: proc(a: ^Animate_Widget, target: f32) {
	if running, ok := animation_get(a.id, "_animate"); ok && running.to == target && !animation_done(running) do return
	duration := a.init.duration.? or_else 300 * time.Millisecond
	animation_start(a.id, "_animate", duration, a.value.? or_else 1 - target, target, a.init.easing)
}

Spinner_Init :: struct {
	duration: Maybe(time.Duration), // Of one turn. The default is 3 seconds.
}

// Rotating arc which shows that something is happening. The window makes frames as fast as possible because of it.
spinner :: proc(init: Spinner_Init = {}, opts: Options = {}, loc := #caller_location) {
	defaults := Options {
		name             = "Spinner",
		min_size_content = Size{50, 50},
	}
	wd := widget_init(options_override(defaults, opts), loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	defer widget_finish(&wd)
	if !widget_visible(&wd) do return

	t := animation_repeat(wd.id, "_spinner", init.duration.? or_else 3 * time.Second)
	if current_window().reduce_motion do t = 0.5
	rs := widget_rect_scale(&wd, .Content)
	path: Path
	// One end is fast at the beginning and the other one catches up with it later.
	path_add_arc(
		&path,
		rect_center(rs.r),
		min(rs.r.w, rs.r.h) / 3,
		math.TAU * ease.sine_out(t),
		math.TAU * ease.sine_in(t),
	)
	path_stroke({path}, options_paint(wd.options, .Text), 3 * rs.s)
}
