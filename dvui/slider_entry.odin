package dvui

import "base:intrinsics"
@(require) import "core:fmt"
@(require) import "core:math"
@(require) import "core:strings"

Slider_Entry_Init :: struct {
	min, max: Maybe(f64),
	interval: f64, // Step for dragging and arrows, counted from the limit. Zero means any value.
	label:    string, // Shown instead of the value.
	disabled: bool, // It is grayed and ignores all events. Writing is canceled.
}

@(private = "file")
Slider_Entry_State :: struct {
	start_x:     f32, // Where the mouse was pressed.
	start_value: f64,
	dragging:    bool, // The finger moved far enough. Otherwise it wants to write.
	min_size:    Size, // Of the content before writing.
	writing:     bool,
	// The following ones are used only for writing.
	buf:         [64]u8,
	size:        int, // Of the text in buf.
	selection:   Text_Selection,
	changed:     bool, // The user changed the text.
}

// Slider with the value in it. The value can also be written after pressing Enter, clicking with Ctrl (Cmd on macOS)
// or tapping by a finger. Enter or leaving the widget confirms the written value and Escape cancels it. Written
// values do not have to be multiples of the interval.
//
//     dvui.slider_entry(&zoom, "Zoom %.2f", {min = 0.1, max = 2})
//
// The value can have any integer or float type. The format is for core:fmt, the default one shows 3 decimal places
// of floats. When some limit is missing, the value changes faster further from the other limit or from the place
// where dragging started. Returns whether the value changed.
slider_entry :: proc(
	value: ^$T,
	format := "",
	init: Slider_Entry_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) where intrinsics.type_is_integer(T) ||
	intrinsics.type_is_float(T) {
	defaults := Options {
		name       = "Slider_Entry",
		margin     = rect_all(4),
		border     = Rect{},
		padding    = rect_all(2),
		corners    = corner_rect_all(2),
		background = true,
		style      = .Control,
	}
	defaults.min_size_content = font_size_m(options_font(opts), 10, 1)
	o := options_override(defaults, opts)
	low, high := number_limits(T, init.min, init.max)
	id := id_get(o.id_extra, loc)
	state := data_get_ptr_default(id, "_slider_entry", Slider_Entry_State{})
	previous := value^
	if init.disabled {
		o = options_disabled(o)
		state.writing = false
	}

	if state.writing {
		text := strings.builder_from_bytes(state.buf[:])
		append(&text.buf, string(state.buf[:state.size]))
		// The same ID keeps keyboard focus.
		entry_init := Text_Entry_Init {
			selection          = &state.selection,
			allowed_characters = number_characters(T),
		}
		o.min_size_content = state.min_size
		text_changed, enter := text_entry(&text, entry_init, o, loc)
		state.size = len(text.buf)
		state.changed ||= text_changed
		escape := false
		for &e in events() {
			ev, is_key := e.kind.(Key_Event)
			if !is_key || e.handled || e.target != id || ev.action != .Down || ev.key != .Escape do continue
			e.handled = true
			escape = true
		}
		if !enter && !escape && focused_id() == id do return
		state.writing = false
		refresh()
		// Without a change keep digits which are not in the text.
		if escape || !state.changed do return
		written, status := number_parse(strings.to_string(text), low, high)
		if status != .Empty && status != .Invalid do value^ = written
		return number_differs(value^, previous)
	}

	wd := widget_init(o, &button_procs, loc)
	widget_register(&wd)
	if !init.disabled do tab_index_set(&wd)
	rs := widget_rect_scale(&wd, .Content)
	knob_size := min(rs.r.w, rs.r.h)
	track_x, track_w := rs.r.x + knob_size / 2, rs.r.w - knob_size
	has_min, has_max := init.min != nil, init.max != nil
	low_f, high_f := f64(low), f64(high)

	hovered := false
	for &e in events() {
		if state.writing || init.disabled do break
		if !event_match(&e, id, rs.r) do continue
		current := f64(value^)
		if current != current do current = 0
		new_value := current
		#partial switch ev in e.kind {
		case Mouse_Event:
			touch := button_is_touch(ev.button)
			#partial switch ev.action {
			case .Focus:
				e.handled = true
				focus_set(id, &e)
				continue
			case .Press:
				if !button_is_primary(ev.button) do continue
				e.handled = true
				ctrl := Mods{.Left_Control, .Right_Control}
				when ODIN_OS == .Darwin do ctrl = {.Left_Command, .Right_Command}
				if ev.mods & ctrl != {} {
					state.writing = true
					continue
				}
				mouse_capture(&wd, &e)
				state.start_x = ev.pos.x
				state.start_value = current
				state.dragging = !touch
			case .Release:
				if !button_is_primary(ev.button) || e.target != id do continue
				e.handled = true
				mouse_release(&e)
				if !state.dragging do state.writing = true
				continue
			case .Motion:
				if e.target != id do continue
				e.handled = true
				w := current_window()
				moved := ev.pos - w.pointers[pointer_index(ev.button)].press_pos
				if max(abs(moved.x), abs(moved.y)) > DRAG_THRESHOLD * w.natural_scale do state.dragging = true
			case .Position:
				hovered = true
				cursor_set(.Arrow)
				continue
			}
			if !state.dragging || track_w <= 0 do continue

			// Without both limits the change grows exponentially with the distance in logical units.
			exponential :: proc(from: f64, distance: f32) -> f64 {
				base := 0.1
				if from != 0 do base *= math.pow(10, math.floor(math.log10(abs(from))))
				return (math.exp(f64(distance) * 0.02) - 1) * base
			}
			origin := low_f
			switch {
			case has_min && has_max:
				new_value = low_f + f64(clamp((ev.pos.x - track_x) / track_w, 0, 1)) * (high_f - low_f)
			case has_min:
				new_value = low_f + exponential(low_f, max(0, ev.pos.x - track_x) / rs.s)
			case has_max:
				origin = high_f
				new_value = high_f - exponential(high_f, max(0, track_x + track_w - ev.pos.x) / rs.s)
			case:
				origin = state.start_value
				distance := (ev.pos.x - state.start_x) / rs.s
				change := exponential(origin, abs(distance))
				new_value = origin - change if distance < 0 else origin + change
			}
			at_end := has_min && has_max && ev.pos.x >= track_x + track_w
			if init.interval > 0 && !at_end {
				new_value = origin + init.interval * math.round((new_value - origin) / init.interval)
			}

		case Key_Event:
			if ev.action == .Up do continue
			if (ev.key == .Enter || ev.key == .Kp_Enter) && ev.action == .Down && !mouse_captured(id) {
				e.handled = true
				state.writing = true
				continue
			}
			if ev.key != .Left && ev.key != .Right do continue
			e.handled = true
			step := init.interval
			if step <= 0 {
				step = abs(current) * 0.05
				if has_min && has_max do step = (high_f - low_f) * 0.05
				else if current == 0 do step = 0.005
				when intrinsics.type_is_integer(T) do step = max(step, 1)
			}
			new_value = current - step if ev.key == .Left else current + step
			if init.interval > 0 {
				// Do not collect rounding errors.
				origin := low_f if has_min else high_f if has_max else 0
				multiple := origin + step * math.round((new_value - origin) / step)
				if abs(multiple - new_value) < step / 1000 do new_value = multiple
			}
		}
		// Large integers are not exact in f64, so do not change them without a reason.
		if new_value != current do value^ = clamp(number_from_f64(T, new_value), low, high)
	}
	if number_differs(value^, previous) do refresh()

	if state.writing {
		refresh()
		state.size = copy(state.buf[:], number_format(state.buf[:], value^))
		state.selection = {0, state.size, .After}
		state.changed = false
	}

	drawn := wd
	fill, fill_hover := options_paint(o, .Fill), options_paint(o, .Fill_Hover)
	drawn.options.color_fill = paint_lerp(fill, fill_hover, hover_fade(id, hovered))
	widget_draw_background(&drawn)
	if has_min && has_max && widget_visible(&wd) {
		fraction := (f64(value^) - low_f) / (high_f - low_f) if high_f > low_f else 0
		knob := Rect_Physical{rs.r.x, rs.r.y, knob_size, knob_size}
		knob.x += (rs.r.w - knob_size) * f32(clamp(fraction, 0, 1))
		corners := corner_rect_to_physical(wd.options.corners.? or_else {}, rs.s)
		color := options_paint(o, .Fill_Press)
		if init.disabled do color = color_average(paint_color(color), options_color(o, .Fill))
		rect_fill(knob, corners, color, fade = 1)
	}

	parent_set(&wd)
	text := init.label
	if text == "" {
		default_format := "%.3f" when intrinsics.type_is_float(T) else "%d"
		text = fmt.aprintf(format if format != "" else default_format, value^, allocator = frame_allocator())
	}
	label(text, opts = options_override(options_strip(o), {gravity_x = 0.5, gravity_y = 0.5}))
	padding := options_pad_size(o, {})
	state.min_size = {wd.min_size.w - padding.w, wd.min_size.h - padding.h}
	if !init.disabled do widget_draw_focus(&wd)
	widget_finish(&wd)
	parent_reset(&wd)
	return number_differs(value^, previous)
}
