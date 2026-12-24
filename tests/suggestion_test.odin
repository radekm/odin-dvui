package tests

import "../dvui"
import "core:math/rand"
import "core:strings"
import "core:testing"
import "core:time"

@(private = "file")
CITIES := []string{"Brno", "Praha", "Plzeň", "Pardubice"}

@(private = "file")
Suggestion_Test :: struct {
	using wt:    Widget_Test,
	city:        strings.Builder,
	size:        strings.Builder,
	entry:       dvui.Widget_Data,
	combo:       dvui.Widget_Data,
	outside:     dvui.Widget_Data,
	items:       [4]dvui.Widget_Data, // Zero when the item was not shown.
	suggest:     dvui.Suggestion_Init,
	combo_init:  dvui.Combo_Box_Init,
	no_suggest:  bool,
	multiline:   bool,
	changes:     int, // Of the combo box.
	enters:      [2]int,
	chosen:      Maybe(int),
	last_chosen: Maybe(int),
}

@(private = "file", deferred_in = suggestion_test_end)
suggestion_test_begin :: proc(st: ^Suggestion_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(st, t, content_scale)
	st.backend.pixel_size = {600, 400}
	st.backend.window_size = {600, 400}
	st.city = strings.builder_make()
	st.size = strings.builder_make()
	st.combo_init.chosen_out = &st.chosen
}

@(private = "file")
suggestion_test_end :: proc(st: ^Suggestion_Test, t: ^testing.T, content_scale: f32) {
	strings.builder_destroy(&st.city)
	strings.builder_destroy(&st.size)
	widget_test_end(st, t, content_scale)
}

@(private = "file")
suggestion_frame :: proc(wt: ^Widget_Test) {
	st := container_of(wt, Suggestion_Test, "wt")
	st.items = {}
	if _, enter := dvui.text_entry(&st.city, {multiline = st.multiline}, {data_out = &st.entry}); enter {
		st.enters[0] += 1
	}
	if !st.no_suggest {
		if dvui.suggestion(&st.entry, st.suggest) {
			for name, i in CITIES {
				if !strings.has_prefix(name, strings.to_string(st.city)) do continue
				if dvui.menu_item(name, opts = {id_extra = i, data_out = &st.items[i]}) {
					dvui.text_entry_set(&st.entry, &st.city, name)
				}
			}
		}
	}
	changed, enter := dvui.combo_box(&st.size, {"10", "12", "14"}, st.combo_init, {data_out = &st.combo})
	if changed do st.changes += 1
	if enter do st.enters[1] += 1
	if st.chosen != nil do st.last_chosen = st.chosen
	dvui.button("Outside", opts = {rect = dvui.Rect{300, 200, 0, 0}, data_out = &st.outside})
}

@(private = "file")
expect_suggestion :: proc(st: ^Suggestion_Test, shown: bit_set[0 ..< 4], text: string, loc := #caller_location) {
	settle(st, suggestion_frame, loc)
	actual: bit_set[0 ..< 4]
	for wd, i in st.items do if wd.id != 0 do actual += {i}
	testing.expect_value(st.t, actual, shown, loc)
	testing.expect_value(st.t, strings.to_string(st.city), text, loc)
}

@(private = "file")
keys :: proc(st: ^Suggestion_Test, keys: ..dvui.Key) {
	for key in keys {
		press_key(st, key)
		settle(st, suggestion_frame)
	}
}

@(test)
test_suggestion :: proc(t: ^testing.T) {
	st: Suggestion_Test
	suggestion_test_begin(&st, t)
	expect_suggestion(&st, {}, "")
	mouse_click(&st, st.entry)
	expect_suggestion(&st, {0, 1, 2, 3}, "")
	entry := dvui.widget_rect_scale(&st.entry, .Border).r
	testing.expect_value(t, st.window.subwindows[1].rect.y, entry.y + entry.h)
	testing.expect_value(t, st.window.subwindows[1].rect.w, entry.w)
	testing.expect_value(t, st.window.focused, st.entry.id)

	// Writing continues.
	dvui.window_add_text(&st.window, "P")
	expect_suggestion(&st, {1, 2, 3}, "P")
	// Enter without a highlighted item belongs to the entry.
	keys(&st, .Enter)
	testing.expect_value(t, st.enters[0], 1)
	expect_suggestion(&st, {}, "P")

	keys(&st, .Down)
	expect_suggestion(&st, {1, 2, 3}, "P")
	keys(&st, .Down, .Down, .Enter)
	expect_suggestion(&st, {}, "Plzeň")
	testing.expect_value(t, st.enters[0], 1)
	testing.expect_value(t, st.window.focused, st.entry.id)
	// The cursor is at the end and the change can be undone.
	dvui.window_add_text(&st.window, "!")
	expect_suggestion(&st, {}, "Plzeň!")
	undo := dvui.Mods{.Left_Command} when ODIN_OS == .Darwin else dvui.Mods{.Left_Control}
	press_key(&st, .Z, undo)
	expect_suggestion(&st, {2}, "Plzeň")
	press_key(&st, .Z, undo)
	expect_suggestion(&st, {1, 2, 3}, "P")

	// After the last item no item is highlighted. Up starts with the last one.
	keys(&st, .Down, .Down, .Down, .Down, .Enter)
	testing.expect_value(t, st.enters[0], 2)
	keys(&st, .Up, .Up, .Enter)
	expect_suggestion(&st, {}, "Pardubice")

	// Escape only closes it.
	keys(&st, .Up, .Escape)
	expect_suggestion(&st, {}, "Pardubice")
	testing.expect_value(t, st.window.focused, st.entry.id)
	// Nothing is shown when there are no items, but arrows do not move focus.
	dvui.window_add_text(&st.window, "x")
	expect_suggestion(&st, {}, "Pardubicex")
	testing.expect(t, dvui.rect_empty(st.window.subwindows[1].rect))
	keys(&st, .Down)
	testing.expect_value(t, st.window.focused, st.entry.id)
	keys(&st, .Backspace)
	expect_suggestion(&st, {3}, "Pardubice")
	keys(&st, .Tab)
	expect_suggestion(&st, {}, "Pardubice")
	testing.expect_value(t, st.window.focused, st.combo.id)
}

