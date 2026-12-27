package dvui

import "base:runtime"
import "core:log"
import "core:math"
import "core:time"

Pane :: enum {
	First, // On the left, or above.
	Second,
}

Paned_Init :: struct {
	vertical:             bool, // The first pane is above the second one.
	// Where to keep the part of the space, from 0 to 1, which belongs to the first pane. Nil means data of the widget.
	ratio:                ^f32,
	default_ratio:        Maybe(f32), // Used in the first frame when ratio is nil. Nil means a half.
	// When paned is smaller in the direction of panes, it is collapsed, so it shows only one pane. The ratio stays.
	collapsed_size:       f32,
	pane:                 ^Pane, // Which one is shown when collapsed. Nil means the larger one.
	// Changes the ratio in the first frames, so the first pane has the size of its content. See also paned_autofit.
	autofit:              Maybe(Paned_Autofit),
	handle_size:          Maybe(f32), // Thickness of the handle between panes. The default is 4.
	handle_margin:        f32, // Space between the handle and each pane.
	// The handle is visible when the mouse is closer than this, and it gets longer. Zero means only when the mouse is
	// over it.
	handle_show_distance: f32,
}

// Limits for the first pane.
Paned_Autofit :: struct {
	min_size:  f32,
	min_ratio: f32,
	max_ratio: Maybe(f32), // Nil means 1.
}

Paned_Widget :: struct {
	using wd:           Widget_Data,
	init:               Paned_Init,
	collapsed:          bool, // Only one pane is shown, or they are replacing each other.
	narrow:             bool, // Smaller than collapsed_size. It is true also while the other pane is disappearing.
	ratio:              ^f32,
	split:              f32, // The ratio which is shown. It differs when collapsed or animated.
	gap:                f32, // Space between panes. It is there also when one of them is hidden, unless collapsed.
	state:              ^Paned_State,
	current:            Maybe(Pane), // Which one is being made.
	first_size:         Maybe(f32), // Minimal size of the first pane in the direction.
	mouse_distance:     f32, // From the center of the handle.
	previous_clip_rect: Rect_Physical,
}

@(private)
Pane_Widget :: struct {
	using stack:        Stack_Widget,
	previous_clip_rect: Rect_Physical,
}

@(private)
Paned_State :: struct {
	ratio:         f32, // Used when the application does not keep it.
	split:         f32, // The last one which was shown.
	gap:           f32, // The same for the gap.
	animated_from: struct {
		split, gap: f32,
	},
	size:          f32,
	settled:       bool, // The size was the same in two frames, so it is not a guess from the first frames.
	narrow:        bool,
	pane:          Pane,
	collapsed:     bool,
	fitting:       bool,
	grab_offset:   f32, // Between the center of the handle and the place where the user holds it.
}

@(private)
paned_procs := Widget_Procs {
	rect_for           = paned_rect_for,
	min_size_for_child = paned_min_size_for_child,
}

@(private)
pane_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

// Two panes next to each other. The user can drag the handle between them:
//
//     if dvui.paned({collapsed_size = 400}, {expand = .Both}) {
//         if dvui.paned_first() {
//             ...
//         }
//         if dvui.paned_second() {
//             ...
//         }
//     }
//
// Its minimal size is only the size of the larger pane, so expand it or set its size.
@(require_results)
@(deferred_in = paned_end_of_block)
paned :: proc(init: Paned_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = paned_begin(init, opts, loc)
	return true
}

@(private)
paned_end_of_block :: proc(_: Paned_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&paned_procs, loc); wd != nil do paned_end(container_of(wd, Paned_Widget, "wd"))
}

