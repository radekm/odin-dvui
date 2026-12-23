package tests

import "../dvui"
import "core:math/rand"
import "core:testing"

@(private = "file")
Fruit :: enum u8 {
	Apple     = 3,
	Red_Berry = 7,
	Plum      = 5,
}

@(private = "file")
Dropdown_Test :: struct {
	using wt:   Widget_Test,
	choice:     u8,
	optional:   Maybe(int),
	fruit:      Fruit,
	any_fruit:  Maybe(Fruit),
	custom:     int,
	entries:    []string,
	disabled:   bool,
	no_clear:   bool,
	pos:        f32, // Of all dropdowns.
	popup:      bool,
	in_popup:   int,
	changes:    int,
	index:      dvui.Widget_Data,
	maybe:      dvui.Widget_Data,
	enum_value: dvui.Widget_Data,
	enum_maybe: dvui.Widget_Data,
	menu:       dvui.Widget_Data,
	popup_wd:   dvui.Widget_Data,
	items:      [3]dvui.Widget_Data, // Only of the custom one.
}

@(private = "file")
ENTRIES := []string{"One", "Two", "Three", "Four"}

@(private = "file", deferred_in = dropdown_test_end)
dropdown_test_begin :: proc(dt: ^Dropdown_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(dt, t, content_scale)
	dt.backend.pixel_size = {600, 400}
	dt.backend.window_size = {600, 400}
	dt.pos = 150
	dt.entries = ENTRIES
	dt.fruit = .Apple
}

@(private = "file")
dropdown_test_end :: proc(dt: ^Dropdown_Test, t: ^testing.T, content_scale: f32) {
	widget_test_end(dt, t, content_scale)
}

@(private = "file")
dropdown_frame :: proc(wt: ^Widget_Test) {
	dt := container_of(wt, Dropdown_Test, "wt")
	dt.items, dt.popup_wd = {}, {}
	if dvui.box({dir = .Horizontal}, {rect = dvui.Rect{0, dt.pos, 0, 0}}) {
		if dvui.dropdown(&dt.choice, dt.entries, {disabled = dt.disabled}, {data_out = &dt.index}) do dt.changes += 1
		if dvui.dropdown(&dt.optional, dt.entries, {no_clear = dt.no_clear}, {data_out = &dt.maybe}) do dt.changes += 1
		if dvui.dropdown_enum(&dt.fruit, opts = {data_out = &dt.enum_value}) do dt.changes += 1
		if dvui.dropdown_enum(&dt.any_fruit, {names = {"A", "B"}}, {data_out = &dt.enum_maybe}) do dt.changes += 1
		if dvui.dropdown_menu("Menu", opts = {data_out = &dt.menu}) {
			for &wd, i in dt.items {
				if dvui.menu_item("Item", {selected = i == dt.custom}, {id_extra = i, data_out = &wd}) do dt.custom = i
			}
		}
	}
	if dvui.popup(&dt.popup) {
		if dvui.dropdown(&dt.in_popup, dt.entries, opts = {data_out = &dt.popup_wd}) do dt.changes += 1
	}
}

@(private = "file")
expect_open :: proc(dt: ^Dropdown_Test, open: bool, loc := #caller_location) {
	settle(dt, dropdown_frame, loc)
	testing.expect_value(dt.t, len(dt.window.subwindows), 2 if open else 1, loc)
}

@(test)
test_dropdown_mouse :: proc(t: ^testing.T) {
	dt: Dropdown_Test
	dropdown_test_begin(&dt, t)
	dt.custom = 1
	settle(&dt, dropdown_frame)

	// The selected item is over the dropdown and the first click does not choose it.
	mouse_move(&dt, dt.menu)
	mouse_click(&dt, dt.menu)
	expect_open(&dt, true)
	border := dvui.widget_rect_scale(&dt.menu, .Border).r
	testing.expect_value(t, dt.items[1].rect_scale.r, border)
	testing.expect_value(t, dt.window.focused, dt.items[1].id)
	mouse_click(&dt, dt.items[2])
	expect_open(&dt, false)
	testing.expect_value(t, dt.custom, 2)
	testing.expect_value(t, dt.window.focused, dt.menu.id)

	// The button is released after the menu was shown.
	mouse_button(&dt, dt.menu, .Press)
	expect_open(&dt, true)
	dvui.window_add_mouse_motion(&dt.window, dvui.rect_center(dt.menu.rect_scale.r) + {2, 2})
	mouse_button(&dt, dt.menu, .Release)
	expect_open(&dt, true)
	// The next click is a normal one.
	mouse_click(&dt, dt.items[2])
	expect_open(&dt, false)
	testing.expect_value(t, dt.custom, 2)

	// Choosing by one movement.
	mouse_button(&dt, dt.menu, .Press)
	expect_open(&dt, true)
	mouse_move(&dt, dt.items[0])
	expect_open(&dt, true)
	mouse_button(&dt, dt.items[0], .Release)
	expect_open(&dt, false)
	testing.expect_value(t, dt.custom, 0)

	// A click elsewhere closes it. The other dropdown is opened.
	mouse_click(&dt, dt.menu)
	expect_open(&dt, true)
	dvui.window_add_mouse_button(&dt.window, .Left, .Press, {590, 390})
	dvui.window_add_mouse_button(&dt.window, .Left, .Release, {590, 390})
	expect_open(&dt, false)
	mouse_click(&dt, dt.menu)
	expect_open(&dt, true)
	mouse_click(&dt, dt.index)
	expect_open(&dt, true)
	testing.expect_value(t, dt.items[0].id, 0)
}