@(test)
test_suggestion_mouse :: proc(t: ^testing.T) {
	st: Suggestion_Test
	suggestion_test_begin(&st, t, 1.5)
	settle(&st, suggestion_frame)
	mouse_click(&st, st.entry)
	settle(&st, suggestion_frame)
	mouse_move(&st, st.items[2])
	settle(&st, suggestion_frame)
	mouse_button(&st, st.items[2], .Press)
	settle(&st, suggestion_frame)
	testing.expect_value(t, st.window.focused, st.entry.id)
	testing.expect(t, st.backend.text_input != nil)
	mouse_button(&st, st.items[2], .Release)
	expect_suggestion(&st, {}, "Plzeň")

	// The highlight disappears together with the mouse.
	keys(&st, .Backspace, .Backspace, .Backspace, .Backspace)
	mouse_move(&st, st.items[1])
	settle(&st, suggestion_frame)
	mouse_move(&st, st.outside)
	settle(&st, suggestion_frame)
	keys(&st, .Enter)
	expect_suggestion(&st, {}, "P")
	testing.expect_value(t, st.enters[0], 1)

	keys(&st, .Down)
	mouse_click(&st, st.outside)
	expect_suggestion(&st, {}, "P")
	testing.expect_value(t, st.window.focused, st.outside.id)

	// A finger.
	mouse_click(&st, st.entry)
	settle(&st, suggestion_frame)
	pos := dvui.rect_center(st.items[1].rect_scale.r)
	dvui.window_add_mouse_button(&st.window, .Touch_0, .Press, pos)
	settle(&st, suggestion_frame)
	dvui.window_add_mouse_button(&st.window, .Touch_0, .Release, pos)
	expect_suggestion(&st, {}, "Praha")
}

@(test)
test_suggestion_settings :: proc(t: ^testing.T) {
	st: Suggestion_Test
	suggestion_test_begin(&st, t)
	st.suggest = {no_open_on_focus = true}
	settle(&st, suggestion_frame)
	mouse_click(&st, st.entry)
	expect_suggestion(&st, {}, "")
	dvui.window_add_text(&st.window, "B")
	expect_suggestion(&st, {0}, "B")
	keys(&st, .Escape)
	st.suggest.no_open_on_text = true
	dvui.window_add_text(&st.window, "r")
	expect_suggestion(&st, {}, "Br")
	keys(&st, .Down)
	expect_suggestion(&st, {0}, "Br")
	keys(&st, .Down)

	// When the application stops showing it, keys work as usual.
	st.no_suggest = true
	settle(&st, suggestion_frame)
	keys(&st, .Enter)
	testing.expect_value(t, st.enters[0], 1)
	st.no_suggest = false

	// Arrows in more lines move the cursor unless the menu is open.
	st.multiline = true
	st.suggest = {}
	strings.builder_reset(&st.city)
	settle(&st, suggestion_frame)
	keys(&st, .Escape, .Enter, .Up)
	dvui.window_add_text(&st.window, "B")
	expect_suggestion(&st, {}, "B\n")
	keys(&st, .Delete)
	expect_suggestion(&st, {0}, "B")
	keys(&st, .Down, .Enter)
	expect_suggestion(&st, {}, "Brno")
}

