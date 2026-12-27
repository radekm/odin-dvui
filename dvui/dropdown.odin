package dvui

import "base:intrinsics"
import "base:runtime"
@(require) import "core:reflect"
@(require) import "core:strings"

Dropdown_Init :: struct {
	placeholder: string, // Shown when nothing is chosen. The default is "Select ...".
	// The user cannot return to no choice. Only for Maybe.
	no_clear:    bool,
	disabled:    bool, // It is grayed and ignores all events.
}

Dropdown_Enum_Init :: struct {
	// Shown instead of names from the code, in the order in which they are in the enum.
	names:       []string,
	placeholder: string, // See Dropdown_Init.
	no_clear:    bool, // See Dropdown_Init.
	disabled:    bool, // It is grayed and ignores all events.
}

Dropdown_Menu_Init :: struct {
	icon:     []byte, // In the TinyVG format, shown before the text.
	disabled: bool, // It is grayed and ignores all events.
}

Dropdown_Widget :: struct {
	using box:       Box_Widget,
	disabled:        bool,
	state:           ^Dropdown_State,
	floating:        ^Floating_Menu, // Nil when the menu is closed.
	content_options: Options, // For widgets in it. Has colors for the current state.
}

@(private)
Dropdown_State :: struct {
	using menu:     Menu_State,
	selected_y:     f32, // Position of the selected item in the menu.
	press_pos:      Point_Physical, // Where the mouse was when the menu was opened.
	moved:          bool, // The mouse has moved from there.
	ignore_release: bool, // The mouse button is still held after opening.
}

@(private)
dropdown_procs := Widget_Procs {
	rect_for           = box_rect_for,
	min_size_for_child = box_min_size_for_child,
}

// Shows the chosen one of more texts and lets the user choose another one from a menu:
//
//     if dvui.dropdown(&size, {"Small", "Medium", "Large"}) do resize()
//
// The choice is an index of any integer type or Maybe with it. Nil and an index outside of entries mean that nothing is
// chosen. Returns whether the choice changed.
dropdown :: proc {
	dropdown_index,
	dropdown_maybe_index,
}

// Like dropdown, but the choice is a value of an enum or Maybe with it. Texts are names from the enum with spaces
// instead of underscores or names from init.
dropdown_enum :: proc {
	dropdown_enum_value,
	dropdown_maybe_enum_value,
}

dropdown_index :: proc(
	choice: ^$T,
	entries: []string,
	init: Dropdown_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) where intrinsics.type_is_integer(T) {
	index := int(choice^)
	dropdown_choose(&index, entries, false, init, opts, loc) or_return
	choice^ = T(index)
	return true
}

dropdown_maybe_index :: proc(
	choice: ^Maybe($T),
	entries: []string,
	init: Dropdown_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) where intrinsics.type_is_integer(T) {
	value, chosen := choice.?
	index := int(value) if chosen else -1
	dropdown_choose(&index, entries, !init.no_clear, init, opts, loc) or_return
	choice^ = T(index) if index != -1 else nil
	return true
}

dropdown_enum_value :: proc(
	choice: ^$T,
	init: Dropdown_Enum_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) where intrinsics.type_is_enum(T) {
	value: Maybe(T) = choice^
	init := init
	init.no_clear = true
	dropdown_maybe_enum_value(&value, init, opts, loc) or_return
	choice^ = value.?
	return true
}

dropdown_maybe_enum_value :: proc(
	choice: ^Maybe($T),
	init: Dropdown_Enum_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) where intrinsics.type_is_enum(T) {
	fields := reflect.enum_fields_zipped(T)
	names := make([]string, len(fields), frame_allocator())
	index := -1
	for field, i in fields {
		if value, chosen := choice.?; chosen && index == -1 && T(field.value) == value do index = i
		if i < len(init.names) {
			names[i] = init.names[i]
		} else {
			names[i], _ = strings.replace_all(field.name, "_", " ", frame_allocator())
		}
	}
	basic_init := Dropdown_Init{init.placeholder, init.no_clear, init.disabled}
	dropdown_choose(&index, names, !init.no_clear, basic_init, opts, loc) or_return
	choice^ = T(fields[index].value) if index != -1 else nil
	return true
}

