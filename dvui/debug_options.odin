package dvui

import "base:runtime"
import "core:math"
import "core:reflect"
import "core:slice"
import "core:strings"

// Change of options of one widget made by the user in the debug window.
Option_Edit :: struct {
	id:      Id,
	options: Options, // Only what the user has changed. Without pointers.
	name:    string, // Of the widget.
}

Debug_Options_Page :: enum {
	Layout,
	Style,
	Edited,
}

// Adds the edit from the debug window to options from the application. widget_init does the same, but it is too late
// when the widget computes something from options before it, for example its size from the font. Call it at the
// beginning of the widget, where the current parent, id_extra and loc are the same as for widget_init.
@(private)
options_edited :: proc(opts: Options, loc: runtime.Source_Code_Location) -> Options {
	w := current_window()
	if len(w.option_edits) == 0 do return opts
	id := id_get(opts.id_extra, loc)
	// One widget can be made by more procedures.
	if w.edited_id == id do return opts
	w.edited_id = id
	return option_edits_apply(w, id, opts)
}

@(private)
option_edits_apply :: proc(w: ^Window, id: Id, opts: Options) -> Options {
	for e in w.option_edits do if e.id == id do return options_override(opts, e.options)
	return opts
}

@(private)
option_paint :: proc(o: ^Options, kind: Color_Kind) -> ^Paint {
	switch kind {
	case .Fill:
		return &o.color_fill
	case .Fill_Hover:
		return &o.color_fill_hover
	case .Fill_Press:
		return &o.color_fill_press
	case .Text:
		return &o.color_text
	case .Text_Hover:
		return &o.color_text_hover
	case .Text_Press:
		return &o.color_text_press
	case .Border:
		return &o.color_border
	}
	unreachable()
}

// Shows the window for editing of options.
@(private)
debug_show_options :: proc(w: ^Window) {
	d := &w.debug
	init := Pop_Window_Init {
		title  = "Options",
		open   = &d.edit_options,
		popped = &d.edit_options_popped,
		rect   = &d.options_rect,
	}
	window := debug_window_begin(w, init, {500, 520})
	if window == nil do return
	defer pop_window_end(window)

	target := d.target
	owner := debug_find_window(w, target.window)
	edit: Option_Edit
	index := -1
	if owner != nil do for e, i in owner.option_edits do if e.id == target.id do edit, index = e, i
	// Values which are used now. They are where editing of a field starts.
	info, known := d.info.?
	known &&= info.target == target && target.id != 0 && owner != nil
	now := info.options if known else edit.options
	if known do edit.name = now.name
	previous := edit.options

	if index == -1 && !known {
		label("No shown widget is selected.")
	} else {
		key := owner.ids.states[target.id].key
		label(debug_text(edit.name, target.id, key.file, key.line))
	}
	if box({dir = .Horizontal}) {
		disabled := edit.options == {}
		if button("Copy", {disabled = disabled}) do clipboard_set(options_code(edit.options))
		tooltip("Copies changed options as code in Odin")
		if button("Reset", {disabled = disabled}) do edit.options = {}
		tooltip("Returns options from the application")
	}
	// At the bottom and always with the same height, so controls do not move with each change.
	CODE_HEIGHT :: 80
	code_options := Options {
		expand           = .Horizontal,
		gravity_y        = 1,
		min_size_content = Size{0, CODE_HEIGHT},
		max_size_content = Size{UNLIMITED, CODE_HEIGHT},
		style            = .Content,
	}
	if scroll_area({}, code_options) {
		if text_layout({}, {expand = .Both, background = false, font = w.theme.font_mono}) {
			text_add(options_code(edit.options) if edit.options != {} else "// Nothing is changed.")
		}
	}
	if tabs({}, {expand = .Horizontal}) {
		for page, i in Debug_Options_Page {
			if tab(d.options_page == page, reflect.enum_string(page), opts = {id_extra = i}) do d.options_page = page
		}
	}
	scroll := scroll_area_begin(opts = {expand = .Both, background = false, id_extra = int(d.options_page)})
	defer scroll_area_end(scroll)
	if d.options_page == .Edited {
		debug_edited_page(w)
	} else if index != -1 || known {
		// Fields keep for example whether their sides are linked, but not for another widget.
		if virtual_parent({id_extra = int(target.id)}) {
			if d.options_page == .Layout do debug_layout_page(&edit.options, now, info.rect)
			else do debug_style_page(w, &edit.options, now)
		}
	}
	if edit.options == previous do return
	refresh()
	if edit.options == {} {
		// The page with all edits could have removed it too.
		for e, i in owner.option_edits do if e.id == target.id {
			ordered_remove(&owner.option_edits, i)
			break
		}
		return
	}
	edit.id = target.id
	if index == -1 do append(&owner.option_edits, edit)
	else do owner.option_edits[index] = edit
}

