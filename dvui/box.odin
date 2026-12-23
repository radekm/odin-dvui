package dvui

import "base:runtime"
import "core:log"
import "core:math"

Box_Init :: struct {
	dir:                 Direction,
	equal_space:         bool, // All packed children get the same space.
	// Overrides the number of children expanded in the direction from the previous frame. It prevents a frame
	// with a wrong layout when the number changes.
	num_packed_expanded: Maybe(int),
}

Box_Widget :: struct {
	using wd:         Widget_Data,
	init:             Box_Init,
	previous:         Maybe(Box_Children),
	current:          Box_Children,
	max_space:        f32, // Largest minimal size of a packed child in the direction.
	max_thickness:    f32, // The same against the direction.
	remaining:        Rect, // Space for next children.
	laid_out:         bool, // Remaining and extra_space are known.
	extra_space:      f32, // For each expanded child, or all space for each child with equal_space.
	child_unfinished: bool,
	child_floats:     bool, // The last child is not packed.
	child_extra:      f32, // Added to the minimal size of the last child to keep its ratio.
	ran_off:          bool, // Some child got less than its minimal size.
}

@(private)
Box_Children :: struct {
	packed, expanded: int,
	min_space:        f32,
}

@(private)
box_procs := Widget_Procs {
	rect_for           = box_rect_for,
	min_size_for_child = box_min_size_for_child,
}

// Places children next to each other:
//
//     if dvui.box({dir = .Horizontal}) {
//         ...
//     }
//
// - Children with gravity 0 in the direction are packed from the start and children with gravity 1 from the end.
// - Children with gravity between 0 and 1 are placed into the whole box, so they can overlap others.
// - The remaining space is divided among packed children which are expanded in the direction.
@(require_results)
@(deferred_in = box_end_of_block)
box :: proc(init: Box_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = box_begin(init, opts, loc)
	return true
}

@(private)
box_end_of_block :: proc(_: Box_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&box_procs, loc); wd != nil do box_end(container_of(wd, Box_Widget, "wd"))
}

// Like box, but it must be ended by box_end. Useful for custom widgets.
@(require_results)
box_begin :: proc(init: Box_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Box_Widget {
	b := box_register(init, opts, loc)
	widget_draw_background(b)
	parent_set(b)
	return b
}

@(private)
box_register :: proc(init: Box_Init, opts: Options, loc: runtime.Source_Code_Location) -> ^Box_Widget {
	b := new(Box_Widget, frame_allocator())
	b.wd = widget_init(options_override({name = "Box"}, opts), &box_procs, loc)
	b.init = init
	if previous, ok := data_get(b.id, "_box", Box_Children); ok do b.previous = previous
	widget_register(b)
	return b
}

box_end :: proc(b: ^Box_Widget) {
	space := b.current.min_space
	if b.init.equal_space do space = b.max_space * f32(b.current.packed)
	size := Size{b.max_thickness, space}
	remaining := b.remaining.h
	if b.init.dir == .Horizontal do size, remaining = {space, b.max_thickness}, b.remaining.w

	// Space is divided according to the previous frame. Try it again when something has changed.
	if (b.init.equal_space && b.current.packed > 0) || b.current.expanded > 0 {
		// Placing each child can add a rounding error, which is larger in a larger box.
		content := widget_rect(b, .Content)
		tolerance := 0.001 + max(content.w, content.h) * f32(b.current.packed) * math.F32_EPSILON
		if remaining > tolerance do refresh()
		if !b.init.equal_space && b.extra_space > 0 && b.ran_off do refresh()
	}

	b.min_size = size_max(b.min_size, options_pad_size(b.options, size))
	widget_finish(b)
	data_set(b.id, "_box", b.current)
	parent_reset(b)
}

@(private)
box_rect_for :: proc(widget: ^Widget_Data, id: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	b := container_of(widget, Box_Widget, "wd")
	horizontal := b.init.dir == .Horizontal
	content := rect_just_size(widget_rect(b, .Content))

	// It is not in box_begin, so rect can be changed after it.
	if !b.laid_out {
		b.laid_out = true
		b.remaining = content
		if previous, ok := b.previous.?; ok {
			space := content.w if horizontal else content.h
			count := previous.packed
			if !b.init.equal_space {
				space = max(0, space - previous.min_space)
				count = b.init.num_packed_expanded.? or_else previous.expanded
			}
			if count > 0 do b.extra_space = space / f32(count)
		}
	}

	if b.child_unfinished {
		log.error("The previous child did not call widget_finish. Parents:")
		parents_log(b)
	}
	b.child_unfinished = true

	along := gravity.x if horizontal else gravity.y
	b.child_floats = along > 0 && along < 1
	if b.child_floats do return place_in(content, min_size, expand, gravity)

	expanded := expand == .Both || expand == (.Horizontal if horizontal else .Vertical)
	b.current.packed += 1
	if expanded do b.current.expanded += 1

	// The ratio is kept even when there is not enough space.
	child_size := min_size
	b.child_extra = 0
	if expand == .Ratio && min_size.w != 0 && min_size.h != 0 {
		if horizontal {
			child_size = {b.remaining.h * min_size.w / min_size.h, b.remaining.h}
			b.child_extra = child_size.w - min_size.w
		} else {
			child_size = {b.remaining.w, b.remaining.w * min_size.h / min_size.w}
			b.child_extra = child_size.h - min_size.h
		}
	}

	space, placed: Rect
	if b.init.equal_space {
		size := Size{b.extra_space, b.remaining.h} if horizontal else Size{b.remaining.w, b.extra_space}
		space = place_in(b.remaining, size, .None, gravity)
		placed = place_in(space, child_size, expand, gravity)
	} else {
		size := child_size
		expand_across := expand
		// In the first frame the first expanded child gets everything.
		if b.previous != nil || !expanded {
			expand_across = .None
			if horizontal {
				if expanded do size.w += b.extra_space
				if expand == .Vertical || expand == .Both do expand_across = .Vertical
			} else {
				if expanded do size.h += b.extra_space
				if expand == .Horizontal || expand == .Both do expand_across = .Horizontal
			}
		}
		placed = place_in(b.remaining, size, expand_across, gravity)
		space = placed
	}

	if horizontal {
		b.remaining.w = max(0, b.remaining.w - space.w)
		if along <= 0.5 do b.remaining.x += space.w
		if placed.w + 0.001 < child_size.w do b.ran_off = true
	} else {
		b.remaining.h = max(0, b.remaining.h - space.h)
		if along <= 0.5 do b.remaining.y += space.h
		if placed.h + 0.001 < child_size.h do b.ran_off = true
	}
	return placed
}

@(private)
box_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	b := container_of(widget, Box_Widget, "wd")
	b.child_unfinished = false
	if b.child_floats {
		b.min_size = size_max(b.min_size, options_pad_size(b.options, size))
		return
	}
	along, across := size.h, size.w
	if b.init.dir == .Horizontal do along, across = across, along
	along += b.child_extra
	b.max_space = max(b.max_space, along)
	b.max_thickness = max(b.max_thickness, across)
	b.current.min_space += along
}
