package tests

import "../dvui"
import "core:math/rand"
import "core:strings"
import "core:testing"
import "core:time"

@(private = "file")
Name :: enum {
	Entry,
	Outside, // Button next to the menu.
	File,
	Edit,
	Disabled,
	About,
	Open,
	Recent,
	Save,
	Keep,
	Check,
	Recent_1,
	Recent_2,
	Copy,
	Paste,
}

@(private = "file")
Menu_Test :: struct {
	using wt:    Widget_Test,
	items:       [Name]dvui.Widget_Data, // Zero when the widget was not shown in the last frame.
	chosen:      bit_set[Name], // Since the last check.
	entry_text:  strings.Builder,
	checked:     bool,
	focus_entry: bool, // Save gives focus to the text entry.
	vertical:    bool,
}

@(private = "file", deferred_in = menu_test_end)
menu_test_begin :: proc(mt: ^Menu_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(mt, t, content_scale)
	mt.backend.pixel_size = {600, 400}
	mt.backend.window_size = {600, 400}
	mt.entry_text = strings.builder_make()
}

@(private = "file")
menu_test_end :: proc(mt: ^Menu_Test, t: ^testing.T, content_scale: f32) {
	strings.builder_destroy(&mt.entry_text)
	widget_test_end(mt, t, content_scale)
}

@(private = "file")
menu_frame :: proc(wt: ^Widget_Test) {
	mt := container_of(wt, Menu_Test, "wt")
	mt.items = {}
	item :: proc(mt: ^Menu_Test, name: Name, init: dvui.Menu_Item_Init = {}) {
		if dvui.menu_item("Item", init, {id_extra = int(name), data_out = &mt.items[name]}) {
			mt.chosen += {name}
			if name == .Save && mt.focus_entry do dvui.focus_set(mt.items[.Entry].id)
		}
	}
	dvui.text_entry(&mt.entry_text, opts = {rect = dvui.Rect{200, 0, 100, 0}, data_out = &mt.items[.Entry]})
	if dvui.button("Outside", opts = {rect = dvui.Rect{400, 300, 100, 0}, data_out = &mt.items[.Outside]}) {
		mt.chosen += {.Outside}
	}
	if dvui.menu({dir = .Vertical if mt.vertical else .Horizontal}) {
		if dvui.submenu("File", opts = {data_out = &mt.items[.File]}) {
			item(mt, .Open)
			if dvui.submenu("Recent", opts = {data_out = &mt.items[.Recent]}) {
				item(mt, .Recent_1)
				item(mt, .Recent_2)
			}
			item(mt, .Save)
			item(mt, .Keep, {keep_open = true})
			dvui.checkbox(&mt.checked, "Check", opts = {data_out = &mt.items[.Check]})
		}
		if dvui.submenu("Disabled", {disabled = true}, {data_out = &mt.items[.Disabled]}) do mt.chosen += {.Disabled}
		if dvui.submenu("Edit", opts = {data_out = &mt.items[.Edit]}) {
			item(mt, .Copy)
			item(mt, .Paste, {disabled = true})
		}
		item(mt, .About)
	}
}

// Timers do not end, because the time does not change by itself. So settle cannot be used.
@(private = "file")
run_frames :: proc(mt: ^Menu_Test, frame := menu_frame) {
	for _ in 0 ..< 4 do run_frame(mt, frame)
}

@(private = "file")
press :: proc(mt: ^Menu_Test, name: Name) {
	mouse_move(mt, mt.items[name])
	mouse_button(mt, mt.items[name], .Press)
	run_frames(mt)
}

@(private = "file")
release :: proc(mt: ^Menu_Test, name: Name) {
	mouse_button(mt, mt.items[name], .Release)
	run_frames(mt)
}

@(private = "file")
click :: proc(mt: ^Menu_Test, name: Name) {
	press(mt, name)
	release(mt, name)
}

@(private = "file")
hover :: proc(mt: ^Menu_Test, name: Name) {
	mouse_move(mt, mt.items[name])
	run_frames(mt)
}

@(private = "file")
key :: proc(mt: ^Menu_Test, keys: ..dvui.Key) {
	for k in keys {
		press_key(mt, k)
		run_frames(mt)
	}
}

