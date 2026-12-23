package dvui

import "base:runtime"
import "core:math"
import "core:time"

Menu_Init :: struct {
	dir: Direction,
}

Menu_Widget :: struct {
	using box:    Box_Widget,
	group:        ^Focus_Group_Widget,
	state:        ^Menu_State,
	floating:     ^Floating_Menu, // Nil when the menu is made by the application by calling menu.
	moved:        bool, // The mouse has moved, so the item under it should be highlighted.
	item_hovered: bool,
	open_shown:   bool, // The item with the open submenu still exists.
}

@(private)
Menu_State :: struct {
	open:          Id, // Item with an open submenu. For context_menu its own ID.
	// Item highlighted by the mouse in a menu which is not floating. It is zero until the user clicks on some item.
	// Floating menus highlight the item with keyboard focus.
	active:        Id,
	hovered:       Id, // The last item which got keyboard focus because of the mouse.
	enter:         bool, // The first widget in the submenu should get keyboard focus.
	submenu_rect:  Rect_Physical, // From the previous frame. Empty when no submenu is shown.
	mouse_from:    Point_Physical, // Where the current movement of the mouse started.
}

Menu_Item_Init :: struct {
	icon:      []byte, // In the TinyVG format, shown before the text.
	shortcut:  string, // Shown at the right edge. The application must process the key itself.
	disabled:  bool, // It is grayed and cannot be chosen.
	keep_open: bool, // Choosing the item does not close the menu.
	// The current choice of dropdown_menu. It gets keyboard focus when the menu opens. Ignored in other menus.
	selected:  bool,
}

Submenu_Init :: struct {
	icon:     []byte, // In the TinyVG format, shown before the text.
	disabled: bool, // It is grayed and cannot be opened.
}

Menu_Item_Widget :: struct {
	using box:       Box_Widget,
	menu:            ^Menu_Widget,
	chosen:          bool,
	content_options: Options, // For widgets in the item. Has colors for the current state.
}

// Menu in its own subwindow, made by submenu, context_menu, popup, dropdown or suggestion.
Floating_Menu :: struct {
	using stack: Stack_Widget,
	outside:     Subwindow_Previous,
	owner:       ^Menu_State, // The menu is shown while its field open is not zero.
	item:        ^Menu_Item_Widget, // Which has opened the menu. Nil when it is not made by submenu.
	popup_open:  ^bool, // Nil when it is not made by popup.
	dropdown:    ^Dropdown_Widget, // Nil when it is not made by dropdown.
	// Nil when it is not made by suggestion. Otherwise nothing in the menu gets keyboard focus and the field active says
	// which item is highlighted.
	suggestion:  ^Suggestion_State,
	appeared:    bool, // It was not shown in the previous frame.
	scroll:      ^Scroll_Area_Widget,
	menu:        ^Menu_Widget, // Nil for popup.
}

@(private)
FLOATING_MENU_BORDER :: 1

@(private)
FLOATING_MENU_PADDING :: 4

@(private)
menu_procs := Widget_Procs {
	rect_for           = box_rect_for,
	min_size_for_child = box_min_size_for_child,
}

@(private)
floating_menu_procs := Widget_Procs {
	rect_for           = stack_rect_for,
	min_size_for_child = stack_min_size_for_child,
}

// Its only child is a floating menu, which has its own position.
@(private)
context_menu_procs := Widget_Procs{}

// Menu which is always visible, usually at the top of a window:
//
//     if dvui.menu({dir = .Horizontal}) {
//         if dvui.submenu("File") {
//             if dvui.menu_item("Open", {shortcut = "Ctrl+O"}) do open_file()
//             if dvui.submenu("Recent") {
//                 for name, i in names do if dvui.menu_item(name, opts = {id_extra = i}) do open_recent(i)
//             }
//         }
//     }
//
// - Tab goes to the whole menu as if it was one widget and arrows move inside of it.
// - Working with the menu by the mouse does not take keyboard focus from other widgets. When focus was in a submenu, it
//   returns after closing.
// - Other widgets can be in the menu too, for example a separator or a checkbox. They do not close it.
@(require_results)
@(deferred_in = menu_end_of_block)
menu :: proc(init: Menu_Init = {}, opts: Options = {}, loc := #caller_location) -> bool {
	_ = menu_begin(init, opts, loc)
	return true
}

