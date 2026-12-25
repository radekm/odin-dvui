package dvui

import "base:runtime"
import "core:math"

Tabs_Init :: struct {
	vertical:        bool, // Tabs are below each other and the content belongs to the right of them.
	no_focus_border: bool,
}

Tabs_Widget :: struct {
	init:         Tabs_Init,
	scroll:       ^Scroll_Area_Widget,
	group:        ^Focus_Group_Widget,
	box:          ^Box_Widget,
	active:       ^Tab_Widget, // Nil until it is made.
	focused_seen: bool, // A tab with focus was made.
}

Tab_Init :: struct {
	// When it is given, the tab has a cross which sets it to false. The middle button of the mouse and Close_Tab from
	// Window.keybinds do the same.
	open:     ^bool,
	disabled: bool, // It is grayed and ignores all events.
}

Tab_Widget :: struct {
	using box:       ^Box_Widget,
	tabs:            ^Tabs_Widget,
	tab_init:        Tab_Init,
	active:          bool,
	pressed:         bool,
	content_options: Options, // For widgets in the tab. Has colors for the current state.
}

@(private)
Tabs_State :: struct {
	// The active tab is scrolled into view when something of this changes.
	active:   Id,
	rect:     Rect,
	viewport: Size,
	focused:  Id, // The last tab with focus.
}

// Row of tabs. The application remembers which one is active and makes its content:
//
//     if dvui.tabs({}, {expand = .Horizontal}) {
//         if dvui.tab(page == .Colors, "Colors") do page = .Colors
//         if dvui.tab(page == .Fonts, "Fonts") do page = .Fonts
//     }
//     switch page {
//     ...
//     }
//
// Tabs which do not fit can be scrolled. The active one is scrolled into view when it changes.
@(require_results)
@(deferred_in = tabs_end_of_block)
tabs :: proc(init: Tabs_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = tabs_begin(init, opts, loc)
	return true
}

@(private)
tabs_end_of_block :: proc(_: Tabs_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&focus_group_procs, loc); wd != nil {
		tabs_end(container_of(wd, Focus_Group_Widget, "wd").tabs)
	}
}