// Checks open submenus, the widget with focus and chosen items.
@(private = "file")
expect_state :: proc(
	mt: ^Menu_Test,
	open: bit_set[Name],
	focused: Maybe(Name),
	chosen: bit_set[Name] = {},
	loc := #caller_location,
) {
	FIRST_ITEMS :: [?][2]Name{{.File, .Open}, {.Recent, .Recent_1}, {.Edit, .Copy}}
	for pair in FIRST_ITEMS {
		is_open := mt.items[pair[1]].id != 0
		testing.expectf(mt.t, is_open == (pair[0] in open), "%v: open is %v", pair[0], is_open, loc = loc)
	}
	actual: Maybe(Name)
	for wd, name in mt.items do if wd.id != 0 && wd.id == mt.window.focused do actual = name
	testing.expect_value(mt.t, actual, focused, loc)
	testing.expect_value(mt.t, mt.chosen, chosen, loc)
	testing.expect_value(mt.t, len(mt.window.subwindows), 1 + card(open), loc)
	mt.chosen = {}
}

@(test)
test_menu_mouse :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	run_frames(&mt)
	click(&mt, .Entry)
	expect_state(&mt, {}, .Entry)

	// Hovering opens nothing until the first click.
	hover(&mt, .File)
	expect_state(&mt, {}, .Entry)
	click(&mt, .File)
	expect_state(&mt, {.File}, nil)
	file, open := mt.items[.File].rect_scale.r, mt.items[.Open].rect_scale.r
	testing.expect(t, open.y >= file.y + file.h)
	testing.expect_value(t, open.x, file.x + 5)
	hover(&mt, .Edit)
	expect_state(&mt, {.Edit}, nil)
	hover(&mt, .Copy)
	expect_state(&mt, {.Edit}, .Copy)
	hover(&mt, .File)
	expect_state(&mt, {.File}, nil)
	hover(&mt, .About)
	expect_state(&mt, {}, .Entry)
	hover(&mt, .File)
	expect_state(&mt, {.File}, nil)
	// A submenu in a floating menu opens immediately, but does not take focus.
	hover(&mt, .Recent)
	expect_state(&mt, {.File, .Recent}, .Recent)
	testing.expect(t, mt.items[.Recent_1].rect_scale.r.x > mt.items[.Recent].rect_scale.r.x + mt.items[.Recent].rect.w)
	hover(&mt, .Recent_2)
	expect_state(&mt, {.File, .Recent}, .Recent_2)
	// Writing continues in the entry immediately after choosing.
	mouse_button(&mt, mt.items[.Recent_2], .Press)
	mouse_button(&mt, mt.items[.Recent_2], .Release)
	run_frame(&mt, menu_frame)
	dvui.window_add_text(&mt.window, "a")
	run_frames(&mt)
	expect_state(&mt, {}, .Entry, {.Recent_2})
	testing.expect_value(t, strings.to_string(mt.entry_text), "a")

	// Closing by the same item, by a click elsewhere and by Escape.
	click(&mt, .File)
	click(&mt, .File)
	expect_state(&mt, {}, .Entry)
	hover(&mt, .Edit)
	expect_state(&mt, {}, .Entry)
	click(&mt, .File)
	click(&mt, .Outside)
	expect_state(&mt, {}, .Outside, {.Outside})
	click(&mt, .Entry)
	click(&mt, .File)
	hover(&mt, .Recent)
	hover(&mt, .Recent_1)
	key(&mt, .Escape)
	expect_state(&mt, {}, .Entry)
	click(&mt, .File)
	mouse_button(&mt, mt.items[.Outside], .Press, .Right)
	run_frames(&mt)
	expect_state(&mt, {}, .Entry)

	// A click on another submenu.
	click(&mt, .File)
	mouse_button(&mt, mt.items[.Edit], .Press)
	run_frames(&mt)
	expect_state(&mt, {.Edit}, nil)
	release(&mt, .Edit)
	// Disabled items do nothing.
	click(&mt, .Paste)
	expect_state(&mt, {.Edit}, nil)
	click(&mt, .Disabled)
	expect_state(&mt, {}, .Entry if mt.window.focused == mt.items[.Entry].id else nil)

	// Items without a submenu which are directly in the menu.
	click(&mt, .Entry)
	click(&mt, .About)
	expect_state(&mt, {}, .Entry, {.About})
	press(&mt, .About)
	hover(&mt, .Outside)
	release(&mt, .Outside)
	expect_state(&mt, {}, .Entry)
	hover(&mt, .File)
	expect_state(&mt, {}, .Entry)
}