@(private)
menu_end_of_block :: proc(_: Menu_Init, _: Options, loc: runtime.Source_Code_Location) {
	if wd := parent_find(&menu_procs, loc); wd != nil do menu_end(container_of(wd, Menu_Widget, "wd"))
}

// Like menu, but it must be ended by menu_end.
@(require_results)
menu_begin :: proc(init: Menu_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Menu_Widget {
	w := current_window()
	m := new(Menu_Widget, frame_allocator())
	m.wd = widget_init(options_override({name = "Menu", style = .Window}, opts), &menu_procs, loc)
	m.init = {dir = init.dir}
	if previous, ok := data_get(m.id, "_box", Box_Children); ok do m.previous = previous
	m.state = data_get_ptr_default(m.id, "_menu", Menu_State{})
	state := m.state
	widget_register(m, scroll_when_focused = false)
	widget_draw_background(m)
	parent_set(m)
	m.group = focus_group_begin({dir = init.dir})

	for e in events() {
		ev := e.kind.(Mouse_Event) or_continue
		if ev.action == .Motion && ev.delta != {} do m.moved = true
		if ev.action != .Position do continue
		if m.moved && init.dir == .Vertical && !rect_empty(state.submenu_rect) {
			// The way to the submenu often goes over other items, which should not close it. Items react when
			// the mouse goes elsewhere or when it stops.
			m.moved = false
			moved := ev.pos - state.mouse_from
			r := state.submenu_rect
			if max(abs(moved.x), abs(moved.y)) >= DRAG_THRESHOLD * w.natural_scale {
				edge := r.x if state.mouse_from.x < r.x + r.w / 2 else r.x + r.w
				t := (edge - state.mouse_from.x) / moved.x if moved.x != 0 else -1
				y := state.mouse_from.y + t * moved.y
				m.moved = t < 0 || y < r.y || y > r.y + r.h
				if !m.moved do state.mouse_from = ev.pos
			}
			if !m.moved do timer_start(m.id, 300 * time.Millisecond)
		}
		if timer_done(m.id) do m.moved = true
		if m.moved do state.mouse_from = ev.pos
	}
	state.submenu_rect = {}
	return m
}

menu_end :: proc(m: ^Menu_Widget) {
	w := current_window()
	state := m.state
	focus_group_end(m.group)

	for &e in events() {
		#partial switch ev in e.kind {
		case Mouse_Event:
			if m.floating == nil {
				// The button was pressed on an item without a submenu.
				if ev.action == .Release && state.open == 0 do state.active = 0
			} else if ev.action == .Focus && event_match(&e, m) {
				// Arrows should work also after a click between items.
				e.handled = true
				focus_set(m.group.id, &e)
			}
		case Key_Event:
			if m.floating == nil || e.handled || ev.action == .Up || !focus_is_inside(m, e.target) do continue
			if ev.key == .Escape {
				e.handled = true
				menu_close()
				continue
			}
			if keybind_match(ev, .Next_Widget) || keybind_match(ev, .Prev_Widget) {
				// There is nowhere to go, because all widgets in the menu are in one group.
				e.handled = true
				continue
			}
			direction := arrow_direction(ev) or_continue
			// They should not scroll or move focus.
			e.handled = true
			if direction.x == 0 || m.floating.item == nil do continue
			parent := m.floating.item.menu
			if direction.x < 0 && parent.init.dir == .Vertical {
				item := parent.state.open
				parent.state.open, parent.state.active = 0, 0
				focus_set(item, &e)
				continue
			}
			for parent.floating != nil && parent.floating.item != nil do parent = parent.floating.item.menu
			if parent.floating != nil || parent.init.dir == .Vertical do continue
			// Open the neighbor of the current submenu.
			stops := w.previous_tab_stops[:]
			next := tab_stop_index(stops, parent.state.open)
			for next != -1 {
				tab_direction := Tab_Direction.Forward if direction.x > 0 else .Backward
				next = tab_stop_find(stops, stops[next].subwindow, next, stops[next].focus_group, tab_direction)
				if next == -1 || !data_get(stops[next].id, "_submenu", bool) do continue
				parent.state.open, parent.state.active = stops[next].id, stops[next].id
				parent.state.enter = true
				refresh()
				break
			}
		}
	}

	if m.floating != nil && m.floating.suggestion != nil {
		// The mouse has left the item which it highlighted.
		owner := m.floating.owner
		if m.moved && !m.item_hovered && owner.active == state.hovered do owner.active = 0
	} else if m.floating != nil {
		s := w.current_subwindow
		// The mouse has left the item which it highlighted.
		if m.moved && !m.item_hovered && state.open == 0 && w.focused != 0 && w.focused == state.hovered {
			focus_set(m.group.id)
		}
		if s.focused != state.open do state.open = 0
	}
	if state.open != 0 && !m.open_shown do state.open, state.active = 0, 0
	box_end(m)
}

