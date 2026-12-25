package dvui

import "base:runtime"

Cache_Size_Init :: struct {
	invalidate: bool, // The content has changed, so make it even when it is not visible.
}

Cache_Size_Widget :: struct {
	using stack:          Stack_Widget,
	cached:               bool, // The content is not needed, the widget keeps its size without it.
	state:                ^Cache_Size_State,
	previously_refreshed: bool,
}

@(private)
Cache_Size_State :: struct {
	cached:   bool, // In the previous frame.
	settled:  bool, // The content was made and it did not need another frame.
	measured: Cache_Size_Space, // For which the content is settled.
	previous: Cache_Size_Space, // From the previous frame.
	hold:     int, // For how many frames the new content can have a wrong size.
}

// When it changes, the content can have a different size.
@(private)
Cache_Size_Space :: struct {
	width, scale: f32,
}

@(private)
cache_size_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

// Remembers the size of its content, so the content does not have to be made when it is not visible. It makes long
// scroll areas faster:
//
//     for message, i in messages {
//         if dvui.cache_size({}, {id_extra = i}) do message_widgets(message)
//     }
//
// - The result says whether to make the content. It is made also near the visible area, so it is ready when the user
//   scrolls to it, and when a widget in it has keyboard focus or the mouse.
// - The content is made again when its width or scale changes. Report other changes by invalidate, otherwise the size
//   is not updated until the user scrolls to it.
// - Widgets which are not made forget their state. Keep it in the application.
@(require_results)
@(deferred_in = cache_size_end_of_block)
cache_size :: proc(init: Cache_Size_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	return !cache_size_begin(init, opts, loc).cached
}

@(private)
cache_size_end_of_block :: proc(_: Cache_Size_Init, _: Options, loc: runtime.Source_Code_Location) {
	wd := parent_find(&cache_size_procs, loc)
	if wd != nil do cache_size_end(container_of(wd, Cache_Size_Widget, "wd"))
}

// Like cache_size, but it must be ended by cache_size_end. Do not make the content when the field cached is true.
@(require_results)
cache_size_begin :: proc(
	init: Cache_Size_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Cache_Size_Widget {
	// In logical units. The content needs a few frames to get the right layout, they should not be visible.
	// It also lets the Tab key reach the next widget.
	NEAR :: 200

	w := current_window()
	c := new(Cache_Size_Widget, frame_allocator())
	c.wd = widget_init(options_override({name = "Cache_Size"}, opts), &cache_size_procs, loc)
	widget_register(c)

	c.state = data_get_ptr_default(c.id, "_cache_size", Cache_Size_State{})
	space := Cache_Size_Space{c.rect.w, c.rect_scale.s}
	if init.invalidate do c.state.settled = false
	if c.state.settled && space != c.state.measured {
		// Wait until it stops changing. Making everything in each frame would be slow when the user resizes the window.
		if space == c.state.previous do c.state.settled = false
		else do refresh()
	}
	c.state.previous = space

	// Something can appear in an empty widget, which is never visible.
	size := min_size_get(c.id).? or_else {}
	if c.state.settled && size.w > 0 && size.h > 0 {
		clip := clip_get()
		near := rect_outset_all(clip, NEAR * c.rect_scale.s)
		c.cached = rect_empty(clip) || rect_empty(rect_intersect(near, widget_rect_scale(c, .Border).r))
		// Without the content in the previous frame nothing in it can be used.
		if c.cached && !c.state.cached {
			for s in w.subwindows do if id_is_inside(s.focused, c.id) do c.cached = false
			for p in w.pointers do if id_is_inside(p.captured_by, c.id) do c.cached = false
		}
	}
	c.state.cached = c.cached

	c.previously_refreshed = w.refresh_requested
	w.refresh_requested = false
	widget_draw_background(c)
	parent_set(c)
	return c
}

cache_size_end :: proc(c: ^Cache_Size_Widget) {
	w := current_window()
	keep := c.cached
	if c.cached {
		c.state.hold = 4
	} else if w.refresh_requested && c.state.hold > 0 {
		c.state.hold -= 1
		keep = true
	} else {
		c.state.hold = 0
	}
	if previous, ok := min_size_get(c.id).?; ok && keep do c.min_size = previous
	widget_finish(c)
	if !c.cached {
		c.state.settled = !w.refresh_requested
		c.state.measured = c.state.previous
	}
	w.refresh_requested ||= c.previously_refreshed
	parent_reset(c)
}