@(test)
test_menu_press_and_drag :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	run_frames(&mt)
	press(&mt, .File)
	hover(&mt, .Recent)
	hover(&mt, .Recent_1)
	expect_state(&mt, {.File, .Recent}, .Recent_1)
	release(&mt, .Recent_1)
	expect_state(&mt, {}, nil, {.Recent_1})
	press(&mt, .File)
	hover(&mt, .About)
	release(&mt, .About)
	expect_state(&mt, {}, nil, {.About})
	// Other widgets in the menu react too, but only there.
	press(&mt, .File)
	hover(&mt, .Check)
	release(&mt, .Check)
	expect_state(&mt, {.File}, .Check)
	testing.expect(t, mt.checked)
	click(&mt, .Check)
	testing.expect(t, !mt.checked)
	key(&mt, .Escape)
	press(&mt, .File)
	release(&mt, .Outside)
	expect_state(&mt, {.File}, nil)
	// The menu stays open.
	press(&mt, .Edit)
	hover(&mt, .File)
	release(&mt, .File)
	expect_state(&mt, {.File}, nil)
}

@(test)
test_menu_stays_open :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	run_frames(&mt)
	click(&mt, .File)
	click(&mt, .Keep)
	expect_state(&mt, {.File}, .Keep, {.Keep})
	click(&mt, .Check)
	expect_state(&mt, {.File}, .Check)
	testing.expect(t, mt.checked)
	// The mouse highlights only one item.
	hover(&mt, .Save)
	expect_state(&mt, {.File}, .Save)
	hover(&mt, .Check)
	expect_state(&mt, {.File}, nil)

	// Focus set by the application wins.
	mt.focus_entry = true
	click(&mt, .Save)
	expect_state(&mt, {}, .Entry, {.Save})
}

@(test)
test_menu_keyboard :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	run_frames(&mt)
	key(&mt, .Tab, .Tab, .Tab)
	expect_state(&mt, {}, .File)
	key(&mt, .Right)
	expect_state(&mt, {}, .Edit)
	key(&mt, .Left, .Down)
	expect_state(&mt, {.File}, .Open)
	key(&mt, .Up)
	expect_state(&mt, {.File}, .Open)
	key(&mt, .Down)
	expect_state(&mt, {.File}, .Recent)
	key(&mt, .Right)
	expect_state(&mt, {.File, .Recent}, .Recent_1)
	key(&mt, .Down, .Left)
	expect_state(&mt, {.File}, .Recent)
	key(&mt, .Enter, .Down, .Enter)
	expect_state(&mt, {}, .File, {.Recent_2})

	// Between submenus. Disabled items and items without a submenu are skipped.
	key(&mt, .Enter, .Down, .Right, .Right)
	expect_state(&mt, {.Edit}, .Copy)
	key(&mt, .Right)
	expect_state(&mt, {.Edit}, .Copy)
	key(&mt, .Left)
	expect_state(&mt, {.File}, .Open)
	key(&mt, .Left)
	expect_state(&mt, {.File}, .Open)
	// Tab does not leave the menu.
	key(&mt, .Tab, .Down)
	testing.expect(t, mt.items[.Open].id != 0)
	key(&mt, .Escape)
	expect_state(&mt, {}, .File)
	key(&mt, .Right, .Right, .Space)
	expect_state(&mt, {}, .About, {.About})

	// After opening by the mouse the first arrow goes to the first item.
	click(&mt, .File)
	key(&mt, .Down)
	expect_state(&mt, {.File}, .Open)
	// Keys go to the outer menu until the user enters the submenu opened by the mouse.
	hover(&mt, .Recent)
	key(&mt, .Down)
	expect_state(&mt, {.File}, .Save)
	hover(&mt, .Open)
	hover(&mt, .Recent)
	key(&mt, .Right)
	expect_state(&mt, {.File, .Recent}, .Recent_1)
	// The mouse which does not move does not matter.
	key(&mt, .Down)
	expect_state(&mt, {.File, .Recent}, .Recent_2)

	// More keys in one frame.
	key(&mt, .Escape, .Left, .Left)
	expect_state(&mt, {}, .File)
	press_key(&mt, .Down)
	press_key(&mt, .Down)
	run_frames(&mt)
	testing.expect(t, mt.items[.Open].id != 0)
}