// Item of a menu. Returns whether the user chose it, which also closes the whole menu unless keep_open is set.
menu_item :: proc(
	text: string,
	init: Menu_Item_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	chosen: bool,
) {
	item := menu_item_begin(init, opts, loc)
	defer menu_item_end(item)
	menu_item_content(item, text, init.icon, init.shortcut)
	return item.chosen
}

// Item with any content, which is placed as in a horizontal box:
//
//     item := dvui.menu_item_begin()
//     color_sample(color)
//     dvui.label("Red", opts = item.content_options)
//     dvui.menu_item_end(item)
//     if item.chosen do set_color(color)
//
// Icon and shortcut from settings are not shown.
@(require_results)
menu_item_begin :: proc(init: Menu_Item_Init = {}, opts: Options = {}, loc := #caller_location) -> ^Menu_Item_Widget {
	return menu_item_register(init, false, opts, loc)
}

menu_item_end :: proc(item: ^Menu_Item_Widget) {
	box_end(item)
}

// Item which opens another menu. The block is that menu, see menu for an example. It opens after a click, and in
// a floating menu also when the mouse comes over the item.
@(require_results)
@(deferred_in_out = submenu_end_of_block)
submenu :: proc(
	text: string,
	init: Submenu_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	open: bool,
) {
	return submenu_begin(text, init, opts, loc) != nil
}

@(private)
submenu_end_of_block :: proc(
	_: string,
	_: Submenu_Init,
	_: Options,
	loc: runtime.Source_Code_Location,
	open: bool,
) {
	if open do floating_menu_end_of_block(loc)
}

