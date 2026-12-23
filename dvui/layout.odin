package dvui

import "core:math"

// Places a rect with the given size into avail. The result is never larger than avail.
@(require_results)
place_in :: proc(avail: Rect, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	size := size_min(min_size, rect_size(avail))
	switch expand {
	case .None:
	case .Horizontal:
		size.w = avail.w
	case .Vertical:
		size.h = avail.h
	case .Both:
		size = rect_size(avail)
	case .Ratio:
		if min_size.w > 0 && min_size.h > 0 && avail.w > 0 && avail.h > 0 {
			scale := min(avail.w / min_size.w, avail.h / min_size.h)
			size = {min(avail.w, min_size.w * scale), min(avail.h, min_size.h * scale)}
		}
	}
	return {avail.x + gravity.x * (avail.w - size.w), avail.y + gravity.y * (avail.h - size.h), size.w, size.h}
}

// Direction in which place_on_screen keeps the rect next to the spawner.
Place_Avoid :: enum {
	None, // The rect can cover the spawner.
	Horizontal, // To the right of the spawner or to the left.
	Vertical, // Below the spawner or above it.
}

// Moves the rect start into screen. When it does not fit, it is also made smaller. All rects have the same units.
//
// Useful for menus and similar widgets. With avoid the rect does not cover the spawner, which is for example a button
// that opens the menu. When there is not enough space after the spawner, the rect goes to the side with more space.
@(require_results)
place_on_screen :: proc(screen, spawner, start: Rect, avoid := Place_Avoid.None) -> Rect {
	// It must stay large enough for the user to see it, even when screen is very small.
	MIN_SIZE :: 24
	overlaps := !rect_empty(rect_intersect(start, spawner))
	screen_start, screen_end := rect_top_left(screen), rect_bottom_right(screen)
	spawner_start, spawner_end := rect_top_left(spawner), rect_bottom_right(spawner)
	pos := rect_top_left(start)
	size := Point{start.w, start.h}
	for axis in 0 ..< 2 {
		smallest := min(size[axis], MIN_SIZE)
		if avoid == (.Horizontal if axis == 0 else .Vertical) {
			if overlaps do pos[axis] = spawner_end[axis]
			if pos[axis] + size[axis] > screen_end[axis] {
				before := spawner_start[axis] - screen_start[axis]
				after := screen_end[axis] - spawner_end[axis]
				if before > after {
					size[axis] = min(size[axis], before)
					pos[axis] = spawner_start[axis] - size[axis]
				} else {
					size[axis] = screen_end[axis] - pos[axis]
				}
			}
		}
		size[axis] = max(min(size[axis], screen_end[axis] - screen_start[axis]), smallest)
		pos[axis] = max(min(pos[axis], screen_end[axis] - size[axis]), screen_start[axis])
	}
	return {pos.x, pos.y, size.x, size.y}
}

// Moves the rect to whole pixels when the window does it with textures and glyphs. Scale is the number of pixels in
// its unit.
@(private)
rect_snap_position :: proc(r: Rect, scale: f32) -> Rect {
	if !current_window().snap_to_pixels do return r
	return {math.round(r.x * scale) / scale, math.round(r.y * scale) / scale, r.w, r.h}
}

// Stacks widgets vertically or horizontally.
//
// A widget expanded in that direction takes all the remaining space, so it must be the last one. Widgets which have
// nonzero gravity in that direction can overlap others.
Basic_Layout :: struct {
	dir:               Direction,
	pos:               f32,
	seen_expanded:     bool,
	min_size_children: Size,
}

@(require_results)
basic_layout_rect_for :: proc(
	layout: ^Basic_Layout,
	content_rect: Rect,
	min_size: Size,
	expand: Expand,
	gravity: Gravity,
) -> Rect {
	if layout.seen_expanded {
		parents_error(current_window().current_parent, "Widget has no space because it is after an expanded one. Put them into a box. Parents:")
	}

	r := content_rect
	placed: Rect
	switch layout.dir {
	case .Vertical:
		if expand == .Vertical || expand == .Both do layout.seen_expanded = true
		r.y += layout.pos
		r.h = max(0, r.h - layout.pos)
		placed = place_in(r, min_size, expand, gravity)
		layout.pos += placed.h
	case .Horizontal:
		if expand == .Horizontal || expand == .Both do layout.seen_expanded = true
		r.x += layout.pos
		r.w = max(0, r.w - layout.pos)
		placed = place_in(r, min_size, expand, gravity)
		layout.pos += placed.w
	}
	return placed
}

// Updates min_size_children.
basic_layout_min_size_for_child :: proc(layout: ^Basic_Layout, size: Size) {
	total := &layout.min_size_children
	switch layout.dir {
	case .Vertical:
		total^ = {max(total.w, size.w), total.h + size.h}
	case .Horizontal:
		total^ = {total.w + size.w, max(total.h, size.h)}
	}
}

// Beginning of widgets which place their children below each other as the window does.
@(private)
Stack_Widget :: struct {
	using wd: Widget_Data,
	layout:   Basic_Layout,
}

@(private)
stack_rect_for :: proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	s := container_of(widget, Stack_Widget, "wd")
	return basic_layout_rect_for(&s.layout, rect_just_size(widget_rect(s, .Content)), min_size, expand, gravity)
}

@(private)
stack_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	s := container_of(widget, Stack_Widget, "wd")
	basic_layout_min_size_for_child(&s.layout, size)
	s.min_size = size_max(s.min_size, options_pad_size(s.options, s.layout.min_size_children))
}

// Aligns widgets in different rows below each other when widgets before them have different widths:
//
//     a := dvui.alignment_begin()
//     defer dvui.alignment_end(&a)
//     for &item, i in items {
//         if dvui.box({dir = .Horizontal}, {id_extra = i, expand = .Horizontal}) {
//             dvui.label(item.name)
//             dvui.alignment_spacer(&a)
//             dvui.slider(&item.value, opts = {expand = .Horizontal})
//         }
//     }
Alignment :: struct {
	id:       Id,
	previous: Maybe(f32), // Position in pixels from the previous frame.
	current:  f32,
}

@(require_results)
alignment_begin :: proc(id_extra := 0, loc := #caller_location) -> (a: Alignment) {
	a.id = id_get(id_extra, loc)
	a.current = min(f32)
	if previous, ok := data_get(a.id, "_align", f32); ok do a.previous = previous
	return
}

// Adds space, so the next widget starts at the same position as widgets after other spacers with the same alignment.
alignment_spacer :: proc(a: ^Alignment, id_extra := 0, loc := #caller_location) {
	id := id_get(id_extra, loc)
	previous, existed := data_get(id, "_align", f32)
	margin: Rect
	if aligned, ok := a.previous.?; ok && existed {
		margin.x = max(0, (aligned - previous) / parent_get().rect_scale.s)
	}
	wd: Widget_Data
	spacer({id_extra = id_extra, margin = margin, data_out = &wd}, loc)
	x := wd.rect_scale.r.x
	if existed && x != previous do refresh()
	data_set(id, "_align", x)
	a.current = max(a.current, x)
}

alignment_end :: proc(a: ^Alignment) {
	if a.previous != a.current do refresh()
	data_set(a.id, "_align", a.current)
}