@(test)
test_menu_vertical :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	mt.vertical = true
	run_frames(&mt)
	click(&mt, .Entry)
	click(&mt, .File)
	file, open := mt.items[.File].rect_scale.r, mt.items[.Open].rect_scale.r
	testing.expect(t, open.x >= file.x + file.w)
	testing.expect_value(t, file.w, mt.items[.About].rect_scale.r.w)
	key(&mt, .Down, .Right)
	expect_state(&mt, {.File}, .Open)
	key(&mt, .Left)
	expect_state(&mt, {}, .File)
	key(&mt, .Down, .Right)
	expect_state(&mt, {.Edit}, .Copy)
}

@(test)
test_menu_way_to_submenu :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	run_frames(&mt)
	click(&mt, .File)
	hover(&mt, .Recent)
	from := dvui.rect_center(mt.items[.Recent].rect_scale.r)
	to := dvui.rect_center(mt.items[.Recent_2].rect_scale.r)
	save := dvui.rect_center(mt.items[.Save].rect_scale.r)
	testing.expect(t, to.y > from.y)

	move :: proc(mt: ^Menu_Test, from, to: dvui.Point_Physical) {
		STEPS :: 50
		for i in 1 ..= STEPS {
			dvui.window_add_mouse_motion(&mt.window, from + (to - from) * f32(i) / STEPS)
			run_frame(mt, menu_frame)
		}
	}
	// It goes over Save.
	low := to + {0, 5}
	start := from + {0, 10}
	move(&mt, from, start)
	move(&mt, start, low)
	run_frames(&mt)
	expect_state(&mt, {.File, .Recent}, .Recent_2)

	// Straight down.
	hover(&mt, .Recent)
	move(&mt, from, save)
	run_frames(&mt)
	expect_state(&mt, {.File}, .Save)

	// Stopping on another item on the way.
	hover(&mt, .Recent)
	hover(&mt, .Recent)
	dvui.window_add_mouse_motion(&mt.window, save + {30, -8})
	run_frames(&mt)
	expect_state(&mt, {.File, .Recent}, .Recent)
	mt.backend.now += time.Second
	run_frames(&mt)
	expect_state(&mt, {.File}, .Save)
}

@(test)
test_menu_item_disappears :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.menu({dir = .Horizontal}) {
			if dvui.submenu("A", {disabled = wt.hidden}, {data_out = &wt.wds[0]}) do dvui.menu_item("B")
		}
	}
	settle(&wt, frame)
	mouse_click(&wt, wt.wds[0])
	settle(&wt, frame)
	testing.expect_value(t, len(wt.window.subwindows), 2)
	wt.hidden = true
	settle(&wt, frame)
	testing.expect_value(t, len(wt.window.subwindows), 1)
	wt.hidden = false
	settle(&wt, frame)
	testing.expect_value(t, len(wt.window.subwindows), 1)
}

// The menu is larger than the window, so it can be scrolled.
@(test)
test_long_menu :: proc(t: ^testing.T) {
	for scale in ([?]f32{1, 1.5}) {
		wt: Widget_Test
		widget_test_begin(&wt, t, scale)
		frame :: proc(wt: ^Widget_Test) {
			if dvui.menu({dir = .Horizontal}) {
				if dvui.submenu("A", opts = {data_out = &wt.wds[0]}) {
					for i in 0 ..< 20 {
						if dvui.menu_item("Item", opts = {id_extra = i, data_out = &wt.wds[1 + i % 7]}) do wt.count = i
						if i == 0 do wt.wds[7] = wt.wds[1]
					}
				}
			}
		}
		settle(&wt, frame)
		mouse_click(&wt, wt.wds[0])
		settle(&wt, frame)
		// Items are not narrower because of the scroll bar.
		testing.expect(t, wt.wds[7].rect.w + 0.01 >= wt.wds[7].min_size.w)
		for _ in 0 ..< 15 {
			press_key(&wt, .Down)
			settle(&wt, frame)
		}
		focused: dvui.Rect_Physical
		for wd in wt.wds do if wd.id == wt.window.focused do focused = wd.rect_scale.r
		testing.expect(t, focused.h > 0 && focused.y >= 0 && focused.y + focused.h <= 100)
		press_key(&wt, .Enter)
		settle(&wt, frame)
		testing.expect_value(t, wt.count, 14)
	}
}