// Like paned, but it must be ended by paned_end.
@(require_results)
paned_begin :: proc(init: Paned_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Paned_Widget {
	p := new(Paned_Widget, frame_allocator())
	p.wd = widget_init(options_override({name = "Paned"}, opts), &paned_procs, loc)
	p.init = init
	p.mouse_distance = max(f32)
	default_state := Paned_State {
		ratio   = init.default_ratio.? or_else 0.5,
		fitting = init.autofit != nil,
	}
	p.state = data_get_ptr_default(p.id, "_paned", default_state)
	state := p.state
	p.ratio = init.ratio if init.ratio != nil else &state.ratio
	widget_register(p)

	size := paned_size(p)
	state.settled ||= size == state.size
	state.size = size
	p.narrow = size < init.collapsed_size
	pane := init.pane^ if init.pane != nil else Pane.First if p.ratio^ >= 0.5 else Pane.Second
	if p.narrow != state.narrow || (p.narrow && pane != state.pane) {
		if state.settled do paned_animate(p)
		state.narrow = p.narrow
	}
	state.pane = pane

	animation, animated := animation_get(p.id, "_split")
	animated &&= !animation_done(animation)
	p.collapsed = p.narrow && (state.collapsed || !animated)
	state.collapsed = p.collapsed
	paned_update_split(p)

	dir := Direction.Vertical if init.vertical else Direction.Horizontal
	axis := axis_index(dir)
	rs := widget_rect_scale(p, .Content)
	for &e in events() {
		if p.narrow do break
		if !event_match(&e, p) do continue
		ev := e.kind.(Mouse_Event) or_continue
		edge := paned_handle_space(p) / 2
		center := edge + (size - 2 * edge) * p.split
		pos := (ev.pos - rect_top_left(rs.r))[axis] / rs.s
		distance := abs(pos - center)
		if e.target != p.id && distance > max(p.gap / 2, edge / 2, 2 / rs.s) {
			if ev.action == .Position do p.mouse_distance = distance
			continue
		}
		switch ev.action {
		case .Focus:
			// Dragging the handle does not take focus from widgets in panes.
			e.handled = true
		case .Press:
			if !button_is_primary(ev.button) do break
			e.handled = true
			mouse_capture(p, &e)
			animation_stop(p.id, "_split")
			p.ratio^ = p.split
			state.fitting = false
			state.grab_offset = pos - center
		case .Release:
			if !button_is_primary(ev.button) || e.target != p.id do break
			e.handled = true
			mouse_release(&e)
		case .Motion:
			if e.target != p.id do break
			e.handled = true
			if size <= 2 * edge do break
			p.ratio^ = clamp((pos - state.grab_offset - edge) / (size - 2 * edge), 0, 1)
			paned_update_split(p)
		case .Position:
			p.mouse_distance = 0
			cursor_set(.Resize_N_S if init.vertical else .Resize_W_E)
		}
	}

	widget_draw_background(p)
	parent_set(p)
	p.previous_clip_rect = clip(rs.r)
	return p
}

paned_end :: proc(p: ^Paned_Widget) {
	clip_set(p.previous_clip_rect)
	paned_draw_handle(p)

	if first_size, ok := p.first_size.?; ok && p.state.fitting && !p.narrow {
		limits := p.init.autofit.? or_else {}
		// The largest possible gap, so everything is visible.
		available := max(1, paned_size(p) - paned_handle_space(p))
		wanted := max(first_size, limits.min_size) / available
		wanted = max(min(wanted, limits.max_ratio.? or_else 1, 1), limits.min_ratio, 0)
		// Children can change their size once they have their right place.
		p.state.fitting = wanted != p.ratio^
		p.ratio^ = wanted
		if p.state.fitting do refresh()
	}
	widget_finish(p)
	parent_reset(p)
}

// Makes the first pane. Children are placed below each other. Returns false when the pane is not visible, so widgets in
// it forget their state. Only min_size_content sets its size.
@(require_results)
@(deferred_in_out = pane_end_of_block)
paned_first :: proc(opts: Options = {}, loc := #caller_location) -> (visible: bool) {
	return pane_begin(.First, opts, loc)
}

// The same as paned_first for the second pane.
@(require_results)
@(deferred_in_out = pane_end_of_block)
paned_second :: proc(opts: Options = {}, loc := #caller_location) -> (visible: bool) {
	return pane_begin(.Second, opts, loc)
}

// Whether the closest paned around shows only one pane. Useful for a button which goes to the other one.
@(require_results)
paned_collapsed :: proc(loc := #caller_location) -> bool {
	p := paned_around(loc)
	return p != nil && p.collapsed
}

// Changes the ratio of the closest paned around gradually. For example 0 hides the first pane.
paned_animate_ratio :: proc(ratio: f32, loc := #caller_location) {
	p := paned_around(loc)
	if p == nil do return
	p.state.fitting = false
	p.ratio^ = ratio
	if !p.narrow do paned_animate(p)
}

// Changes the ratio of the closest paned around, so its first pane has the size of its content. It uses limits from
// autofit in Paned_Init. When paned is collapsed, it waits.
paned_autofit :: proc(loc := #caller_location) {
	if p := paned_around(loc); p != nil {
		p.state.fitting = true
		refresh()
	}
}

@(private = "file")
paned_around :: proc(loc: runtime.Source_Code_Location) -> ^Paned_Widget {
	for wd := parent_get(); wd != nil; wd = wd.parent {
		if wd.procs == &paned_procs do return container_of(wd, Paned_Widget, "wd")
	}
	log.error("There is no paned around", location = loc)
	return nil
}

@(private = "file")
pane_begin :: proc(pane: Pane, opts: Options, loc: runtime.Source_Code_Location) -> (visible: bool) {
	if parent_get().procs != &paned_procs {
		parents_error(parent_get(), "Pane is not directly in paned. Parents:")
		return false
	}
	p := container_of(parent_get(), Paned_Widget, "wd")
	switch pane {
	case .First:
		// It must be made for finding its size.
		visible = p.split > 0 || (p.state.fitting && !p.narrow)
	case .Second:
		visible = p.split < 1
	}
	if !visible do return

	p.current = pane
	o := options_override({name = "Pane"}, opts)
	o.rect = nil
	s := new(Pane_Widget, frame_allocator())
	s.wd = widget_init(o, &pane_procs, loc)
	widget_register(s)
	widget_draw_background(s)
	parent_set(s)
	s.previous_clip_rect = clip(widget_rect_scale(s, .Background).r)
	return
}

@(private)
pane_end_of_block :: proc(_: Options, loc: runtime.Source_Code_Location, visible: bool) {
	if !visible do return
	wd := parent_find(&pane_procs, loc)
	if wd == nil do return
	clip_set(container_of(wd, Pane_Widget, "wd").previous_clip_rect)
	widget_finish(wd)
	parent_reset(wd)
	container_of(wd.parent, Paned_Widget, "wd").current = nil
}

@(private = "file")
paned_size :: proc(p: ^Paned_Widget) -> f32 {
	content := widget_rect(p, .Content)
	return content.h if p.init.vertical else content.w
}

// Largest gap between panes.
@(private = "file")
paned_handle_space :: proc(p: ^Paned_Widget) -> f32 {
	return max(0, p.init.handle_size.? or_else 4) + 2 * max(0, p.init.handle_margin)
}

// Starts moving from the split which is shown to the current one.
@(private = "file")
paned_animate :: proc(p: ^Paned_Widget) {
	p.state.animated_from = {p.state.split, p.state.gap}
	animation_start(p.id, "_split", 250 * time.Millisecond)
}

@(private = "file")
paned_update_split :: proc(p: ^Paned_Widget) {
	// NaN becomes zero.
	p.split = min(p.ratio^, 1) if p.ratio^ > 0 else 0
	p.gap = paned_handle_space(p)
	if p.narrow do p.split, p.gap = 1 if p.state.pane == .First else 0, 0
	if a, ok := animation_get(p.id, "_split"); ok {
		t := animation_value(a)
		p.split = math.lerp(p.state.animated_from.split, p.split, t)
		p.gap = math.lerp(p.state.animated_from.gap, p.gap, t)
	}
	p.gap = min(p.gap, paned_size(p))
	p.state.split, p.state.gap = p.split, p.gap
}

@(private = "file")
paned_draw_handle :: proc(p: ^Paned_Widget) {
	if p.narrow || !widget_visible(p) do return
	size, gap := paned_size(p), p.gap
	thickness := max(0, p.init.handle_size.? or_else 4)
	edge := paned_handle_space(p) / 2
	rs := widget_rect_scale(p, .Content)
	distance := 0 if mouse_captured(p.id) else p.mouse_distance
	shown_from := max(p.init.handle_show_distance, gap / 2, edge / 2, 2 / rs.s)
	if distance > shown_from do return
	length := f32(0.2)
	if p.init.handle_show_distance > 0 do length *= 1 - clamp((distance - gap / 2) / shown_from, 0, 1)

	center := max(edge, min((size - gap) * p.split + gap / 2, size - edge))
	content := rect_just_size(widget_rect(p, .Content))
	r := Rect{center - thickness / 2, content.h * (1 - length) / 2, thickness, content.h * length}
	if p.init.vertical do r = {content.w * (1 - length) / 2, center - thickness / 2, content.w * length, thickness}
	pane_handle_draw(rect_to_rect_scale(rs, r), p.options)
}

@(private)
pane_handle_draw :: proc(rs: Rect_Scale, opts: Options) {
	corners := corner_rect_finalize(corner_rect_all(min(rs.r.w, rs.r.h) / rs.s), options_theme(opts).corner)
	color := color_opacity(options_color(opts, .Text), 0.5)
	rect_fill(rs.r, corner_rect_to_physical(corners, rs.s), color, fade = 1)
}

@(private = "file")
paned_rect_for :: proc(widget: ^Widget_Data, _: Id, min_size: Size, expand: Expand, gravity: Gravity) -> Rect {
	p := container_of(widget, Paned_Widget, "wd")
	r := rect_just_size(widget_rect(p, .Content))
	pane, ok := p.current.?
	if !ok {
		parents_error(p, "Widgets in paned must be inside of paned_first or paned_second. Parents:")
		return place_in(r, min_size, expand, gravity)
	}

	size := paned_size(p)
	start, length: f32
	if p.collapsed {
		// Panes slide with their full size.
		start = size * (p.split - 1 if pane == .First else p.split)
		length = size
	} else {
		first := (size - p.gap) * p.split
		start = 0 if pane == .First else first + p.gap
		length = max(0, first if pane == .First else size - p.gap - first)
	}
	return {0, start, r.w, length} if p.init.vertical else {start, 0, length, r.h}
}

@(private = "file")
paned_min_size_for_child :: proc(widget: ^Widget_Data, size: Size) {
	p := container_of(widget, Paned_Widget, "wd")
	if p.current == .First do p.first_size = size.h if p.init.vertical else size.w
	p.min_size = size_max(p.min_size, options_pad_size(p.options, size))
}
