package dvui

Slider_Init :: struct {
	vertical:  bool, // It grows from the bottom.
	color_bar: Paint, // The part before the knob. Nil means the fill of the style Highlight.
	disabled:  bool, // It is grayed and ignores all events.
}

// Changes the fraction, which is between 0 and 1. Returns whether it changed.
slider :: proc(
	fraction: ^f32,
	init: Slider_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) {
	defaults := Options {
		name             = "Slider",
		padding          = rect_all(2),
		min_size_content = Size{20, 20},
		style            = .Control,
	}
	o := options_override(defaults, opts)
	if init.disabled do o = options_disabled(o)
	wd := widget_init(o, loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	defer widget_finish(&wd)
	if !init.disabled do tab_index_set(&wd)

	horizontal := !init.vertical
	rs := widget_rect_scale(&wd, .Content)
	knob_size := min(rs.r.w, rs.r.h)
	THICKNESS :: 4
	track := Rect_Physical {
		rs.r.x + knob_size / 2,
		rs.r.y + rs.r.h / 2 - THICKNESS / 2 * rs.s,
		rs.r.w - knob_size,
		THICKNESS * rs.s,
	}
	if !horizontal {
		track = {
			rs.r.x + rs.r.w / 2 - THICKNESS / 2 * rs.s,
			rs.r.y + knob_size / 2,
			THICKNESS * rs.s,
			rs.r.h - knob_size,
		}
	}

	previous := fraction^
	hovered := false
	for &e in events() {
		if init.disabled do break
		if !event_match(&e, wd.id, rs.r) do continue
		#partial switch ev in e.kind {
		case Mouse_Event:
			#partial switch ev.action {
			case .Focus:
				e.handled = true
				focus_set(wd.id, &e)
				continue
			case .Press:
				if !button_is_primary(ev.button) do continue
				mouse_capture(&wd, &e)
			case .Release:
				if !button_is_primary(ev.button) || e.target != wd.id do continue
				e.handled = true
				mouse_release(&e)
				continue
			case .Motion:
				if e.target != wd.id do continue
			case .Position:
				hovered = true
				cursor_set(.Arrow)
				continue
			}
			// Press or motion moves the knob.
			e.handled = true
			if horizontal && track.w > 0 do fraction^ = clamp((ev.pos.x - track.x) / track.w, 0, 1)
			if !horizontal && track.h > 0 do fraction^ = clamp((track.y + track.h - ev.pos.y) / track.h, 0, 1)
		case Key_Event:
			step: f32
			if ev.key == (.Left if horizontal else .Down) do step = -0.05
			if ev.key == (.Right if horizontal else .Up) do step = 0.05
			if step == 0 || ev.action == .Up do continue
			e.handled = true
			fraction^ = clamp(fraction^ + step, 0, 1)
		}
	}
	changed = number_differs(fraction^, previous)
	if changed do refresh()
	if !widget_visible(&wd) do return

	shown := clamp(fraction^, 0, 1)
	before, after := track, track
	knob := Rect_Physical{rs.r.x, rs.r.y, knob_size, knob_size}
	if horizontal {
		before.w *= shown
		after.x += before.w
		after.w -= before.w
		knob.x += (rs.r.w - knob_size) * shown
	} else {
		after.h *= 1 - shown
		before.y += after.h
		before.h -= after.h
		knob.y += (rs.r.h - knob_size) * (1 - shown)
	}
	corners := corner_rect_to_physical(wd.options.corners.? or_else {}, rs.s)
	bar := init.color_bar
	if bar == nil do bar = options_paint({style = .Highlight, theme = opts.theme}, .Fill)
	if init.disabled do bar = color_average(paint_color(bar), options_color(wd.options, .Fill))
	rect_fill(before, corners, bar, fade = 1)
	rect_fill(after, corners, options_paint(wd.options, .Fill), fade = 1)

	fill := paint_lerp(
		options_paint(wd.options, .Fill),
		options_paint(wd.options, .Fill_Hover),
		hover_fade(wd.id, hovered),
	)
	if mouse_captured(wd.id) && !init.disabled do fill = options_paint(wd.options, .Fill_Press)
	knob_corners := corner_rect_to_physical(
		corner_rect_finalize(corner_rect_all(100), options_theme(opts).corner),
		rs.s,
	)
	rect_stroke(rect_inset_all(knob, rs.s / 2), knob_corners, options_paint(wd.options, .Border), rs.s)
	rect_fill(rect_inset_all(knob, rs.s), knob_corners, fill, fade = 1)
	if focused_id() == wd.id && !init.disabled {
		rect_stroke(knob, knob_corners, focus_color(&wd), 2 * rs.s, after = true)
	}
	return
}

Progress_Init :: struct {
	vertical:  bool, // It grows from the bottom.
	color_bar: Paint, // Nil means the fill of the style Highlight.
}

// Shows how much is done. The fraction is between 0 and 1.
progress :: proc(fraction: f32, init: Progress_Init = {}, opts: Options = {}, loc := #caller_location) {
	defaults := Options {
		name             = "Progress",
		padding          = rect_all(2),
		min_size_content = Size{10, 10},
		style            = .Control,
	}
	wd := widget_init(options_override(defaults, opts), loc = loc)
	widget_register(&wd)
	widget_draw_background(&wd)
	defer widget_finish(&wd)
	if !widget_visible(&wd) do return

	rs := widget_rect_scale(&wd, .Content)
	corners := corner_rect_to_physical(wd.options.corners.? or_else {}, rs.s)
	rect_fill(rs.r, corners, options_paint(wd.options, .Fill), fade = 1)
	shown := clamp(fraction, 0, 1)
	if shown == 0 do return
	if init.vertical {
		rs.r.y += rs.r.h * (1 - shown)
		rs.r.h *= shown
	} else {
		rs.r.w *= shown
	}
	bar := options_paint({style = .Highlight, theme = opts.theme}, .Fill)
	rect_fill(rs.r, corners, init.color_bar if init.color_bar != nil else bar, fade = 1)
}