@(private = "file")
context_frame :: proc(wt: ^Widget_Test) {
	mt := container_of(wt, Menu_Test, "wt")
	mt.items = {}
	dvui.text_entry(&mt.entry_text, opts = {rect = dvui.Rect{200, 0, 100, 0}, data_out = &mt.items[.Entry]})
	if dvui.box({}, {rect = dvui.Rect{0, 0, 180, 200}, data_out = &mt.items[.File]}) {
		if dvui.scroll_area({info = &mt.scroll}, {expand = .Both}) {
			if dvui.button("A", opts = {data_out = &mt.items[.Outside]}) do mt.chosen += {.Outside}
			if dvui.context_menu({rect = mt.items[.Outside].rect_scale.r}) {
				if dvui.menu_item("Copy", opts = {data_out = &mt.items[.Copy]}) do mt.chosen += {.Copy}
			}
			dvui.spacer({min_size_content = dvui.Size{10, 500}})
		}
		if dvui.context_menu() {
			if dvui.menu_item("Open", opts = {data_out = &mt.items[.Open]}) do mt.chosen += {.Open}
			dvui.menu_item("Save", {disabled = true})
		}
	}
}

@(test)
test_context_menu :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t, 2)
	run_frames(&mt, context_frame)
	mouse_click(&mt, mt.items[.Entry])
	run_frames(&mt, context_frame)

	right_click :: proc(mt: ^Menu_Test, pos: dvui.Point_Physical) {
		dvui.window_add_mouse_motion(&mt.window, pos)
		dvui.window_add_mouse_button(&mt.window, .Right, .Press, pos)
		run_frames(mt, context_frame)
		dvui.window_add_mouse_button(&mt.window, .Right, .Release, pos)
		run_frames(mt, context_frame)
	}
	right_click(&mt, {50, 200})
	expect_state(&mt, {.File}, nil)
	r := mt.items[.Open].rect_scale.r
	testing.expect_value(t, dvui.rect_top_left(r), dvui.Point_Physical{60, 210})
	// At another place.
	right_click(&mt, {20, 100})
	testing.expect_value(t, dvui.rect_top_left(mt.items[.Open].rect_scale.r), dvui.Point_Physical{30, 110})
	mouse_click(&mt, mt.items[.Open])
	run_frames(&mt, context_frame)
	expect_state(&mt, {}, .Entry, {.Open})

	// The inner one wins and closes the outer one.
	right_click(&mt, {50, 200})
	right_click(&mt, dvui.rect_center(mt.items[.Outside].rect_scale.r))
	testing.expect(t, mt.items[.Open].id == 0 && mt.items[.Copy].id != 0)
	press_key(&mt, .Down)
	press_key(&mt, .Enter)
	run_frames(&mt, context_frame)
	press_key(&mt, .Enter)
	run_frames(&mt, context_frame)
	expect_state(&mt, {}, .Entry, {.Copy})

	// Outside of the area and the window.
	right_click(&mt, {390, 200})
	expect_state(&mt, {}, .Entry)
	right_click(&mt, {50, 200})
	mouse_click(&mt, mt.items[.Entry])
	run_frames(&mt, context_frame)
	expect_state(&mt, {}, .Entry)
}

@(test)
test_context_menu_finger :: proc(t: ^testing.T) {
	mt: Menu_Test
	menu_test_begin(&mt, t)
	run_frames(&mt, context_frame)
	outside := dvui.rect_center(mt.items[.Outside].rect_scale.r)

	touch :: proc(mt: ^Menu_Test, pos: dvui.Point_Physical, action: dvui.Mouse_Action) {
		dvui.window_add_mouse_button(&mt.window, .Touch_1, action, pos)
		run_frames(mt, context_frame)
	}
	// A tap clicks.
	touch(&mt, outside, .Press)
	testing.expect_value(t, dvui_wait(&mt), 500 * time.Millisecond)
	mt.backend.now += 400 * time.Millisecond
	run_frames(&mt, context_frame)
	touch(&mt, outside, .Release)
	mt.backend.now += time.Second
	run_frames(&mt, context_frame)
	expect_state(&mt, {}, .Outside, {.Outside})

	// Holding opens the menu and does not click. The finger can move slightly.
	touch(&mt, outside, .Press)
	dvui.window_add_mouse_motion(&mt.window, outside + {2, 2}, .Touch_1)
	run_frames(&mt, context_frame)
	mt.backend.now += 501 * time.Millisecond
	run_frames(&mt, context_frame)
	testing.expect(t, mt.items[.Copy].id != 0 && mt.items[.Open].id == 0)
	dvui.window_add_mouse_motion(&mt.window, outside + {2, 40}, .Touch_1)
	run_frames(&mt, context_frame)
	testing.expect_value(t, mt.scroll.offset, [2]f64{})
	touch(&mt, outside, .Release)
	testing.expect(t, mt.items[.Copy].id != 0)
	testing.expect_value(t, mt.window.pointers[2].captured_by, 0)
	copy_pos := dvui.rect_center(mt.items[.Copy].rect_scale.r)
	touch(&mt, copy_pos, .Press)
	touch(&mt, copy_pos, .Release)
	expect_state(&mt, {}, .Outside, {.Copy})

	// Scrolling does not open it.
	touch(&mt, {50, 150}, .Press)
	dvui.window_add_mouse_motion(&mt.window, {50, 140}, .Touch_1)
	run_frames(&mt, context_frame)
	dvui.window_add_mouse_motion(&mt.window, {50, 150}, .Touch_1)
	mt.backend.now += time.Second
	run_frames(&mt, context_frame)
	touch(&mt, {50, 150}, .Release)
	expect_state(&mt, {}, nil)
}