// Like submenu, but it must be ended by floating_menu_end unless the result is nil.
@(require_results)
submenu_begin :: proc(
	text: string,
	init: Submenu_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Menu {
	item := menu_item_register({disabled = init.disabled}, true, opts, loc)
	m := item.menu
	if m.init.dir == .Vertical {
		size := font_text_height(options_font(item.options))
		mark: Widget_Data
		mark_opts := Options {
			min_size_content = Size{size / 2, size},
			margin           = Rect{x = 12},
			gravity_x        = 1,
			gravity_y        = 0.5,
			data_out         = &mark,
		}
		spacer(mark_opts)
		r := mark.rect_scale.r
		if widget_visible(&mark) {
			height := r.h * 0.5
			center := rect_center(r)
			path: Path
			path_add_point(&path, center + {-height / 4, -height / 2})
			path_add_point(&path, center + {height / 4, 0})
			path_add_point(&path, center + {-height / 4, height / 2})
			path_fill_convex(path, options_paint(item.content_options, .Text), fade = 1)
		}
	}
	menu_item_content(item, text, init.icon, "")
	if m.state.open != item.id || init.disabled {
		menu_item_end(item)
		return nil
	}
	avoid := Place_Avoid.Vertical if m.init.dir == .Horizontal else .Horizontal
	from := widget_rect_scale(item, .Border).r
	menu_opts := Options {
		id_extra = opts.id_extra,
		theme    = item.options.theme,
	}
	return floating_menu_begin({owner = m.state, item = item}, from, avoid, menu_opts, loc)
}

// Closes all menus around the current place in the code. Useful for other widgets than menu_item. A popup is closed only
// when the place is not in a menu inside of it.
menu_close :: proc() {
	root: ^Floating_Menu
	in_menu := false
	for wd := parent_get(); wd != nil; wd = wd.parent {
		if wd.procs == &menu_procs {
			in_menu = true
			state := container_of(wd, Menu_Widget, "wd").state
			state.open, state.active = 0, 0
		} else if wd.procs == &floating_menu_procs {
			f := container_of(wd, Floating_Menu, "wd")
			if f.popup_open != nil && in_menu do break
			root = f
			f.owner.open, f.owner.active = 0, 0
			if f.popup_open != nil || f.dropdown != nil || f.suggestion != nil do break
		}
		if wd.subwindow && wd.procs != &floating_menu_procs do break
	}
	refresh()
	if root == nil do return
	// Return focus now, so the application can still move it elsewhere in this frame.
	w := current_window()
	last := w.subwindows[0]
	for s in w.subwindows do if s.focus_order > last.focus_order && !id_is_inside(s.id, root.id) do last = s
	if last != w.focused_subwindow do focus_change(w, last)
}

// Whether new widgets are added to a floating menu, but not to a popup.
@(private)
menu_is_around :: proc() -> bool {
	wd := parent_get()
	for !wd.subwindow && wd.parent != nil do wd = wd.parent
	return wd.procs == &floating_menu_procs && container_of(wd, Floating_Menu, "wd").popup_open == nil
}

Context_Menu_Init :: struct {
	// Where the menu can be opened. Nil means the whole parent. Useful for widgets which do not have children.
	rect: Maybe(Rect_Physical),
}

// Menu which is opened by the right mouse button or by holding a finger:
//
//     if dvui.box() {
//         ...
//         if dvui.context_menu() {
//             if dvui.menu_item("Copy") do copy_all()
//         }
//     }
//
// When more of them are at the same place, the first one in the code is opened. So it is best to have it at the end
// of its parent. Options are for the floating menu.
@(require_results)
@(deferred_in_out = context_menu_end_of_block)
context_menu :: proc(
	init: Context_Menu_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	open: bool,
) {
	return context_menu_begin(init, opts, loc) != nil
}

@(private)
context_menu_end_of_block :: proc(
	_: Context_Menu_Init,
	_: Options,
	loc: runtime.Source_Code_Location,
	open: bool,
) {
	if open do floating_menu_end_of_block(loc)
}

// Like context_menu, but it must be ended by floating_menu_end unless the result is nil.
@(require_results)
context_menu_begin :: proc(
	init: Context_Menu_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Floating_Menu {
	Context_State :: struct {
		using menu: Menu_State,
		pos:        Point_Physical, // Where the menu was opened.
	}
	w := current_window()
	parent := parent_get()
	area := init.rect.? or_else widget_rect_scale(parent, .Border).r
	rs := screen_rect_scale(parent, {})
	wd := new(Widget_Data, frame_allocator())
	r := rect_from_physical(rs, area) if rs.s > 0 else Rect{}
	wd^ = widget_init({id_extra = opts.id_extra, name = "Context_Menu", rect = r}, &context_menu_procs, loc)
	widget_register(wd)
	state := data_get_ptr_default(wd.id, "_context_menu", Context_State{})

	for &e in events() {
		if !event_match(&e, wd.id, area) do continue
		ev := e.kind.(Mouse_Event) or_continue
		if e.target == wd.id {
			// The rest of the touch which has opened the menu.
			e.handled = ev.action != .Position
			if ev.action == .Release do mouse_release(&e)
		} else if ev.action == .Press && ev.button == .Right {
			e.handled = true
			state.open, state.pos = wd.id, ev.pos
			refresh()
		}
	}
	for &pointer, i in w.pointers {
		if !pointer.holding || pointer.hold_subwindow != w.current_subwindow.id do continue
		if !rect_contains(area, pointer.hold_pos) || !rect_contains(w.clip_rect, pointer.hold_pos) do continue
		if left := pointer.hold_start + w.hold_duration - w.frame_time; left > 0 {
			timer_start(wd.id, left)
			continue
		}
		// Widgets under the finger should not be clicked after it.
		pointer.holding = false
		pointer.captured_by = wd.id
		pointer.capture_button = Mouse_Button(int(Mouse_Button.Touch_0) + i - 1)
		pointer.capture_rect = area
		pointer.capture_subwindow = w.current_subwindow.id
		pointer.capture_seen = true
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if pointer_index(ev.button) == i do e.target = wd.id
		}
		state.open, state.pos = wd.id, pointer.hold_pos
		refresh()
	}

	if state.open == 0 {
		widget_finish(wd)
		return nil
	}
	parent_set(wd)
	from := Rect_Physical{state.pos.x, state.pos.y, 0, 0}
	return floating_menu_begin({owner = &state.menu}, from, .None, opts, loc)
}

floating_menu_end :: proc(f: ^Floating_Menu) {
	w := current_window()
	if f.popup_open != nil {
		for &e in events() {
			#partial switch ev in e.kind {
			case Mouse_Event:
				// It is modal, so it gets also events from the outside.
				if ev.action != .Press || e.subwindow != f.id do continue
				if !rect_contains(w.current_subwindow.rect, ev.pos) do f.owner.open = 0
			case Key_Event:
				if e.handled || ev.action != .Down || ev.key != .Escape || !focus_is_inside(f, e.target) do continue
				e.handled = true
				f.owner.open = 0
			}
		}
		if f.owner.open == 0 {
			f.popup_open^ = false
			refresh()
		}
	} else {
		menu_end(f.menu)
	}
	if s := f.suggestion; s != nil {
		if tab_stop_index(w.tab_stops[:], s.active) == -1 do s.active = 0
		s.chosen = 0
		empty := f.menu.current.packed == 0
		if empty != s.empty do refresh()
		s.empty = empty
	} else if f.popup_open == nil && (f.item == nil || f.item.menu.floating == nil) {
		// The user went elsewhere. Focus can be in a submenu or in another subwindow which belongs to the menu.
		outside := !id_is_inside(w.focused_subwindow.id, f.id)
		for e in events() {
			ev, is_mouse := e.kind.(Mouse_Event)
			if !is_mouse || ev.action != .Press || id_is_inside(e.subwindow, f.id) do continue
			// Other buttons do not move focus. The press which has opened the menu is already handled.
			outside ||= !e.handled && !button_is_primary(ev.button)
		}
		if outside do menu_close()
	}
	scroll_area_end(f.scroll)
	widget_finish(f)
	parent_reset(f)
	subwindow_end(f.outside)
	if f.item != nil {
		menu_item_end(f.item)
	} else if f.parent.procs == &context_menu_procs {
		widget_finish(f.parent)
		parent_reset(f.parent)
	}
}

