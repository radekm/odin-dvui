package dvui

import "base:runtime"
import "core:math"
@(require) import "core:slice"

// Where the user moved an item. Zero means that nothing has changed.
Reorder_Move :: struct {
	from: int, // Position among items in the order in which they were made.
	to:   int, // Position after the move.
}

Reorder_Handle_Init :: struct {
	icon:     []byte, // In the TinyVG format. Nil means three lines.
	disabled: bool, // It is grayed and ignores all events.
}

Reorder_Widget :: struct {
	using stack: Stack_Widget,
	move:        ^Reorder_Move,
	state:       ^Reorder_State,
	area:        Rect_Physical, // Where the item can be dropped. Only valid during dragging.
	pos:         Point_Physical, // Of the pointer which drags.
	released:    bool, // The user has dropped the item.
	inside:      bool, // The dragged item is at least partially over area.
	container:   ^Widget_Data, // Parent of items.
	others:      [dynamic]Reorder_Other, // All items except for the dragged one.
	dragged_at:  Maybe(int), // Position of the dragged item. Nil until it is made.
	slot:        Maybe(Rect_Physical), // Free space for the dragged item. Nil until it is made.
}

Reorder_Item_Widget :: struct {
	using box: Box_Widget,
	reorder:   ^Reorder_Widget,
	index:     int,
	dragged:   bool,
	outside:   Subwindow_Previous, // Only for the dragged one.
}

@(private)
Reorder_Other :: struct {
	rs:   Rect_Scale,
	size: Size, // Can be larger than rs when there is not enough space.
}

@(private)
Reorder_State :: struct {
	count:  int, // Of all items except for the dragged one.
	bounds: Rect_Physical, // Contains all items and reorder itself.
	drag:   struct {
		handle, item: Id, // Zero when the user does not hold any handle.
		button:       Mouse_Button,
		offset:       Point_Physical, // From the top left corner of the item to the pointer.
		size:         Size, // Of the item. Its unit is the same as for its parent.
		slot_options: Options, // Position and look of the free space.
		active:       bool, // The pointer has already moved enough.
		slot:         int, // Where the item would be after dropping it.
		// Largest size of reorder during dragging. A flexbox can get lower when the free space moves, which must not
		// put the item outside.
		reorder_size: Size_Physical,
	},
}

@(private)
reorder_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

@(private)
reorder_item_procs := Widget_Procs {
	rect_for           = box_rect_for,
	min_size_for_child = box_min_size_for_child,
}

// List whose items can be moved by the user. The application changes the order after the block:
//
//     move: dvui.Reorder_Move
//     if dvui.reorder(&move) {
//         for item in items {
//             if dvui.reorder_item({dir = .Horizontal}, {id_extra = item.number, expand = .Horizontal}) {
//                 dvui.reorder_handle()
//                 dvui.label(item.name)
//             }
//         }
//     }
//     dvui.reorder_slice(items[:], move)
//
// - Items are below each other. For another layout put them into one box or flexbox inside of reorder.
// - Move is set in every frame, usually to zero. It changes only when the user drops an item at another place.
// - Dropping an item outside of reorder leaves it where it was.
// - Areas around and inside are scrolled when the user drags to their edge.
@(require_results)
@(deferred_in = reorder_end_of_block)
reorder :: proc(move: ^Reorder_Move, opts: Options = {}, loc := #caller_location) -> bool {
	_ = reorder_begin(move, opts, loc)
	return true
}

@(private)
reorder_end_of_block :: proc(_: ^Reorder_Move, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&reorder_procs, loc); wd != nil do reorder_end(container_of(wd, Reorder_Widget, "wd"))
}