// Like tabs, but it must be ended by tabs_end.
@(require_results)
tabs_begin :: proc(init: Tabs_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Tabs_Widget {
	t := new(Tabs_Widget, frame_allocator())
	t.init = init
	scroll_init := Scroll_Area_Init {
		vertical       = .None,
		horizontal     = .Auto,
		horizontal_bar = .Hide,
	}
	if init.vertical do scroll_init = {vertical_bar = .Hide}
	t.scroll = scroll_area_begin(scroll_init, options_override({name = "Tabs"}, opts), loc)
	dir := Direction.Vertical if init.vertical else Direction.Horizontal
	t.group = radio_group_begin({dir = dir}, {tab_index = opts.tab_index}, loc)
	t.group.tabs = t
	// The margin is a space for the focus border.
	margin := Rect{2, 0, 0, 0} if init.vertical else Rect{0, 2, 0, 0}
	t.box = box_begin({dir = dir}, {margin = margin, expand = .Both})

	// Line between tabs and the content. The active tab covers it.
	rs := widget_rect_scale(t.scroll, .Content)
	thickness := max(1, math.round(rs.s))
	line := rs.r
	if init.vertical {
		line.x, line.w = math.round(line.x + line.w) - thickness, thickness
	} else {
		line.y, line.h = math.round(line.y + line.h) - thickness, thickness
	}
	rect_fill(line, {}, options_paint(t.scroll.outer.options, .Border))
	return t
}

tabs_end :: proc(t: ^Tabs_Widget) {
	box_end(t.box)
	w := current_window()
	s := t.scroll
	state := data_get_ptr_default(t.group.id, "_tabs", Tabs_State{})

	subwindow := w.current_subwindow
	if t.focused_seen {
		state.focused = subwindow.focused
	} else if state.focused != subwindow.focused {
		state.focused = 0
	} else if state.focused != 0 && w.focused_subwindow == subwindow && t.active != nil && !t.active.tab_init.disabled {
		// The tab with focus was closed, so arrows should continue from the one which replaced it.
		focus_set(t.active.id)
	}

	if t.active != nil {
		a := t.active
		if state.active != a.id || state.rect != a.rect || state.viewport != s.info.viewport_size {
			state.active, state.rect, state.viewport = a.id, a.rect, s.info.viewport_size
			// The area could have been already scrolled in this frame.
			scrolled := Point_Physical((s.info.offset - s.frame_offset) * s.rect_scale.s)
			_ = scroll_area_show(s, rect_offset(a.rect_scale.r, -scrolled))
		}
	}
	focus_group_end(t.group)
	scroll_area_end(s)
}

// One tab inside of tabs. Returns whether the user chose it by clicking or by an arrow.
@(require_results)
tab :: proc(
	active: bool,
	text: string,
	init: Tab_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	chosen: bool,
) {
	t := tab_begin(active, init, opts, loc)
	label(text, opts = options_override(t.content_options, {gravity_y = 0.5}))
	return tab_end(t)
}

// Tab with any content. Children are placed next to each other and they can be buttons:
//
//     t := dvui.tab_begin(page == .Colors)
//     dvui.icon(palette, opts = t.content_options)
//     dvui.label("Colors", opts = t.content_options)
//     if dvui.tab_end(t) do page = .Colors
@(require_results)
tab_begin :: proc(active: bool, init: Tab_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Tab_Widget {
	t := new(Tab_Widget, frame_allocator())
	t.tab_init = init
	t.active = active
	for wd := parent_get(); wd != nil && t.tabs == nil && !wd.subwindow; wd = wd.parent {
		if wd.procs == &focus_group_procs do t.tabs = container_of(wd, Focus_Group_Widget, "wd").tabs
	}
	if t.tabs == nil {
		parents_error(parent_get(), "Tab is not inside of tabs. Parents:")
		t.tabs = new(Tabs_Widget, frame_allocator())
	}

	ROUND :: Corner{.Theme, 5, 5}
	vertical := t.tabs.init.vertical
	line := f32(0 if active else 1) // Only the active tab covers the line under tabs.
	o := Options {
		name       = "Tab",
		background = true,
		style      = .Control,
		padding    = rect_all(6),
	}
	if vertical {
		o.gravity_x = 1
		o.margin = Rect{0, 2, line, 2}
		o.corners = Corner_Rect{ROUND, CORNER_SQUARE, CORNER_SQUARE, ROUND}
	} else {
		o.gravity_y = 1
		o.margin = Rect{2, 0, 2, line}
		o.corners = Corner_Rect{ROUND, ROUND, CORNER_SQUARE, CORNER_SQUARE}
	}
	if active {
		font := options_font(opts)
		font.weight = .Bold
		o.font = font
		o.style = .Window
		o.border = Rect{1, 1, 0, 1} if vertical else Rect{1, 1, 1, 0}
	}
	o = options_override(o, opts)
	if init.disabled do o = options_disabled(o)
	t.box = box_register({dir = .Horizontal}, o, loc)
	if active do t.tabs.active = t

	// Clicks are processed at the end, so widgets in the tab can use them first.
	hovered := false
	if !init.disabled {
		tab_index_set(t)
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if ev.action == .Position && event_match(&e, t) do hovered = true
		}
	}

	// Only colors and ninepatches change.
	drawn := t.wd
	fade := hover_fade(t.id, hovered)
	t.pressed = !init.disabled && mouse_captured(t.id)
	if t.pressed {
		drawn.options.color_fill = options_paint(o, .Fill_Press)
		drawn.options.color_text = options_paint(o, .Text_Press)
		drawn.options.ninepatch_fill = options_ninepatch(o, .Press)
	} else if fade > 0 {
		drawn.options.color_fill = paint_lerp(options_paint(o, .Fill), options_paint(o, .Fill_Hover), fade)
		drawn.options.color_text = paint_lerp(options_paint(o, .Text), options_paint(o, .Text_Hover), fade)
	}
	if hovered && !t.pressed do drawn.options.ninepatch_fill = options_ninepatch(o, .Hover)
	t.content_options = options_strip(drawn.options)
	widget_draw_background(&drawn)
	parent_set(t)
	if init.open == nil do return t

	// It is before the content, so a long text is shortened.
	cross_options := Options {
		name             = "Tab_Cross",
		margin           = Rect{6, 0, 0, 0},
		gravity_x        = 1,
		gravity_y        = 0.5,
		min_size_content = size_all(font_text_height(options_font(o))),
	}
	cross := widget_init(options_override(t.content_options, cross_options))
	widget_register(&cross)
	defer widget_finish(&cross)
	cross_hovered := false
	if !init.disabled {
		for &e in events() {
			// Closing does not take focus from other widgets.
			ev := e.kind.(Mouse_Event) or_continue
			if ev.action == .Focus && event_match(&e, &cross) do e.handled = true
		}
		clicked: bool
		clicked, cross_hovered = widget_clicked(&cross)
		if clicked do init.open^ = false
	}
	if !widget_visible(&cross) do return t
	rs := widget_rect_scale(&cross, .Content)
	color := options_color(t.content_options, .Text)
	opacity := 0.3 if mouse_captured(cross.id) else 0.15 * hover_fade(cross.id, cross_hovered)
	if opacity > 0 {
		rect_fill(rs.r, corner_rect_to_physical(corner_rect_all(1000, .Round), 1), color_opacity(color, opacity), fade = 1)
	}
	cross_draw(rs.r, color)
	return t
}

// Returns whether the user chose the tab by clicking or by an arrow.
@(require_results)
tab_end :: proc(t: ^Tab_Widget) -> (chosen: bool) {
	if !t.tab_init.disabled {
		for &e in events() {
			if t.tab_init.open == nil do break
			if !event_match(&e, t) do continue
			close := false
			#partial switch ev in e.kind {
			case Mouse_Event:
				if ev.button != .Middle do break
				if ev.action == .Press {
					e.handled = true
					mouse_capture(t, &e)
				} else if ev.action == .Release && e.target == t.id {
					e.handled = true
					mouse_release(&e)
					close = rect_contains(widget_rect_scale(t, .Border).r, ev.pos)
				}
			case Key_Event:
				close = ev.action == .Down && keybind_match(ev, .Close_Tab)
				if close do e.handled = true
			}
			if !close do continue
			t.tab_init.open^ = false
			refresh()
		}
		clicked, _ := widget_clicked(t)
		chosen = radio_group_choose(t.id, t.active, clicked)
		// It was already drawn.
		if mouse_captured(t.id) != t.pressed do refresh()
	}

	if current_window().current_subwindow.focused == t.id do t.tabs.focused_seen = true
	if focused_id() == t.id && !t.tab_init.disabled && !t.tabs.init.no_focus_border && widget_visible(t) {
		rs := widget_rect_scale(t, .Border)
		thickness := 2 * rs.s
		// The border is open at the side with the content.
		r, visible := rs.r, rs.r
		if t.tabs.init.vertical {
			r.w += thickness
			visible = {r.x - thickness, r.y - thickness, r.w, r.h + 2 * thickness}
		} else {
			r.h += thickness
			visible = {r.x - thickness, r.y - thickness, r.w + 2 * thickness, r.h}
		}
		previous := clip(visible)
		rect_stroke(r, corner_rect_to_physical(t.options.corners.?, rs.s), focus_color(t), thickness, after = true)
		clip_set(previous)
	}
	box_end(t)
	return
}