@(private)
floating_menu_end_of_block :: proc(loc: runtime.Source_Code_Location) {
	if wd := parent_find(&floating_menu_procs, loc); wd != nil {
		floating_menu_end(container_of(wd, Floating_Menu, "wd"))
	}
}

// Fields in init say who makes the menu, other ones are set here. With center it is in the middle of from.
@(private)
floating_menu_begin :: proc(
	init: Floating_Menu,
	from: Rect_Physical,
	avoid: Place_Avoid,
	opts: Options,
	loc: runtime.Source_Code_Location,
	center := false,
) -> ^Floating_Menu {
	// Items are as large as if they were directly in the parent.
	w := current_window()
	own := Rect_Scale{w.rect_pixels, screen_rect_scale(parent_get(), {}).s}
	if own.s <= 0 do own.s = w.rect_scale.s
	options := Options {
		id_extra = opts.id_extra,
		name     = opts.name if opts.name != "" else "Floating_Menu",
		tag      = opts.tag,
		data_out = opts.data_out,
		rect     = Rect{},
		theme    = opts.theme,
	}
	f := new_clone(init, frame_allocator())
	f.wd = widget_init(options, &floating_menu_procs, loc)
	owner, item := f.owner, f.item
	is_popup := f.popup_open != nil
	f.appeared = min_size_get(f.id) == nil

	screen, spawner := rect_from_physical(own, own.r), rect_from_physical(own, from)
	wanted := rect_from_point_size(rect_top_left(spawner), rect_size(f.rect))
	if center {
		wanted.x += (spawner.w - wanted.w) / 2
		wanted.y += (spawner.h - wanted.h) / 2
	}
	f.rect = place_on_screen(screen, spawner, wanted, avoid)
	if f.rect.h < wanted.h {
		wanted.w += SCROLL_BAR_SIZE
		if center do wanted.x -= SCROLL_BAR_SIZE / 2
		f.rect = place_on_screen(screen, spawner, wanted, avoid)
	}
	if w.snap_to_pixels {
		f.rect.x = math.round(f.rect.x * own.s) / own.s
		f.rect.y = math.round(f.rect.y * own.s) / own.s
	}

	// Suggestions stay right above the text.
	f.outside = subwindow_begin(f, {modal = is_popup, raisable = f.suggestion == nil})
	if f.appeared || (f.suggestion != nil && f.suggestion.empty) {
		// Only measure items, otherwise the user would see the menu at a wrong place.
		w.current_subwindow.rect = {}
		clip_set({})
	} else {
		owner.submenu_rect = f.rect_scale.r
	}
	parent_set(f)
	if f.suggestion != nil {
		// The user can continue writing after any click.
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if ev.action == .Focus && e.subwindow == f.id do e.handled = true
		}
	}

	defaults := Options {
		border           = rect_all(FLOATING_MENU_BORDER),
		padding          = rect_all(FLOATING_MENU_PADDING),
		corners          = CORNER_RECT_DEFAULT,
		min_size_content = Size{20, 20},
	}
	look := options_override(defaults, opts)
	look.id_extra, look.tag, look.data_out = 0, "", nil
	look.rect, look.margin, look.expand = nil, Rect{}, .Both
	f.scroll = scroll_area_begin({}, look)
	s := w.current_subwindow
	if is_popup {
		if w.focused_subwindow == s && s.focused == 0 {
			// It gets Escape. Tab starts with the first widget.
			focus_set(f.id)
			s.tab_restart = {}
		}
		return f
	}

	inner := Options {
		expand         = .Horizontal,
		ninepatch_fill = &ninepatch_none,
		font           = look.font,
		theme          = look.theme,
	}
	f.menu = menu_begin({}, inner)
	f.menu.floating = f
	if f.suggestion != nil {
		f.suggestion.group = f.menu.group.id
		return f
	}

	// A submenu opened by the mouse from a floating menu gets focus when the mouse comes over it.
	is_root := item == nil || item.menu.floating == nil
	if (f.appeared && (is_root || owner.enter)) || (w.focused_subwindow == s && s.focused == 0) {
		focus_set(f.menu.group.id)
	}
	if owner.enter {
		// The user already sees the menu from the previous frame.
		stops := w.previous_tab_stops[:]
		if group := tab_stop_index(stops, f.menu.group.id); group != -1 {
			owner.enter = false
			if first := tab_stop_find(stops, f.id, -1, group, .Forward); first != -1 do focus_set(stops[first].id)
		}
	}
	return f
}