@(test)
test_combo_box :: proc(t: ^testing.T) {
	st: Suggestion_Test
	suggestion_test_begin(&st, t)
	settle(&st, suggestion_frame)
	border := dvui.widget_rect_scale(&st.combo, .Border).r
	button := dvui.Point_Physical{border.x + border.w - 10, border.y + border.h / 2}
	click :: proc(st: ^Suggestion_Test, pos: dvui.Point_Physical) {
		dvui.window_add_mouse_motion(&st.window, pos)
		dvui.window_add_mouse_button(&st.window, .Left, .Press, pos)
		settle(st, suggestion_frame)
		dvui.window_add_mouse_button(&st.window, .Left, .Release, pos)
		settle(st, suggestion_frame)
	}
	expect_open :: proc(st: ^Suggestion_Test, open: bool, text: string, loc := #caller_location) {
		testing.expect_value(st.t, len(st.window.subwindows), 2 if open else 1, loc)
		testing.expect_value(st.t, strings.to_string(st.size), text, loc)
	}
	click(&st, button)
	expect_open(&st, true, "")
	testing.expect_value(t, st.window.focused, st.combo.id)
	click(&st, button)
	expect_open(&st, false, "")

	// The text opens nothing.
	click(&st, dvui.rect_center(border))
	dvui.window_add_text(&st.window, "9")
	settle(&st, suggestion_frame)
	expect_open(&st, false, "9")
	testing.expect_value(t, st.changes, 1)
	testing.expect_value(t, st.last_chosen, nil)
	click(&st, button)
	menu := st.window.subwindows[1].rect
	click(&st, {menu.x + 20, menu.y + menu.h - 10})
	expect_open(&st, false, "14")
	testing.expect_value(t, st.changes, 2)
	testing.expect_value(t, st.last_chosen, 2)
	testing.expect_value(t, st.chosen, nil)
	// The same text is not a change.
	keys(&st, .Up, .Up, .Enter)
	testing.expect_value(t, st.changes, 2)
	keys(&st, .Down, .Down, .Enter)
	expect_open(&st, false, "10")
	testing.expect_value(t, st.changes, 3)
	keys(&st, .Enter)
	testing.expect_value(t, st.enters[1], 1)

	st.combo_init.entry.disabled = true
	click(&st, button)
	expect_open(&st, false, "10")
}

@(test)
test_text_entry_set :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	buf: [5]u8
	text := strings.builder_from_bytes(buf[:])
	run_frame(&wt, proc(wt: ^Widget_Test) {})
	assert(dvui.window_begin(&wt.window))
	wd: dvui.Widget_Data
	dvui.text_entry(&text, opts = {data_out = &wd})
	dvui.text_entry_set(&wd, &text, "abc")
	testing.expect_value(t, strings.to_string(text), "abc")
	// It can be a part of the same text.
	dvui.text_entry_set(&wd, &text, strings.to_string(text)[1:])
	testing.expect_value(t, strings.to_string(text), "bc")
	// Characters are not divided when the buffer is too small.
	dvui.text_entry_set(&wd, &text, "řřřř")
	testing.expect_value(t, strings.to_string(text), "řř")
	dvui.window_end(&wt.window)
}

// Whatever the user does, menus can be closed and the interface works as before.
@(test)
test_suggestion_random :: proc(t: ^testing.T) {
	KEYS :: [?]dvui.Key{.Up, .Down, .Down, .Left, .Enter, .Tab, .Escape, .Backspace}
	key_list := KEYS
	for _ in 0 ..< 100 {
		st: Suggestion_Test
		suggestion_test_begin(&st, t)
		settle(&st, suggestion_frame)
		for _ in 0 ..< 100 {
			for _ in 0 ..< 1 + rand.int_max(3) {
				pos := dvui.Point_Physical{rand.float32() * 250, rand.float32() * 200}
				button := rand.choice([]dvui.Mouse_Button{.Left, .Left, .Right, .Touch_0})
				switch rand.int_max(4) {
				case 0:
					dvui.window_add_mouse_motion(&st.window, pos)
				case 1:
					action := rand.choice([]dvui.Mouse_Action{.Press, .Release})
					dvui.window_add_mouse_button(&st.window, button, action, pos)
				case 2:
					press_key(&st, rand.choice(key_list[:]))
				case 3:
					dvui.window_add_text(&st.window, rand.choice([]string{"P", "B", "r", "l"}))
				}
			}
			run_frame(&st, suggestion_frame)
		}
		for button in ([]dvui.Mouse_Button{.Left, .Right, .Touch_0}) {
			dvui.window_add_mouse_button(&st.window, button, .Release, {590, 390})
		}
		// A timer for holding the finger can still be running.
		st.backend.now += time.Second
		settle(&st, suggestion_frame)
		mouse_click(&st, st.outside)
		settle(&st, suggestion_frame)
		testing.expect_value(t, len(st.window.subwindows), 1)
		strings.builder_reset(&st.city)
		mouse_click(&st, st.entry)
		settle(&st, suggestion_frame)
		keys(&st, .Down, .Enter)
		expect_suggestion(&st, {}, "Brno")
	}
}