// Like reorder, but it must be ended by reorder_end, which also sets move.
@(require_results)
reorder_begin :: proc(move: ^Reorder_Move, opts: Options = {}, loc := #caller_location) -> ^Reorder_Widget {
	r := new(Reorder_Widget, frame_allocator())
	r.wd = widget_init(options_override({name = "Reorder"}, opts), &reorder_procs, loc)
	r.move = move
	move^ = {}
	r.others = make([dynamic]Reorder_Other, frame_allocator())
	r.state = data_get_ptr_default(r.id, "_reorder", Reorder_State{})
	widget_register(r)

	// Events of the handle are processed here, so the item moves in the same frame.
	drag := &r.state.drag
	if drag.handle != 0 && !mouse_captured(drag.handle) {
		// The handle was not shown, or something else has captured the pointer.
		drag^ = {}
		refresh()
	}
	if drag.handle != 0 {
		r.pos = current_window().pointers[pointer_index(drag.button)].pos
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if e.handled || e.target != drag.handle do continue
			#partial switch ev.action {
			case .Motion:
				e.handled = true
				drag.active ||= mouse_dragged(&e)
			case .Release:
				if ev.button != drag.button do break
				e.handled = true
				mouse_release(&e)
				r.pos = ev.pos
				r.released = true
			case .Position:
				cursor_set(.Move)
			}
		}
		if r.released && !drag.active do drag^ = {}

		area := widget_rect_scale(r, .Border).r
		drag.reorder_size = size_max(drag.reorder_size, rect_size(area))
		r.area = rect_intersect(rect_from_point_size(rect_top_left(area), drag.reorder_size), clip_get())
	}

	widget_draw_background(r)
	parent_set(r)
	return r
}

reorder_end :: proc(r: ^Reorder_Widget) {
	state := r.state
	drag := &state.drag
	state.count = len(r.others)
	state.bounds = widget_rect_scale(r, .Border).r
	for other in r.others do state.bounds = rect_union(state.bounds, other.rs.r)
	if slot, ok := r.slot.?; ok do state.bounds = rect_union(state.bounds, slot)

	from, exists := r.dragged_at.?
	if drag.active {
		slot := reorder_find_slot(r) if exists && r.inside else from
		if r.released && exists && slot != from do r.move^ = {from, slot}
		if r.released || !exists {
			drag^ = {}
			refresh()
		} else if slot != drag.slot {
			drag.slot = slot
			refresh()
		}
	}
	widget_finish(r)
	parent_reset(r)
}

// One item inside of reorder. Its children are placed as in box. The value of id_extra should belong to the item and
// not to its position, otherwise items exchange their state after moving.
//
// The dragged item is shown over other widgets, so give it a background.
@(require_results)
@(deferred_in = reorder_item_end_of_block)
reorder_item :: proc(init: Box_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = reorder_item_begin(init, opts, loc)
	return true
}

@(private)
reorder_item_end_of_block :: proc(_: Box_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&reorder_item_procs, loc); wd != nil {
		reorder_item_end(container_of(container_of(wd, Box_Widget, "wd"), Reorder_Item_Widget, "box"))
	}
}