@(test)
test_dropdown_keyboard :: proc(t: ^testing.T) {
	dt: Dropdown_Test
	dropdown_test_begin(&dt, t)
	keys :: proc(dt: ^Dropdown_Test, keys: ..dvui.Key) {
		for key in keys {
			press_key(dt, key)
			settle(dt, dropdown_frame)
		}
	}
	settle(&dt, dropdown_frame)
	dt.choice = 1
	keys(&dt, .Tab, .Enter)
	expect_open(&dt, true)
	keys(&dt, .Down, .Enter)
	expect_open(&dt, false)
	testing.expect_value(t, dt.choice, 2)
	testing.expect_value(t, dt.changes, 1)
	testing.expect_value(t, dt.window.focused, dt.index.id)
	// The same choice is not a change and Escape does nothing.
	keys(&dt, .Down, .Enter, .Space, .Up, .Escape)
	expect_open(&dt, false)
	testing.expect_value(t, dt.choice, 2)
	testing.expect_value(t, dt.changes, 1)

	// Maybe starts with the item for no choice.
	keys(&dt, .Tab, .Down, .Down, .Down, .Enter)
	testing.expect_value(t, dt.optional, 1)
	keys(&dt, .Enter, .Up, .Up, .Enter)
	testing.expect_value(t, dt.optional, nil)
	testing.expect_value(t, dt.changes, 3)
	dt.no_clear = true
	keys(&dt, .Enter, .Enter)
	testing.expect_value(t, dt.optional, 0)
	keys(&dt, .Enter, .Up, .Enter)
	testing.expect_value(t, dt.optional, 0)

	// Values of enums do not have to be in order.
	keys(&dt, .Tab, .Enter, .Down, .Enter)
	testing.expect_value(t, dt.fruit, Fruit.Red_Berry)
	keys(&dt, .Enter, .Down, .Enter)
	testing.expect_value(t, dt.fruit, Fruit.Plum)
	keys(&dt, .Tab, .Enter, .Down, .Down, .Down, .Enter)
	testing.expect_value(t, dt.any_fruit, Fruit.Plum)
	keys(&dt, .Enter, .Up, .Up, .Up, .Enter)
	testing.expect_value(t, dt.any_fruit, nil)

	// Nothing is chosen.
	dt.choice = 9
	dvui.window_begin(&dt.window) or_else panic("")
	dropdown_frame(&dt)
	dvui.focus_set(dt.index.id)
	dvui.window_end(&dt.window)
	keys(&dt, .Enter, .Down, .Enter)
	testing.expect_value(t, dt.choice, 1)

	dt.disabled = true
	keys(&dt, .Enter)
	expect_open(&dt, false)
	mouse_click(&dt, dt.index)
	expect_open(&dt, false)
}

@(test)
test_dropdown_finger :: proc(t: ^testing.T) {
	dt: Dropdown_Test
	dropdown_test_begin(&dt, t)
	settle(&dt, dropdown_frame)
	pos := dvui.rect_center(dt.menu.rect_scale.r)
	touch :: proc(dt: ^Dropdown_Test, action: dvui.Mouse_Action, pos: dvui.Point_Physical) {
		dvui.window_add_mouse_button(&dt.window, .Touch_0, action, pos)
		settle(dt, dropdown_frame)
	}
	touch(&dt, .Press, pos)
	expect_open(&dt, false)
	touch(&dt, .Release, pos)
	expect_open(&dt, true)
	item := dvui.rect_center(dt.items[2].rect_scale.r)
	touch(&dt, .Press, item)
	touch(&dt, .Release, item)
	expect_open(&dt, false)
	testing.expect_value(t, dt.custom, 2)
	// Scrolling does not open it.
	touch(&dt, .Press, pos)
	dvui.window_add_mouse_motion(&dt.window, pos + {0, 10}, .Touch_0)
	settle(&dt, dropdown_frame)
	touch(&dt, .Release, pos)
	expect_open(&dt, false)
}

