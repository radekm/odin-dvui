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
	opts := opts
	opts = options_edited(opts, loc)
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

	hovered := false
	if !init.disabled {
		// The top is 0 for the knob, but 1 for the slider.
		pos := [2]f32{fraction^, 0} if horizontal else {0, 1 - fraction^}
		moved: bool
		moved, hovered = knob_move(&wd, track, rs.r, {1, 0} if horizontal else {0, 1}, &pos)
		if moved {
			previous := fraction^
			fraction^ = pos.x if horizontal else 1 - pos.y
			changed = number_differs(fraction^, previous)
		}
	}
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
	knob_draw(&wd, knob, fill, init.disabled)
	return
}

// Lets the user move a knob by the mouse and arrows. Its position is a fraction of the track, {0, 0} is the top left
// corner. It moves only in axes which are 1, the other ones are 0.
@(private)
knob_move :: proc(
	wd: ^Widget_Data,
	track, mouse_area: Rect_Physical,
	axes: [2]f32,
	pos: ^[2]f32,
) -> (
	moved: bool,
	hovered: bool,
) {
	for &e in events() {
		if !event_match(&e, wd.id, mouse_area) do continue
		#partial switch ev in e.kind {
		case Mouse_Event:
			#partial switch ev.action {
			case .Focus:
				e.handled = true
				focus_set(wd.id, &e)
				continue
			case .Press:
				if !button_is_primary(ev.button) do continue
				mouse_capture(wd, &e)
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
			moved = true
			if axes.x != 0 && track.w > 0 do pos.x = clamp((ev.pos.x - track.x) / track.w, 0, 1)
			if axes.y != 0 && track.h > 0 do pos.y = clamp((ev.pos.y - track.y) / track.h, 0, 1)
		case Key_Event:
			direction, _ := arrow_direction(ev)
			step := 0.05 * ([2]f32)(direction) * axes
			if step == {} || ev.action == .Up do continue
			e.handled = true
			moved = true
			pos.x = clamp(pos.x + step.x, 0, 1)
			pos.y = clamp(pos.y + step.y, 0, 1)
		}
	}
	return
}

@(private)
knob_draw :: proc(wd: ^Widget_Data, knob: Rect_Physical, fill: Paint, disabled: bool) {
	s := wd.rect_scale.s
	corners := corner_rect_finalize(corner_rect_all(100), options_theme(wd.options).corner)
	physical_corners := corner_rect_to_physical(corners, s)
	rect_stroke(rect_inset_all(knob, s / 2), physical_corners, options_paint(wd.options, .Border), s)
	rect_fill(rect_inset_all(knob, s), physical_corners, fill, fade = 1)
	if focus_is_shown(wd.id) && !disabled {
		rect_stroke(knob, physical_corners, focus_color(wd), 2 * s, after = true)
	}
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