// Nil means that the window was closed.
@(private = "file")
debug_find_window :: proc(w: ^Window, number: int) -> ^Window {
	if w.number == number do return w
	for o in w.os_windows {
		if o.failed do continue
		if found := debug_find_window(&o.window, number); found != nil do return found
	}
	return nil
}

@(private = "file")
debug_edited_page :: proc(w: ^Window) {
	// Returns how many edits there are.
	show_rows :: proc(w: ^Window, d: ^Debug) -> (count: int) {
		removed := -1
		for e, i in w.option_edits {
			target := Debug_Target{w.number, e.id}
			row := tree_leaf_begin({selected = d.target == target}, {id_extra = i})
			if button("Reset") do removed = i
			key := w.ids.states[e.id].key
			label(debug_text(e.name, e.id, key.file, key.line), opts = {gravity_y = 0.5})
			if tree_leaf_end(row) {
				d.target = target
				if d.follow != .None do d.follow = .None
				refresh()
			}
		}
		count = len(w.option_edits)
		if removed != -1 {
			ordered_remove(&w.option_edits, removed)
			refresh()
		}
		for o in w.os_windows {
			if o.failed do continue
			if virtual_parent({id_extra = o.window.number}) do count += show_rows(&o.window, d)
		}
		return
	}
	reset_all :: proc(w: ^Window) {
		clear(&w.option_edits)
		for o in w.os_windows do if !o.failed do reset_all(&o.window)
	}
	count: int
	if tree({}, {expand = .Horizontal}) do count = show_rows(w, &w.debug)
	if count == 0 {
		label("No widget is edited.")
	} else if button("Reset all") {
		reset_all(w)
		refresh()
	}
}

// Without vertical margin rows do not move when editing of a field starts.
@(private = "file")
DEBUG_CELL_OPTIONS :: Options {
	margin = Rect{4, 0, 4, 0},
}

@(private = "file")
debug_layout_page :: proc(edit: ^Options, now: Options, rect: Rect) {
	g := grid_layout_begin({cols = 2})
	defer grid_layout_end(g)
	if debug_field("expand", &edit.expand, now.expand, Expand.None) {
		dropdown_enum(&edit.expand.(Expand), opts = DEBUG_CELL_OPTIONS)
	}
	if debug_field("gravity_x", &edit.gravity_x, now.gravity_x, 0) {
		slider_entry(&edit.gravity_x.(f32), "%v", {min = 0, max = 1, interval = 0.05})
	}
	if debug_field("gravity_y", &edit.gravity_y, now.gravity_y, 0) {
		slider_entry(&edit.gravity_y.(f32), "%v", {min = 0, max = 1, interval = 0.05})
	}
	if debug_field("margin", &edit.margin, now.margin, Rect{}) do debug_sides(&edit.margin.(Rect))
	if debug_field("border", &edit.border, now.border, Rect{}) do debug_sides(&edit.border.(Rect))
	if debug_field("padding", &edit.padding, now.padding, Rect{}) do debug_sides(&edit.padding.(Rect))
	padding := options_pad_size(now, {})
	// Rounded up, so text is not shortened.
	content := Size{math.ceil(max(0, rect.w - padding.w)), math.ceil(max(0, rect.h - padding.h))}
	if debug_field("min_size_content", &edit.min_size_content, now.min_size_content, content) {
		debug_size(&edit.min_size_content.(Size))
	}
	if debug_field("max_size_content", &edit.max_size_content, now.max_size_content, content) {
		debug_size(&edit.max_size_content.(Size))
	}
	if debug_field("rotation", &edit.rotation, now.rotation, 0) {
		slider_entry(&edit.rotation.(f32), "%.2f", {min = -math.PI, max = math.PI})
	}
	if debug_field("tab_index", &edit.tab_index, now.tab_index, 0) {
		text_entry_number(&edit.tab_index.(int), opts = DEBUG_CELL_OPTIONS)
	}
}