// Like reorder_item, but it must be ended by reorder_item_end. Useful for reading dragged.
@(require_results)
reorder_item_begin :: proc(init: Box_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Reorder_Item_Widget {
	item := new(Reorder_Item_Widget, frame_allocator())
	for wd := parent_get(); wd != nil && !wd.subwindow && wd.procs != &reorder_item_procs; wd = wd.parent {
		if wd.procs != &reorder_procs do continue
		item.reorder = container_of(wd, Reorder_Widget, "wd")
		break
	}
	if item.reorder == nil {
		parents_error(parent_get(), "Item is not directly inside of reorder. Parents:")
		item.reorder = new(Reorder_Widget, frame_allocator())
		item.reorder.state = new(Reorder_State, frame_allocator())
		item.reorder.others.allocator = frame_allocator()
	}
	r := item.reorder
	r.container = parent_get()
	drag := &r.state.drag
	options := options_override({name = "Reorder_Item"}, opts)

	// Its ID must be known before the free space is made.
	item.dragged = drag.active && drag.item == id_get(options.id_extra, loc)
	item.index = len(r.others) + (1 if r.dragged_at != nil else 0)
	if item.dragged do r.dragged_at = item.index
	// The space for other positions is made after the previous item, because the last item is not known here.
	if drag.slot == 0 && (!item.dragged || r.state.count == 0) do reorder_make_slot(r)

	if item.dragged {
		window := window_rect_scale()
		own := Rect_Scale{window.r, screen_rect_scale(r.container, {}).s}
		pos := r.pos - drag.offset
		size := size_scale(drag.size, own.s, Size_Physical)
		r.inside = !rect_empty(rect_intersect(rect_from_point_size(pos, size), r.area))
		// It is before the item gets its own subwindow.
		if r.inside do scroll_drag(r.pos, r.state.bounds)
		options.rect = rect_snap_position(rect_from_point_size(point_from_physical(own, pos), drag.size), own.s)
		options.expand = .None
	}
	item.wd = widget_init(options, &reorder_item_procs, loc)
	item.box.init = init
	if previous, ok := data_get(item.id, "_box", Box_Children); ok do item.previous = previous
	if item.dragged {
		item.outside = subwindow_begin(item, {ignore_mouse = true})
	} else {
		widget_register(item)
		size := size_max(rect_size(item.rect), min_size_get(item.id).? or_else {})
		append(&r.others, Reorder_Other{item.rect_scale, size})
	}
	widget_draw_background(item)
	parent_set(item)
	return item
}

reorder_item_end :: proc(item: ^Reorder_Item_Widget) {
	box_end(item)
	if item.dragged {
		subwindow_end(item.outside)
	} else if len(item.reorder.others) == item.reorder.state.drag.slot {
		reorder_make_slot(item.reorder)
	}
}

// Place in reorder_item by which the user drags it. It can be anywhere inside of the item.
reorder_handle :: proc(init: Reorder_Handle_Init = {}, opts: Options = {}, loc := #caller_location) {
	defaults := Options {
		name      = "Reorder_Handle",
		padding   = rect_all(6),
		gravity_y = 0.5,
	}
	o := options_override(defaults, opts)
	if o.min_size_content == nil do o.min_size_content = size_all(font_text_height(options_font(o)))
	if init.disabled do o = options_disabled(o)
	wd := widget_init(o, loc = loc)
	widget_register(&wd)
	defer widget_finish(&wd)

	item: ^Reorder_Item_Widget
	for parent := wd.parent; parent != nil && item == nil; parent = parent.parent {
		if parent.procs != &reorder_item_procs do continue
		item = container_of(container_of(parent, Box_Widget, "wd"), Reorder_Item_Widget, "box")
	}
	if item == nil do parents_error(wd.parent, "Handle is not inside of reorder_item. Parents:")

	hovered := false
	for &e in events() {
		if init.disabled || item == nil do break
		if !event_match(&e, &wd) do continue
		ev := e.kind.(Mouse_Event) or_continue
		drag := &item.reorder.state.drag
		#partial switch ev.action {
		case .Focus:
			// Dragging does not take focus from other widgets.
			e.handled = true
		case .Press:
			if !button_is_primary(ev.button) do break
			e.handled = true
			// The user already drags by another finger.
			if drag.handle != 0 do break
			mouse_capture(&wd, &e)
			drag^ = {
				handle = wd.id,
				item = item.id,
				button = ev.button,
				offset = ev.pos - rect_top_left(item.rect_scale.r),
				size = rect_size(item.rect),
				slot_options = {
					expand = item.options.expand,
					gravity_x = item.options.gravity_x,
					gravity_y = item.options.gravity_y,
					margin = item.options.margin,
					corners = item.options.corners,
				},
				slot = item.index,
			}
		case .Release:
			// The button was also pressed in this frame, otherwise reorder processes the event.
			if e.target != wd.id || ev.button != drag.button do break
			e.handled = true
			mouse_release(&e)
			drag^ = {}
		case .Position:
			hovered = true
			cursor_set(.Move)
		}
	}

	widget_draw_background(&wd)
	if !widget_visible(&wd) do return
	rs := widget_rect_scale(&wd, .Content)
	opacity := 1 if mouse_captured(wd.id) else math.lerp(f32(0.6), 1, hover_fade(wd.id, hovered))
	color := color_opacity(options_color(o, .Text), opacity)
	if init.icon != nil {
		render_icon(init.icon, rs, color, loc = loc)
		return
	}
	square := place_in(rect_just_size(widget_rect(&wd, .Content)), {1, 1}, .Ratio, {0.5, 0.5})
	square = rect_inset_all(square, square.w * 0.15)
	lines: [3]Path
	for &line, i in lines {
		y := square.y + square.h * (0.5 + 0.35 * f32(i - 1))
		path_add_point(&line, point_to_physical(rs, {square.x, y}))
		path_add_point(&line, point_to_physical(rs, {square.x + square.w, y}))
	}
	path_stroke(lines[:], color, square.w * 0.14 * rs.s)
}