// Shows any text and lets the user choose from a menu, which is made by the block:
//
//     if dvui.dropdown_menu(tools[current].name) {
//         for tool, i in tools {
//             if dvui.menu_item(tool.name, {icon = tool.icon, selected = i == current}, {id_extra = i}) do current = i
//         }
//     }
//
// The menu is placed so that the selected item is over the text.
@(require_results)
@(deferred_in_out = dropdown_menu_end_of_block)
dropdown_menu :: proc(
	text: string,
	init: Dropdown_Menu_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	open: bool,
) {
	d := dropdown_begin(init, opts, loc)
	o := options_override(d.content_options, {gravity_y = 0.5})
	if init.icon != nil do icon(init.icon, opts = options_override(o, {margin = Rect{w = 6 if text != "" else 0}}))
	if text != "" do label(text, opts = o)
	if dropdown_open(d) do return true
	dropdown_end(d)
	return false
}

@(private)
dropdown_menu_end_of_block :: proc(
	_: string,
	_: Dropdown_Menu_Init,
	_: Options,
	loc: runtime.Source_Code_Location,
	open: bool,
) {
	if !open do return
	if wd := parent_find(&dropdown_procs, loc); wd != nil do dropdown_end(container_of(wd, Dropdown_Widget, "wd"))
}

// Dropdown with any content, which is placed as in a horizontal box:
//
//     d := dvui.dropdown_begin()
//     color_sample(color)
//     dvui.label("Color", opts = d.content_options)
//     if dvui.dropdown_open(d) {
//         if dvui.menu_item("Red") do color = dvui.RED
//     }
//     dvui.dropdown_end(d)
//
// The icon from settings is not shown.
@(require_results)
dropdown_begin :: proc(
	init: Dropdown_Menu_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> ^Dropdown_Widget {
	defaults := Options {
		name       = "Dropdown",
		margin     = rect_all(4),
		padding    = rect_all(6),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
		style      = .Control,
	}
	o := options_override(defaults, options_edited(opts, loc))
	if init.disabled do o = options_disabled(o)
	w := current_window()
	d := new(Dropdown_Widget, frame_allocator())
	d.wd = widget_init(o, &dropdown_procs, loc)
	d.disabled = init.disabled
	d.init = {dir = .Horizontal}
	if previous, ok := data_get(d.id, "_box", Box_Children); ok do d.previous = previous
	d.state = data_get_ptr_default(d.id, "_dropdown", Dropdown_State{})
	state := d.state
	widget_register(d)

	hovered := false
	r := widget_rect_scale(d, .Border).r
	if init.disabled {
		state.open = 0
	} else {
		tab_index_set(d)
		for &e in events() {
			if !event_match(&e, d.id, r) do continue
			toggled, by_mouse := false, false
			#partial switch ev in e.kind {
			case Mouse_Event:
				switch ev.action {
				case .Focus:
					e.handled = true
					focus_set(d.id, &e)
				case .Press:
					if !button_is_primary(ev.button) do break
					e.handled = true
					if button_is_touch(ev.button) {
						// The user may want to scroll.
						mouse_capture(d, &e)
					} else {
						// The mouse is not captured, so the user can release the button over an item to choose it.
						toggled, by_mouse = true, true
					}
				case .Release:
					if !button_is_primary(ev.button) do break
					e.handled = true
					state.ignore_release = false
					if e.target != d.id do break
					mouse_release(&e)
					toggled = rect_contains(r, ev.pos)
				case .Motion:
					if e.target == d.id && mouse_dragged(&e) do mouse_release(&e)
				case .Position:
					hovered = true
				}
			case Key_Event:
				direction, _ := arrow_direction(ev)
				if ev.action != .Down || !(keybind_match(ev, .Activate) || direction == {0, 1}) do break
				e.handled = true
				toggled = true
			}
			if !toggled do continue
			refresh()
			if state.open != 0 {
				state.open = 0
				continue
			}
			state^ = {
				open           = d.id,
				enter          = true,
				press_pos      = w.pointers[0].pos,
				ignore_release = by_mouse,
			}
		}
	}

	drawn := d.wd
	if fade := hover_fade(d.id, hovered); fade > 0 {
		drawn.options.color_fill = paint_lerp(options_paint(o, .Fill), options_paint(o, .Fill_Hover), fade)
		drawn.options.color_text = paint_lerp(options_paint(o, .Text), options_paint(o, .Text_Hover), fade)
	}
	if hovered do drawn.options.ninepatch_fill = options_ninepatch(o, .Hover)
	d.content_options = options_strip(drawn.options)
	widget_draw_background(&drawn)
	parent_set(d)

	size := font_text_height(options_font(o))
	arrow: Widget_Data
	arrow_opts := Options {
		min_size_content = Size{size, size},
		margin           = Rect{x = 6},
		gravity_x        = 1,
		gravity_y        = 0.5,
		data_out         = &arrow,
	}
	spacer(arrow_opts)
	if widget_visible(&arrow) {
		draw_chevron(widget_rect_scale(&arrow, .Content).r, options_paint(drawn.options, .Text))
	}
	return d
}