@(private = "file")
debug_style_page :: proc(w: ^Window, edit: ^Options, now: Options) {
	d := &w.debug
	if box({dir = .Horizontal}) {
		if tabs({vertical = true}) {
			for kind, i in Color_Kind {
				tab_options := Options {
					id_extra = i,
					padding  = rect_all(3),
					expand   = .Horizontal,
				}
				t := tab_begin(d.edited_color == kind, opts = tab_options)
				paint := option_paint(edit, kind)^
				edited := paint != nil
				now := now
				if !edited do paint = option_paint(&now, kind)^
				swatch := Options {
					min_size_content = Size{12, 12},
					margin           = rect_all(2),
					border           = rect_all(1),
					corners          = corner_rect_all(100, .Round),
					background       = true,
					color_fill       = paint,
					gravity_y        = 0.5,
				}
				spacer(swatch)
				text := strings.to_lower(reflect.enum_string(kind), frame_allocator())
				if edited do text = strings.concatenate({text, " (edited)"}, frame_allocator())
				// There is always space for the longest text.
				text_options := Options {
					min_size_content = Size{125, 0},
					gravity_y        = 0.5,
					padding          = rect_all(2),
				}
				label(text, opts = options_override(t.content_options, text_options))
				if tab_end(t) do d.edited_color = kind
			}
		}
		if box({}, {id_extra = int(d.edited_color)}) {
			paint := option_paint(edit, d.edited_color)
			now := now
			color := paint_color(paint^ if paint^ != nil else option_paint(&now, d.edited_color)^)
			if color_picker(&color, {alpha = true}) do paint^ = color
			if button("Reset color", {disabled = paint^ == nil}) do paint^ = nil
		}
	}
	g := grid_layout_begin({cols = 2})
	defer grid_layout_end(g)
	if debug_field("background", &edit.background, now.background, false) {
		checkbox(&edit.background.(bool), "Fill")
	}
	if debug_field("style", &edit.style, now.style, Style.Content) {
		dropdown_enum(&edit.style.(Style), opts = DEBUG_CELL_OPTIONS)
	}
	if debug_field("corners", &edit.corners, now.corners, Corner_Rect{}) do debug_corners(&edit.corners.(Corner_Rect))

	if debug_field("font", &edit.font, now.font, w.theme.font_body) do if box() {
		font := &edit.font.(Font)
		wide := Options {
			min_size_content = Size{150, 0},
		}
		if box({dir = .Horizontal}) {
			families := make([dynamic]string, frame_allocator())
			for s in w.fonts.sources {
				if !s.substitute && !slice.contains(families[:], s.family) do append(&families, s.family)
			}
			family, _ := slice.linear_search(families[:], font.family)
			if dropdown(&family, families[:]) do font.family, _ = strings.intern_get(&d.strings, families[family])
			dropdown_enum(&font.weight)
			dropdown_enum(&font.style)
		}
		if box({dir = .Horizontal}) {
			slider_entry(&font.size, "size %v", {min = 1, interval = 1})
			slider_entry(&font.line_height_factor, "line_height_factor %.2f", {min = 0}, wide)
		}
		if box({dir = .Horizontal}) {
			slider_entry(&font.letter_spacing, "letter_spacing %.2f", {min = -1, max = 1}, wide)
			slider_entry(&font.underline, "underline %.2f", {min = 0, max = 1}, {min_size_content = Size{90, 0}})
			slider_entry(&font.strike, "strike %.2f", {min = 0, max = 1}, {min_size_content = Size{70, 0}})
		}
	}

	shadow := now.box_shadow.? or_else {}
	if shadow.color == nil do shadow.color = BLACK
	if shadow.offset == nil do shadow.offset = Point{1, 1}
	if shadow.fade == nil do shadow.fade = 2
	if shadow.alpha == nil do shadow.alpha = 0.5
	start: Maybe(Box_Shadow) = shadow if now.box_shadow != nil else nil
	if debug_field("box_shadow", &edit.box_shadow, start, shadow) do if box() {
		s := &edit.box_shadow.(Box_Shadow)
		if box({dir = .Horizontal}) {
			text_entry_color(&s.color.(Color))
			slider_entry(&s.alpha.(f32), "alpha %.2f", {min = 0, max = 1}, {gravity_y = 0.5})
		}
		if box({dir = .Horizontal}) {
			offset := &s.offset.(Point)
			slider_entry(&offset.x, "x %v", {interval = 1}, {min_size_content = Size{50, 0}})
			slider_entry(&offset.y, "y %v", {interval = 1}, {min_size_content = Size{50, 0}})
			slider_entry(&s.fade.(f32), "fade %v", {min = 0, interval = 1}, {min_size_content = Size{60, 0}})
			slider_entry(&s.shrink, "shrink %v", {interval = 1}, {min_size_content = Size{70, 0}})
		}
	}
}