// Moves one element and shifts those between both positions.
reorder_slice :: proc(values: []$T, move: Reorder_Move) {
	if move.from < move.to {
		slice.rotate_left(values[move.from:move.to + 1], 1)
	} else if move.from > move.to {
		slice.rotate_right(values[move.to:move.from + 1], 1)
	}
}

// Makes the free space for the dragged item.
@(private = "file")
reorder_make_slot :: proc(r: ^Reorder_Widget) {
	drag := &r.state.drag
	if !drag.active || r.slot != nil do return
	o := drag.slot_options
	o.name = "Reorder_Slot"
	// The same as the item would have, so nothing around the list moves.
	o.min_size_content = size_unpad(min_size_get(drag.item).? or_else drag.size, o.margin.? or_else {})
	o.background = true
	o.color_fill = options_theme(r.options).focus
	wd := widget_init(o)
	widget_register(&wd)
	widget_draw_background(&wd)
	widget_finish(&wd)
	r.slot = wd.rect_scale.r
}

// Finds where the dragged item should be. For each possible position it computes where the item would be shown and
// chooses the closest one. Positions do not depend on the current one, so the list does not jump between two of them.
@(private = "file")
reorder_find_slot :: proc(r: ^Reorder_Widget) -> (closest: int) {
	if len(r.others) == 0 do return 0
	pos := r.pos - r.state.drag.offset
	container := r.container
	for container.procs == &virtual_parent_procs || container.procs == &focus_group_procs {
		container = container.parent
	}

	closest_distance := max(f32)
	// Rounding errors must not change the current position.
	consider :: proc(index, current: int, distance: f32, closest: ^int, closest_distance: ^f32) {
		adjusted := distance - (0.01 if index == current else 0)
		if adjusted >= closest_distance^ do return
		closest^, closest_distance^ = index, adjusted
	}

	current := r.state.drag.slot
	if container.procs == &flexbox_procs {
		// Rows can be different for each position.
		f := container_of(container, Flexbox_Widget, "wd")
		layout := Flexbox_Widget {
			wd              = f.wd,
			init            = f.init,
			previous_widest = f.previous_widest,
		}
		for i in 0 ..= len(r.others) {
			following := layout
			rect := container.procs.rect_for(&following.wd, 0, r.state.drag.size, .None, {})
			start := rect_top_left(screen_rect_scale(container, rect).r)
			consider(i, current, math.hypot(start.x - pos.x, start.y - pos.y), &closest, &closest_distance)
			if i == len(r.others) do break
			_ = container.procs.rect_for(&layout.wd, 0, r.others[i].size, .None, {})
		}
		return
	}

	axis := axis_index(.Vertical)
	if container.procs == &box_procs do axis = axis_index(container_of(container, Box_Widget, "wd").init.dir)
	at, previous_end: f32
	for i in 0 ..= len(r.others) {
		// Other widgets between items count, but the free space does not.
		if slot, ok := r.slot.?; ok && i == current {
			at += rect_top_left(slot)[axis] - previous_end
			previous_end = rect_bottom_right(slot)[axis]
		}
		if i == len(r.others) {
			consider(i, current, abs(at - pos[axis]), &closest, &closest_distance)
			break
		}
		other := r.others[i]
		at += rect_top_left(other.rs.r)[axis] - previous_end
		previous_end = rect_bottom_right(other.rs.r)[axis]
		consider(i, current, abs(at - pos[axis]), &closest, &closest_distance)
		at += Point{other.size.w, other.size.h}[axis] * other.rs.s
	}
	return
}