@(private = "file")
dvui_wait :: proc(mt: ^Menu_Test) -> time.Duration {
	assert(dvui.window_begin(&mt.window))
	context_frame(mt)
	return dvui.window_end(&mt.window).? or_else -1
}

// Whatever the user does, menus can be closed and the interface works as before.
@(test)
test_menu_random :: proc(t: ^testing.T) {
	KEYS :: [?]dvui.Key{.Up, .Down, .Left, .Right, .Enter, .Tab, .Escape, .Space}
	keys := KEYS
	for _ in 0 ..< 100 {
		mt: Menu_Test
		menu_test_begin(&mt, t)
		mt.vertical = rand.int_max(2) == 0
		frame := context_frame if rand.int_max(3) == 0 else menu_frame
		run_frames(&mt, frame)
		for _ in 0 ..< 100 {
			for _ in 0 ..< 1 + rand.int_max(3) {
				pos := dvui.Point_Physical{rand.float32() * 250, rand.float32() * 180}
				button := rand.choice([]dvui.Mouse_Button{.Left, .Left, .Right, .Touch_0})
				action := rand.choice([]dvui.Mouse_Action{.Press, .Release})
				switch rand.int_max(4) {
				case 0:
					dvui.window_add_mouse_motion(&mt.window, pos)
				case 1:
					pos = mt.window.pointers[0].pos
					fallthrough
				case 2:
					dvui.window_add_mouse_button(&mt.window, button, action, pos)
				case 3:
					press_key(&mt, rand.choice(keys[:]))
				}
			}
			if rand.int_max(4) == 0 do mt.backend.now += time.Duration(rand.int_max(700)) * time.Millisecond
			run_frame(&mt, frame)
			// Tab right after opening can take focus from the menu for one frame.
			if mt.window.focused == 0 do run_frame(&mt, frame)
			testing.expect(t, mt.window.focused != 0 || mt.window.focused_subwindow == mt.window.subwindows[0])
		}
		for button in ([]dvui.Mouse_Button{.Left, .Right, .Touch_0}) {
			dvui.window_add_mouse_button(&mt.window, button, .Release, {590, 390})
		}
		run_frames(&mt, frame)
		mouse_click(&mt, mt.items[.Entry])
		run_frames(&mt, frame)
		mt.chosen = {}
		if frame == menu_frame {
			expect_state(&mt, {}, .Entry)
			click(&mt, .Edit)
			expect_state(&mt, {.Edit}, nil)
			click(&mt, .Copy)
			expect_state(&mt, {}, .Entry, {.Copy})
		} else {
			expect_state(&mt, {}, .Entry)
		}
	}
}

@(test)
test_menu_item_outside :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	errors: int
	context.logger = count_errors(&errors)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.menu_item("Item", opts = {data_out = &wt.wds[0]}) do wt.count += 1
		if dvui.submenu("Submenu", opts = {data_out = &wt.wds[1]}) do dvui.menu_item("Inside")
	}
	settle(&wt, frame)
	testing.expect(t, errors > 0)
	logged := errors
	for wd in wt.wds[:2] {
		pos := dvui.rect_center(wd.rect_scale.r)
		dvui.window_add_mouse_button(&wt.window, .Left, .Press, pos)
		dvui.window_add_mouse_button(&wt.window, .Left, .Release, pos)
		settle(&wt, frame)
	}
	testing.expect_value(t, wt.count, 1)
	testing.expect_value(t, errors, logged)
}