// Two cells of grid_layout. The first one is a checkbox which starts and ends editing of the field. When the result is
// true, the caller makes the second one.
@(private = "file")
debug_field :: proc(name: string, edit: ^Maybe($T), now: Maybe(T), default: T, loc := #caller_location) -> bool {
	edited := edit^ != nil
	if checkbox(&edited, name, opts = {id_extra = 1, gravity_y = 0.5}, loc = loc) {
		edit^ = now.? or_else default if edited else nil
	}
	if edited do return true
	b := strings.builder_make(frame_allocator())
	now := now
	if !write_code(&b, now) do strings.write_string(&b, "nil")
	// Names of fields must have enough space.
	text_options := Options {
		id_extra         = 2,
		gravity_y        = 0.5,
		max_size_content = Size{340, UNLIMITED},
	}
	label(strings.to_string(b), {disabled = true}, text_options, loc)
	return false
}

// Whether all parts have the same value and are edited by one control.
@(private = "file")
debug_linked :: proc(same: bool) -> (linked, changed: bool) {
	state := data_get_ptr_default(parent_get().id, "_linked", same)
	// Reset and another start of editing can bring different values.
	if state^ && !same do state^ = false
	changed = checkbox(state, "All", opts = {gravity_y = 0.5})
	return state^, changed
}

@(private = "file")
debug_sides :: proc(r: ^Rect, loc := #caller_location) {
	b := box_begin({dir = .Horizontal}, loc = loc)
	defer box_end(b)
	linked, changed := debug_linked(r^ == rect_all(r.x))
	if linked {
		changed |= slider_entry(&r.x, "%v", {min = 0, interval = 1}, {min_size_content = Size{44, 0}})
		if changed do r^ = rect_all(r.x)
		return
	}
	sides := [?]^f32{&r.x, &r.y, &r.w, &r.h}
	for side, i in sides {
		format := [?]string{"x %v", "y %v", "w %v", "h %v"}
		slider_entry(side, format[i], {min = 0, interval = 1}, {id_extra = i + 1, min_size_content = Size{44, 0}})
	}
}

@(private = "file")
debug_size :: proc(s: ^Size, loc := #caller_location) {
	b := box_begin({dir = .Horizontal}, loc = loc)
	defer box_end(b)
	slider_entry(&s.w, "w %v", {min = 0, interval = 1})
	slider_entry(&s.h, "h %v", {min = 0, interval = 1})
}

@(private = "file")
debug_corners :: proc(corners: ^Corner_Rect) {
	outer := box_begin({dir = .Horizontal})
	defer box_end(outer)
	all := Corner_Rect{corners.tl, corners.tl, corners.tl, corners.tl}
	linked, changed := debug_linked(corners^ == all)
	if box() {
		parts := [?]^Corner{&corners.tl, &corners.tr, &corners.br, &corners.bl}
		names := [?]string{"tl", "tr", "br", "bl"}
		for c, i in parts[:1 if linked else 4] {
			row := box_begin({dir = .Horizontal}, {id_extra = i})
			defer box_end(row)
			if !linked do label(names[i], opts = {gravity_y = 0.5, min_size_content = Size{14, 0}})
			changed |= dropdown_enum(&c.style, opts = DEBUG_CELL_OPTIONS)
			slider_options := Options {
				min_size_content = Size{50, 0},
				gravity_y        = 0.5,
			}
			if c.style == .Square do continue
			changed |= slider_entry(&c.x, "x %v", {min = 0, interval = 1}, slider_options)
			if c.style != .Nudge && c.style != .Angular && c.style != .Theme do continue
			changed |= slider_entry(&c.y, "y %v", {min = 0, interval = 1}, slider_options)
		}
	}
	if linked && changed do corners^ = {corners.tl, corners.tl, corners.tl, corners.tl}
}

