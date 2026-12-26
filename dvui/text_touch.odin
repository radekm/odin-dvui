package dvui

import "core:math"

// Part under the text by which a finger moves one end of the selection.
@(private = "file")
Text_Handle :: enum {
	Caret, // Both ends at once. Shown when nothing is selected.
	Anchor,
	Cursor,
}

// Shows handles and a menu for the selection of a text. Call it when the field touch in Text_Layout_State is set and
// positions of the text are up to date. ID is the widget which has keyboard focus while the user works with the text.
//
// Returns what the user chose in the menu: Cut, Copy, Paste or Select_All.
@(private)
text_touch :: proc(
	tl: ^Text_Layout_Widget,
	id: Id,
	editable := false,
	password := false,
	caret := false, // Show the handle also when nothing is selected.
) -> (
	action: Maybe(Keybind_Name),
) {
	HANDLE_SIZE :: 36
	w := current_window()
	state, selection := tl.state, tl.selection
	state.handle_held = false
	if focused_id() != id do state.touch = false
	if !state.touch || !widget_visible(tl) do return

	own := Rect_Scale{w.rect_pixels, screen_rect_scale(tl, {}).s}
	content := widget_rect_scale(tl, .Content)
	clip_rect := input_clip_get()
	text_rect := rect_intersect(content.r, clip_rect)
	size := HANDLE_SIZE * w.rect_scale.s
	drag: Maybe(Point_Physical)
	handles_above := false
	for handle in Text_Handle {
		empty := selection.anchor == selection.cursor
		if empty != (handle == .Caret) || (empty && (!caret || tl.text == "")) do continue
		wd := widget_init({name = "Text_Handle", id_extra = int(handle), rect = Rect{}})
		grab := data_get_ptr_default(wd.id, "_grab", Point_Physical{}) // From the finger to the middle of the line.

		// Do it before drawing, so the handle is not late behind the finger.
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if e.handled || e.target != wd.id || ev.action == .Press do continue
			if ev.action != .Position do e.handled = true
			dragged := mouse_dragged(&e)
			if dragged {
				pos := ev.pos + grab^
				if ev.action == .Position do drag = pos
				// Stay in the visible text. The finger is often outside, for example under a single line.
				pos.x = clamp(pos.x, text_rect.x, text_rect.x + text_rect.w - 1)
				pos.y = clamp(pos.y, text_rect.y, text_rect.y + text_rect.h - 1)
				text_pos, affinity := text_position_at(tl, pos)
				// Something must stay selected, otherwise the handle would disappear under the finger.
				if handle == .Caret || (handle == .Anchor && text_pos != selection.cursor) {
					selection.anchor = text_pos
				}
				if handle == .Caret || (handle == .Cursor && text_pos != selection.anchor) {
					selection.cursor, selection.affinity = text_pos, affinity
				}
				state.goal_x = nil
			}
			if ev.action == .Release && button_is_primary(ev.button) {
				mouse_release(&e)
				state.touch_menu = handle != .Caret || (!dragged && !state.touch_menu)
				refresh()
			}
		}

		start, end := text_selection_range(selection^)
		at_start := handle != .Caret && start == (selection.anchor if handle == .Anchor else selection.cursor)
		cursor: Rect
		if handle == .Caret do cursor = text_cursor_rect(tl, start, selection.affinity)
		else if at_start do cursor = text_cursor_rect(tl, start, .After)
		else do cursor = text_cursor_rect(tl, end, .Before)
		line := rect_to_physical(content, cursor)
		// The position can be after a character which is only partially visible.
		visible := !rect_empty(rect_intersect(clip_rect, rect_outset(line, Rect_Physical{line.h / 2, 0, line.h / 2, 0})))

		r := Rect_Physical{line.x, line.y + line.h, size, size}
		if handle == .Caret do r.x -= size / 2
		else if at_start do r.x -= size
		r.x = clamp(r.x, 0, max(0, w.rect_pixels.w - size))
		above := r.y + size > w.rect_pixels.h && line.y >= size
		if above do r.y = line.y - size
		if visible do handles_above ||= above
		wd.rect = rect_from_physical(own, r)

		previous := subwindow_begin(&wd)
		// The hidden handle still exists, so the finger can return it by scrolling.
		if !visible do w.current_subwindow.rect = {}
		for &e in events() {
			ev := e.kind.(Mouse_Event) or_continue
			if !event_match(&e, &wd) do continue
			// The text must keep keyboard focus.
			if ev.action == .Focus do e.handled = true
			if ev.action != .Press || !button_is_primary(ev.button) do continue
			e.handled = true
			mouse_capture(&wd, &e)
			grab^ = rect_center(line) - ev.pos
		}
		state.handle_held ||= mouse_captured(wd.id)
		if visible {
			// A drop with its tip at the text.
			tip := Point_Physical{clamp(line.x, r.x, r.x + size), r.y + size if above else r.y}
			start_angle := f32(2 * math.PI if above else math.PI)
			path: Path
			path_add_point(&path, tip)
			path_add_arc(&path, rect_center(r), size / 2, start_angle, start_angle - math.PI)
			o := Options{style = .Control, theme = tl.options.theme}
			path_fill_convex(path, options_paint(o, .Fill), fade = 1)
			path_stroke({path}, options_paint(o, .Border), w.rect_scale.s, closed = true)
		}
		widget_finish(&wd)
		subwindow_end(previous)
	}
	// It must be outside of the subwindow of the handle.
	if pos, ok := drag.?; ok do scroll_drag(pos, widget_rect_scale(tl, .Border).r)

	start, end := text_selection_range(selection^)
	if !state.touch_menu || state.handle_held || mouse_captured(tl.id) || (start == end && !editable) do return
	first_line := rect_to_physical(content, text_cursor_rect(tl, start, .After))
	last_line := rect_to_physical(content, text_cursor_rect(tl, end, .Before))
	area := rect_union(first_line, last_line)
	// More lines are usually selected in their whole width.
	if first_line.y != last_line.y do area.x, area.w = content.r.x, content.r.w
	area = rect_intersect(clip_rect, rect_outset(area, Rect_Physical{1, 0, 1, 0}))
	if rect_empty(area) do return
	if handles_above do area.y, area.h = area.y - size, area.h + size
	else if tl.text != "" do area.h += size

	buttons: bit_set[Keybind_Name]
	if start != end && !password do buttons += {.Copy}
	if start != end && !password && editable do buttons += {.Cut}
	if editable do buttons += {.Paste}
	if end - start < len(tl.text) do buttons += {.Select_All}

	GAP :: 8
	loc := #location()
	gap := GAP * w.rect_scale.s
	menu_height := (min_size_get(id_get(loc = loc)).? or_else {}).h * own.s
	menu_init := Floating_Widget_Init {
		from         = Point_Physical{area.x + area.w / 2, area.y - gap},
		from_gravity = Gravity{0.5, 0},
	}
	if area.y - gap - menu_height < 0 {
		menu_init.from = Point_Physical{area.x + area.w / 2, area.y + area.h + gap}
		menu_init.from_gravity = Gravity{0.5, 1}
	}
	menu_opts := Options {
		name       = "Text_Menu",
		border     = rect_all(1),
		corners    = CORNER_RECT_DEFAULT,
		background = true,
		style      = .Window,
		theme      = tl.options.theme,
	}
	f := floating_widget_begin(menu_init, menu_opts, loc)
	for &e in events() {
		// The text must keep keyboard focus.
		ev := e.kind.(Mouse_Event) or_continue
		if ev.action == .Focus && e.subwindow == f.id do e.handled = true
	}
	row := box_begin({dir = .Horizontal})
	for button in ([?]Keybind_Name{.Cut, .Copy, .Paste, .Select_All}) {
		if button not_in buttons do continue
		b := button_begin(opts = {id_extra = int(button), margin = rect_all(2), theme = tl.options.theme})
		icon: Widget_Data
		spacer({min_size_content = size_all(20), data_out = &icon})
		if widget_visible(&icon) {
			// Relative to the size of the icon.
			lines: [][]Point_Physical
			#partial switch button {
			case .Cut:
				lines = {{{0.35, 0.65}, {0.72, 0.08}}, {{0.65, 0.65}, {0.28, 0.08}}}
			case .Copy:
				lines = {
					{{0.34, 0.34}, {0.92, 0.34}, {0.92, 0.92}, {0.34, 0.92}, {0.34, 0.34}},
					{{0.2, 0.66}, {0.08, 0.66}, {0.08, 0.08}, {0.66, 0.08}, {0.66, 0.2}},
				}
			case .Paste:
				lines = {
					{{0.34, 0.16}, {0.14, 0.16}, {0.14, 0.94}, {0.86, 0.94}, {0.86, 0.16}, {0.66, 0.16}},
					{{0.34, 0.06}, {0.66, 0.06}, {0.66, 0.28}, {0.34, 0.28}, {0.34, 0.06}},
					{{0.34, 0.5}, {0.66, 0.5}},
					{{0.34, 0.72}, {0.66, 0.72}},
				}
			case .Select_All:
				lines = {
					{{0.08, 0.28}, {0.08, 0.08}, {0.28, 0.08}},
					{{0.72, 0.08}, {0.92, 0.08}, {0.92, 0.28}},
					{{0.92, 0.72}, {0.92, 0.92}, {0.72, 0.92}},
					{{0.28, 0.92}, {0.08, 0.92}, {0.08, 0.72}},
					{{0.3, 0.36}, {0.7, 0.36}},
					{{0.3, 0.64}, {0.7, 0.64}},
				}
			}
			icon_rect := icon.rect_scale.r
			paths := make([dynamic]Path, frame_allocator())
			for line in lines {
				path: Path
				for p in line do path_add_point(&path, rect_top_left(icon_rect) + p * icon_rect.w)
				append(&paths, path)
			}
			if button == .Cut {
				for x in ([?]f32{0.24, 0.76}) {
					path: Path
					center := rect_top_left(icon_rect) + Point_Physical{x, 0.79} * icon_rect.w
					path_add_arc(&path, center, 0.16 * icon_rect.w, 2 * math.PI, 0)
					append(&paths, path)
				}
			}
			color := options_paint(b.content_options, .Text)
			path_stroke(paths[:], color, icon_rect.w * 0.08, end_cap = .Round, join = .Round)
		}
		button_end(b)
		if b.clicked {
			action = button
			// Others can be useful after selecting everything.
			state.touch_menu = button == .Select_All
		}
	}
	box_end(row)
	floating_widget_end(f)
	return
}
