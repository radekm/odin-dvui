package dvui

import "base:intrinsics"
import "base:runtime"
@(require) import "core:fmt"
import "core:mem"
import "core:strings"

// Why the text in text_entry_number or text_entry_color cannot be used.
Text_Entry_Status :: enum {
	Valid,
	Empty,
	Invalid,
	Too_Small,
	Too_Big,
}

Text_Entry_Number_Init :: struct {
	min, max:     Maybe(f64),
	placeholder:  string, // Shown when there is no text.
	show_min_max: bool, // The placeholder shows limits.
	status_out:   ^Text_Entry_Status, // Receives the status in each frame.
	disabled:     bool, // See Text_Entry_Init.
}

// Lets the user write a number of any integer or float type:
//
//     if dvui.text_entry_number(&count, {min = 1, max = 100}) do resize_table(count)
//
// Returns whether the value changed and whether the user pressed Enter. The value changes during writing, but only
// when the text is valid. Otherwise the value stays and the entry has a red outline. When the application changes
// the value, the text changes too.
text_entry_number :: proc(
	value: ^$T,
	init: Text_Entry_Number_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
	enter: bool,
) where intrinsics.type_is_integer(T) ||
	intrinsics.type_is_float(T) #optional_ok {
	placeholder := init.placeholder
	if init.show_min_max && placeholder == "" {
		buf_min, buf_max: [64]u8
		low, has_low := init.min.?
		high, has_high := init.max.?
		low_text, high_text := number_format(buf_min[:], low), number_format(buf_max[:], high)
		allocator := frame_allocator()
		switch {
		case has_low && has_high:
			placeholder = fmt.aprintf("(min: %s, max: %s)", low_text, high_text, allocator = allocator)
		case has_low:
			placeholder = fmt.aprintf("(min: %s)", low_text, allocator = allocator)
		case has_high:
			placeholder = fmt.aprintf("(max: %s)", high_text, allocator = allocator)
		}
	}
	init := init
	te := Typed_Entry {
		value = {value, typeid_of(T)},
		init = {placeholder = placeholder, allowed_characters = number_characters(T), disabled = init.disabled},
		status_out = init.status_out,
		data = &init,
		format = proc(buf: []u8, value: rawptr, _: rawptr) -> string {
			return number_format(buf, (^T)(value)^)
		},
		parse = proc(text: string, value: rawptr, data: rawptr) -> (status: Text_Entry_Status) {
			init := (^Text_Entry_Number_Init)(data)
			(^T)(value)^, status = number_parse(text, number_limits(T, init.min, init.max))
			return
		},
	}
	return typed_entry(&te, options_override({name = "Text_Entry_Number"}, opts), loc)
}

Text_Entry_Color_Init :: struct {
	no_alpha:    bool, // The color is always opaque and the user cannot write alpha.
	placeholder: string, // Shown when there is no text. The default is an example of a color.
	status_out:  ^Text_Entry_Status, // Receives the status in each frame.
	disabled:    bool, // See Text_Entry_Init.
}

// Lets the user write a color in one of formats supported by color_from_hex. Otherwise it is like text_entry_number.
text_entry_color :: proc(
	value: ^Color,
	init: Text_Entry_Color_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
	enter: bool,
) #optional_ok {
	o := options_override({name = "Text_Entry_Color"}, opts)
	if o.min_size_content == nil {
		o.min_size_content = font_text_size(options_font(o), "#DDDDDD" if init.no_alpha else "#DDDDDDDD")
	}
	init := init
	te := Typed_Entry {
		value = value^,
		init = {
			placeholder = init.placeholder if init.placeholder != "" else "#ff00ff",
			allowed_characters = "#0123456789abcdefABCDEF",
			disabled = init.disabled,
		},
		status_out = init.status_out,
		data = &init,
		format = proc(buf: []u8, value: rawptr, data: rawptr) -> string {
			c := (^Color)(value)^
			if c.a == 0xff || (^Text_Entry_Color_Init)(data).no_alpha do return color_to_hex(c, frame_allocator())
			return fmt.bprintf(buf, "#%02x%02x%02x%02x", c.r, c.g, c.b, c.a)
		},
		parse = proc(text: string, value: rawptr, data: rawptr) -> Text_Entry_Status {
			if text == "" do return .Empty
			color, ok := color_from_hex(text)
			if !ok || (color.a != 0xff && (^Text_Entry_Color_Init)(data).no_alpha) do return .Invalid
			(^Color)(value)^ = color
			return .Valid
		},
	}
	return typed_entry(&te, o, loc)
}

@(private = "file")
Typed_Entry :: struct {
	value:      any,
	init:       Text_Entry_Init,
	status_out: ^Text_Entry_Status,
	data:       rawptr, // For the following procedures.
	format:     proc(buf: []u8, value: rawptr, data: rawptr) -> string,
	// Sets the value only when the text is valid.
	parse:      proc(text: string, value: rawptr, data: rawptr) -> Text_Entry_Status,
}

@(private = "file")
Typed_Entry_State :: struct {
	type:  typeid, // Nil means that the text must be made from the value.
	value: [16]u8, // The last known value. When it differs from the current one, the application changed it.
	buf:   [64]u8,
	size:  int, // Of the text in buf.
}

@(private = "file")
typed_entry :: proc(te: ^Typed_Entry, opts: Options, loc: runtime.Source_Code_Location) -> (changed, enter: bool) {
	id := id_get(opts.id_extra, loc)
	state := data_get_ptr_default(id, "_typed_entry", Typed_Entry_State{})
	value := mem.any_to_bytes(te.value)
	if state.type != te.value.id || string(state.value[:len(value)]) != string(value) {
		state.type = te.value.id
		copy(state.value[:], value)
		state.size = copy(state.buf[:], te.format(state.buf[:], te.value.data, te.data))
	}

	text := strings.builder_from_bytes(state.buf[:])
	append(&text.buf, string(state.buf[:state.size]))
	wd: Widget_Data
	text_changed: bool
	text_changed, enter = text_entry(&text, te.init, options_override(opts, {data_out = &wd}), loc)
	if opts.data_out != nil do opts.data_out^ = wd
	state.size = len(text.buf)

	parsed: [2]u128 // Aligned for all types.
	status := te.parse(strings.to_string(text), &parsed, te.data)
	if te.status_out != nil do te.status_out^ = status
	if status == .Valid {
		new_value := mem.ptr_to_bytes(&parsed)[:len(value)]
		if (text_changed || enter) && string(new_value) != string(value) {
			copy(value, new_value)
			copy(state.value[:], new_value)
			changed = true
			refresh()
		}
		return
	}
	if status == .Empty && focused_id() != id {
		// The user left it, show the value again.
		state.type = nil
		refresh()
	}
	if !widget_visible(&wd) do return
	rs := widget_rect_scale(&wd, .Border)
	corners := corner_rect_to_physical(wd.options.corners.? or_else {}, rs.s)
	color := options_paint({style = .Err, theme = opts.theme}, .Fill)
	rect_stroke(rect_outset_all(rs.r, rs.s), corners, color, 3 * rs.s, after = true)
	return
}