// Writes fields which are set as a struct literal. It expects that the package is imported as dvui.
@(private)
options_code :: proc(o: Options) -> string {
	allocator := frame_allocator()
	o := o
	fields := make([dynamic]string, allocator)
	length := 2 * len("{}")
	for field in reflect.struct_fields_zipped(Options) {
		b := strings.builder_make(allocator)
		strings.write_string(&b, field.name)
		strings.write_string(&b, " = ")
		value := any{rawptr(uintptr(&o) + field.offset), field.type.id}
		if field.name == "id_extra" || !write_code(&b, value) do continue
		append(&fields, strings.to_string(b))
		length += strings.builder_len(b) + len(", ")
	}
	if length <= 100 do return strings.concatenate({"{", strings.join(fields[:], ", ", allocator), "}"}, allocator)
	return strings.concatenate({"{\n\t", strings.join(fields[:], ",\n\t", allocator), ",\n}"}, allocator)
}

// Writes a value of a type used in Options. The result is false when it is not set, then nothing is written.
@(private = "file")
write_code :: proc(b: ^strings.Builder, value: any) -> bool {
	switch v in value {
	case f32:
		buf: [64]u8
		strings.write_string(b, "dvui.UNLIMITED" if v == UNLIMITED else number_format(buf[:], v))
		return true
	case int:
		strings.write_int(b, v)
		return true
	case bool:
		strings.write_string(b, "true" if v else "false")
		return true
	case string:
		if v == "" do return false
		strings.write_quoted_string(b, v)
		return true
	case Paint:
		// The other types are known from the field.
		color := v.(Color) or_return
		strings.write_string(b, "dvui.Color")
		return write_code(b, color)
	case Color:
		strings.write_byte(b, '{')
		for component, i in v {
			if i > 0 do strings.write_string(b, ", ")
			strings.write_int(b, int(component))
		}
		strings.write_byte(b, '}')
		return true
	case Corner_Rect:
		if v == corner_rect_all(v.tl.x, v.tl.style) {
			strings.write_string(b, "dvui.corner_rect_all(")
			_ = write_code(b, v.tl.x)
			strings.write_string(b, ", ")
			_ = write_code(b, v.tl.style)
			strings.write_byte(b, ')')
			return true
		}
	}

	info := reflect.type_info_base(type_info_of(value.id))
	#partial switch variant in info.variant {
	case ^runtime.Type_Info_Union:
		inner := reflect.get_union_variant(value)
		return inner != nil && write_code(b, inner)
	case ^runtime.Type_Info_Enum:
		name, _ := reflect.enum_name_from_value_any(value)
		strings.write_byte(b, '.')
		strings.write_string(b, name)
		return true
	case ^runtime.Type_Info_Array:
		strings.write_byte(b, '{')
		for i in 0 ..< variant.count {
			if i > 0 do strings.write_string(b, ", ")
			_ = write_code(b, reflect.index(value, i))
		}
		strings.write_byte(b, '}')
		return true
	case ^runtime.Type_Info_Struct:
		// Others have only a few fields, so names are not needed.
		named := value.id == Font || value.id == Box_Shadow
		strings.write_byte(b, '{')
		first := true
		for field in reflect.struct_fields_zipped(value.id) {
			part := any{rawptr(uintptr(value.data) + field.offset), field.type.id}
			if named && reflect.is_nil(part) do continue
			if !first do strings.write_string(b, ", ")
			first = false
			if named {
				strings.write_string(b, field.name)
				strings.write_string(b, " = ")
			}
			_ = write_code(b, part)
		}
		strings.write_byte(b, '}')
		return true
	}
	return false
}