// The menu is higher than the window. The selected item is visible and the mouse next to the menu scrolls it.
@(test)
test_dropdown_long :: proc(t: ^testing.T) {
	entries: [100]string
	for &entry in entries do entry = "Entry"
	for scale in ([?]f32{1, 1.5}) {
		dt: Dropdown_Test
		dropdown_test_begin(&dt, t, scale)
		dt.entries = entries[:]
		dt.choice = 60
		settle(&dt, dropdown_frame)
		mouse_button(&dt, dt.index, .Press)
		expect_open(&dt, true)
		r := dt.window.subwindows[1].rect
		testing.expect(t, r.y >= 0 && r.y + r.h <= 400.01 && r.h > 390)
		focused: dvui.Rect_Physical
		for stop in dt.window.tab_stops do if stop.id == dt.window.focused do focused = stop.rect
		testing.expect(t, focused.h > 0 && focused.y >= 0 && focused.y + focused.h <= 400)

		// To the end.
		dvui.window_add_mouse_motion(&dt.window, {dvui.rect_center(r).x, 399})
		for _ in 0 ..< 1000 {
			dt.backend.now += 50_000_000
			if !run_frame(&dt, dropdown_frame) do break
		}
		dvui.window_add_mouse_motion(&dt.window, {dvui.rect_center(r).x, 390})
		expect_open(&dt, true)
		dvui.window_add_mouse_button(&dt.window, .Left, .Release, {dvui.rect_center(r).x, 390})
		expect_open(&dt, false)
		testing.expect_value(t, dt.choice, 99)
	}
}

@(test)
test_dropdown_in_popup :: proc(t: ^testing.T) {
	dt: Dropdown_Test
	dropdown_test_begin(&dt, t)
	dt.popup = true
	settle(&dt, dropdown_frame)
	mouse_click(&dt, dt.popup_wd)
	settle(&dt, dropdown_frame)
	testing.expect_value(t, len(dt.window.subwindows), 3)
	press_key(&dt, .Down)
	settle(&dt, dropdown_frame)
	press_key(&dt, .Enter)
	expect_open(&dt, true)
	testing.expect_value(t, dt.in_popup, 1)
	testing.expect(t, dt.popup)
	press_key(&dt, .Enter)
	settle(&dt, dropdown_frame)
	testing.expect_value(t, len(dt.window.subwindows), 3)
	press_key(&dt, .Escape)
	expect_open(&dt, true)
	press_key(&dt, .Escape)
	expect_open(&dt, false)
}

// Whatever the user does, the choice is valid and the interface works as before.
@(test)
test_dropdown_random :: proc(t: ^testing.T) {
	KEYS :: [?]dvui.Key{.Up, .Down, .Left, .Right, .Enter, .Tab, .Escape, .Space}
	keys := KEYS
	for _ in 0 ..< 100 {
		dt: Dropdown_Test
		dropdown_test_begin(&dt, t)
		dt.popup = rand.int_max(4) == 0
		settle(&dt, dropdown_frame)
		for _ in 0 ..< 100 {
			for _ in 0 ..< 1 + rand.int_max(3) {
				pos := dvui.Point_Physical{rand.float32() * 500, 100 + rand.float32() * 150}
				button := rand.choice([]dvui.Mouse_Button{.Left, .Left, .Right, .Touch_0})
				switch rand.int_max(3) {
				case 0:
					dvui.window_add_mouse_motion(&dt.window, pos)
				case 1:
					action := rand.choice([]dvui.Mouse_Action{.Press, .Release})
					dvui.window_add_mouse_button(&dt.window, button, action, pos)
				case 2:
					press_key(&dt, rand.choice(keys[:]))
				}
			}
			run_frame(&dt, dropdown_frame)
			testing.expect(t, dt.choice < 4 && dt.custom < 3 && (dt.optional.? or_else 0) < 4)
		}
		for button in ([]dvui.Mouse_Button{.Left, .Right, .Touch_0}) {
			dvui.window_add_mouse_button(&dt.window, button, .Release, {590, 390})
		}
		settle(&dt, dropdown_frame)
		for _ in 0 ..< 3 {
			press_key(&dt, .Escape)
			settle(&dt, dropdown_frame)
		}
		dvui.window_add_mouse_button(&dt.window, .Left, .Press, {590, 390})
		dvui.window_add_mouse_button(&dt.window, .Left, .Release, {590, 390})
		dt.custom = 1
		expect_open(&dt, false)
		mouse_click(&dt, dt.menu)
		expect_open(&dt, true)
		mouse_click(&dt, dt.items[0])
		expect_open(&dt, false)
		testing.expect_value(t, dt.custom, 0)
	}
}