// Starts adding items to the menu when it is open. The menu is ended by dropdown_end.
@(require_results)
dropdown_open :: proc(d: ^Dropdown_Widget) -> (open: bool) {
	state := d.state
	if state.open == 0 do return false
	w := current_window()
	border := widget_rect_scale(d, .Border)
	// Texts of the dropdown and of the selected item are at the same place, because both have the same padding.
	from := border.r
	edge := rect_all(FLOATING_MENU_BORDER + FLOATING_MENU_PADDING)
	from.x -= edge.x * border.s
	from.y -= (edge.y + state.selected_y) * border.s
	opts := Options {
		min_size_content = rect_size(widget_rect(d, .Border)),
		font             = d.options.font,
		theme            = d.options.theme,
	}
	f := floating_menu_begin({owner = &state.menu, dropdown = d}, from, .None, opts, d.loc)
	d.floating = f

	visible := widget_rect_scale(f.scroll, .Content).r
	for &e in events() {
		switch ev in e.kind {
		case Mouse_Event:
			#partial switch ev.action {
			case .Motion:
				moved := ev.pos - state.press_pos
				if max(abs(moved.x), abs(moved.y)) <= DRAG_THRESHOLD * w.natural_scale do break
				state.moved = true
				state.ignore_release = false
			case .Release:
				// The first click only opens the menu, although the mouse is already over the selected item.
				if state.ignore_release && ev.button == .Left && e.subwindow == f.id do e.handled = true
				state.ignore_release = false
			case .Position:
				if !state.moved || e.target != 0 || ev.pos.x < visible.x || ev.pos.x > visible.x + visible.w do break
				scroll_drag(ev.pos, widget_rect_scale(f.menu, .Border).r)
			}
		case Key_Event:
			// The mouse outside of the menu should not scroll it back.
			state.moved = false
			state.press_pos = w.pointers[0].pos
		case Wheel_Event, Text_Event:
		}
	}
	return true
}

dropdown_end :: proc(d: ^Dropdown_Widget) {
	if d.floating != nil do floating_menu_end(d.floating)
	if !d.disabled do widget_draw_focus(d)
	box_end(d)
}

@(private = "file")
dropdown_choose :: proc(
	index: ^int, // -1 means nothing.
	entries: []string,
	can_clear: bool,
	init: Dropdown_Init,
	opts: Options,
	loc: runtime.Source_Code_Location,
) -> (
	changed: bool,
) {
	placeholder := init.placeholder if init.placeholder != "" else "Select ..."
	chosen := index^
	nothing := chosen < 0 || chosen >= len(entries)
	d := dropdown_begin({disabled = init.disabled}, opts, loc)
	defer dropdown_end(d)
	o := options_override(d.content_options, {gravity_y = 0.5})
	if nothing do o.color_text = color_opacity(options_color(o, .Text), 0.65)
	label(placeholder if nothing else entries[chosen], opts = o)

	if !dropdown_open(d) do return false
	if can_clear {
		item := menu_item_begin({selected = nothing})
		faded := color_opacity(options_color(item.content_options, .Text), 0.65)
		label(placeholder, opts = options_override(item.content_options, {color_text = faded}))
		menu_item_end(item)
		if item.chosen do chosen = -1
	}
	for entry, i in entries do if menu_item(entry, {selected = i == index^}, {id_extra = i}) do chosen = i
	changed = chosen != index^
	index^ = chosen
	return
}

// Arrow made of two lines. Down shows that something opens a menu.
@(private)
draw_chevron :: proc(r: Rect_Physical, color: Paint, up := false) {
	center, size := rect_center(r), min(r.w, r.h) / 4
	height := -size if up else size
	path: Path
	path_add_point(&path, center + {-size, -height / 2})
	path_add_point(&path, center + {0, height / 2})
	path_add_point(&path, center + {size, -height / 2})
	path_stroke({path}, color, max(1, size / 2.5))
}