@(private = "file")
menu_item_register :: proc(
	init: Menu_Item_Init,
	is_submenu: bool,
	opts: Options,
	loc: runtime.Source_Code_Location,
) -> ^Menu_Item_Widget {
	w := current_window()
	m: ^Menu_Widget
	for wd := parent_get(); wd != nil && m == nil && !wd.subwindow; wd = wd.parent {
		if wd.procs == &menu_procs do m = container_of(wd, Menu_Widget, "wd")
	}
	assert(m != nil, "The item is not in a menu", loc)
	state := m.state

	defaults := Options {
		name           = "Submenu" if is_submenu else "Menu_Item",
		padding        = rect_all(6),
		corners        = CORNER_RECT_DEFAULT,
		style          = .Control,
		// Items should not look like buttons.
		ninepatch_fill = &ninepatch_none,
		expand         = .Horizontal if m.init.dir == .Vertical else .None,
		font           = m.options.font,
		theme          = m.options.theme,
	}
	o := options_override(defaults, opts)
	if init.disabled do o = options_disabled(o)
	item := new(Menu_Item_Widget, frame_allocator())
	item.wd = widget_init(o, &box_procs, loc)
	item.menu = m
	item.init = {dir = .Horizontal}
	if previous, ok := data_get(item.id, "_box", Box_Children); ok do item.previous = previous
	widget_register(item)

	suggestion := m.floating.suggestion if m.floating != nil else nil
	hovered: bool
	if !init.disabled {
		tab_index_set(item)
		if suggestion != nil && suggestion.active == item.id {
			if suggestion.chosen == item.id do item.chosen = true
			if suggestion.scroll_to_active do scroll_to_rect(item.rect_scale.r)
			suggestion.scroll_to_active = false
		}
		if f := m.floating; init.selected && f != nil && f.dropdown != nil && f.appeared {
			focus_set(item.id)
			f.owner.enter = false
			// Positions of items are not known yet, but sizes of the previous ones are.
			f.dropdown.state.selected_y = m.current.min_space
		}
		if is_submenu do data_set(item.id, "_submenu", true)
	}
	r := widget_rect_scale(item, .Border).r
	for &e in events() {
		if init.disabled || !event_match(&e, item.id, r) do continue
		open := false
		#partial switch ev in e.kind {
		case Mouse_Event:
			switch ev.action {
			case .Focus:
				e.handled = true
				if m.floating != nil do focus_set(item.id, &e)
			case .Press:
				if !button_is_primary(ev.button) do break
				e.handled = true
				// The mouse is not captured, so the user can press it here and release it over another item. Fingers
				// can also scroll the menu.
				if button_is_touch(ev.button) do mouse_capture(item, &e)
				if m.floating == nil && state.open == item.id {
					state.open, state.active = 0, 0
				} else {
					if m.floating == nil do state.active = item.id
					if suggestion != nil do suggestion.active = item.id
					state.open, state.enter = 0, false
					open = is_submenu
				}
				refresh()
			case .Release:
				if !button_is_primary(ev.button) do break
				e.handled = true
				if e.target == item.id do mouse_release(&e)
				highlighted := w.focused == item.id if m.floating != nil else state.active == item.id
				if suggestion != nil do highlighted = suggestion.active == item.id
				if !is_submenu && highlighted && rect_contains(r, ev.pos) do item.chosen = true
			case .Motion:
				if e.target != item.id || !mouse_dragged(&e) do break
				// The user probably wanted to scroll.
				mouse_release(&e)
				if m.floating == nil && !is_submenu do state.active = 0
			case .Position:
				hovered = true
				m.item_hovered = true
				if !m.moved || e.target != 0 || (m.floating == nil && state.active == 0) do break
				if suggestion != nil {
					suggestion.active = item.id
					state.hovered = item.id
				} else if m.floating != nil {
					focus_set(item.id)
					state.hovered = item.id
				} else {
					state.active = item.id
				}
				if state.open == item.id do break
				if state.open != 0 do refresh()
				state.open, state.enter = 0, false
				open = is_submenu
			}
		case Key_Event:
			if ev.action != .Down do break
			activated := keybind_match(ev, .Activate)
			direction, _ := arrow_direction(ev)
			enter := Point_Physical{0, 1} if m.init.dir == .Horizontal else {1, 0}
			if !activated && !(is_submenu && direction == enter) do break
			e.handled = true
			if is_submenu {
				open = true
				state.enter = true
				if m.floating == nil do state.active = item.id
			} else {
				item.chosen = true
			}
		}
		if open {
			state.open = item.id
			refresh()
		}
	}
	if state.open == item.id && !init.disabled do m.open_shown = true
	if item.chosen {
		refresh()
		if !init.keep_open do menu_close()
	}

	drawn := item.wd
	fade := hover_fade(item.id, hovered && m.floating == nil)
	highlighted := focused_id() == item.id || (state.active == item.id && !is_submenu)
	if suggestion != nil do highlighted = suggestion.active == item.id
	if highlighted {
		highlight := Options {
			style = .Highlight,
			theme = o.theme,
		}
		drawn.options.color_fill = o.color_fill_hover if o.color_fill_hover != nil else options_paint(highlight, .Fill)
		drawn.options.color_text = o.color_text_hover if o.color_text_hover != nil else options_paint(highlight, .Text)
	} else if state.open == item.id {
		drawn.options.color_fill = options_paint(o, .Fill_Hover)
		drawn.options.color_text = options_paint(o, .Text_Hover)
	} else if fade > 0 {
		drawn.options.color_fill = paint_lerp(options_paint(o, .Fill), options_paint(o, .Fill_Hover), fade)
		drawn.options.color_text = paint_lerp(options_paint(o, .Text), options_paint(o, .Text_Hover), fade)
	}
	if highlighted || state.open == item.id || fade > 0 do drawn.options.background = true
	item.content_options = options_strip(drawn.options)
	widget_draw_background(&drawn)
	parent_set(item)
	return item
}

@(private = "file")
menu_item_content :: proc(item: ^Menu_Item_Widget, text: string, tvg: []byte, shortcut: string) {
	o := options_override(item.content_options, {gravity_y = 0.5})
	if shortcut != "" {
		label(shortcut, opts = options_override(o, {gravity_x = 1, margin = Rect{x = 24}}))
	}
	if tvg != nil do icon(tvg, opts = options_override(o, {margin = Rect{w = 6 if text != "" else 0}}))
	if text != "" do label(text, opts = o)
}
