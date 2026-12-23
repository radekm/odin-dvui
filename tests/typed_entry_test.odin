package tests

import "../dvui"
import "base:intrinsics"
import "core:fmt"
import "core:testing"
import "core:time"

// The tested widget is the first one and there is a button below it.
Typed_Test :: struct($T: typeid) {
	using wt:    Widget_Test,
	value:       T,
	number_init: dvui.Text_Entry_Number_Init,
	color_init:  dvui.Text_Entry_Color_Init,
	status:      dvui.Text_Entry_Status,
	changes:     int,
	enters:      int,
	wd:          dvui.Widget_Data,
}

typed_frame :: proc($T: typeid) -> proc(wt: ^Widget_Test) {
	return proc(wt: ^Widget_Test) {
		tt := container_of(wt, Typed_Test(T), "wt")
		// Returning from the space outside of the content takes some time.
		tt.backend.now += 20 * time.Millisecond
		changed, enter: bool
		when T == dvui.Color {
			tt.color_init.status_out = &tt.status
			changed, enter = dvui.text_entry_color(&tt.value, tt.color_init, {data_out = &tt.wd})
		} else {
			tt.number_init.status_out = &tt.status
			changed, enter = dvui.text_entry_number(&tt.value, tt.number_init, {data_out = &tt.wd})
		}
		if changed do tt.changes += 1
		if enter do tt.enters += 1
		dvui.button("Button")
	}
}

@(deferred_in = typed_test_end)
typed_test_begin :: proc(tt: ^Typed_Test($T), t: ^testing.T) {
	widget_test_init(tt, t)
	settle(tt, typed_frame(T))
	dvui.window_add_key(&tt.window, .Tab, .Down)
	settle(tt, typed_frame(T))
}

typed_test_end :: proc(tt: ^Typed_Test($T), t: ^testing.T) {
	widget_test_end(tt, t, 1)
}

// Replaces the whole text and compares the result.
typed_write :: proc(
	tt: ^Typed_Test($T),
	text: string,
	value: T,
	status := dvui.Text_Entry_Status.Valid,
	loc := #caller_location,
) {
	dvui.window_add_key(&tt.window, .A, .Down, COMMAND)
	dvui.window_add_key(&tt.window, .Backspace, .Down)
	dvui.window_add_text(&tt.window, text)
	settle(tt, typed_frame(T), loc)
	testing.expect_value(tt.t, tt.value, value, loc)
	testing.expect_value(tt.t, tt.status, status, loc)
}

// Text in the focused widget, found by copying.
focused_text :: proc(wt: ^Widget_Test, frame: proc(wt: ^Widget_Test)) -> string {
	dvui.window_add_key(&wt.window, .A, .Down, COMMAND)
	dvui.window_add_key(&wt.window, .C, .Down, COMMAND)
	settle(wt, frame)
	return wt.backend.clipboard
}

// Whether there is an outline outside of the widget.
has_error_outline :: proc(tt: ^Typed_Test($T)) -> bool {
	color := dvui.color_to_pma(tt.window.theme.styles[.Err].fill.?)
	for call in tt.backend.draw_calls {
		for v in call.vertices do if v.col == color && v.pos.x < tt.wd.rect.x + 4 do return true
	}
	return false
}

@(test)
test_text_entry_number :: proc(t: ^testing.T) {
	tt: Typed_Test(i32)
	tt.value = 7
	tt.number_init = {
		min = 5,
		max = 100,
	}
	typed_test_begin(&tt, t)
	frame := typed_frame(i32)
	testing.expect_value(t, focused_text(&tt, frame), "7")
	testing.expect_value(t, tt.changes, 0)

	// The value changes during writing.
	entry_end(&tt)
	dvui.window_add_text(&tt.window, "5")
	settle(&tt, frame)
	testing.expect_value(t, tt.value, 75)
	testing.expect_value(t, tt.changes, 1)
	testing.expect(t, !has_error_outline(&tt))
	dvui.window_add_text(&tt.window, "0")
	settle(&tt, frame)
	testing.expect_value(t, tt.value, 75)
	testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Too_Big)
	testing.expect_value(t, tt.changes, 1)
	testing.expect(t, has_error_outline(&tt))
	testing.expect_value(t, focused_text(&tt, frame), "750")

	typed_write(&tt, "4", 75, .Too_Small)
	typed_write(&tt, "+", 75, .Invalid)
	typed_write(&tt, "1+2", 75, .Invalid)
	// Leaving out these characters would make different numbers.
	typed_write(&tt, "1.5", 75, .Invalid)
	typed_write(&tt, "1,5", 75, .Invalid)
	typed_write(&tt, "-20", 75, .Too_Small)
	typed_write(&tt, "99999999999999999999999999999999999999999999", 75, .Too_Big)
	typed_write(&tt, "+0020 px", 20)
	testing.expect_value(t, tt.changes, 2)

	// Characters which cannot be written do not remove the selection.
	focused_text(&tt, frame)
	dvui.window_add_text(&tt.window, "abc")
	settle(&tt, frame)
	testing.expect_value(t, focused_text(&tt, frame), "+0020")

	dvui.window_add_key(&tt.window, .Enter, .Down)
	settle(&tt, frame)
	testing.expect_value(t, tt.enters, 1)
	testing.expect_value(t, tt.changes, 2)

	// The application can set also a value out of limits.
	tt.value = 200
	settle(&tt, frame)
	testing.expect_value(t, focused_text(&tt, frame), "200")
	testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Too_Big)
	testing.expect_value(t, tt.value, 200)

	// The empty text is replaced by the value after leaving.
	typed_write(&tt, "", 200, .Empty)
	testing.expect(t, has_error_outline(&tt))
	dvui.window_add_key(&tt.window, .Tab, .Down)
	settle(&tt, frame)
	testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Too_Big)
	dvui.window_add_key(&tt.window, .Tab, .Down, SHIFT)
	settle(&tt, frame)
	testing.expect_value(t, focused_text(&tt, frame), "200")
}

entry_end :: proc(wt: ^Widget_Test) {
	dvui.window_add_key(&wt.window, LINE_END, .Down, LINE_MODS)
}

@(test)
test_text_entry_number_undo :: proc(t: ^testing.T) {
	tt: Typed_Test(int)
	tt.value = 7
	typed_test_begin(&tt, t)
	entry_end(&tt)
	dvui.window_add_text(&tt.window, "5")
	settle(&tt, typed_frame(int))
	testing.expect_value(t, tt.value, 75)
	dvui.window_add_key(&tt.window, .Z, .Down, COMMAND)
	settle(&tt, typed_frame(int))
	testing.expect_value(t, tt.value, 7)
}

@(test)
test_text_entry_number_integers :: proc(t: ^testing.T) {
	check :: proc(t: ^testing.T, $T: typeid) {
		tt: Typed_Test(T)
		typed_test_begin(&tt, t)
		numbers := [?]T{min(T), max(T), 0, min(T) + 1, max(T) - 1}
		for number in numbers {
			typed_write(&tt, fmt.tprint(number), number)
			// Also from the application.
			tt.value = 1
			settle(&tt, typed_frame(T))
			tt.value = number
			settle(&tt, typed_frame(T))
			testing.expect_value(t, focused_text(&tt, typed_frame(T)), fmt.tprint(number))
			testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Valid)
		}
		tt.value = 1
		typed_write(&tt, "-0", 0)
		typed_write(&tt, fmt.tprintf("%v0", max(T)), 0, .Too_Big)
		when intrinsics.type_is_unsigned(T) {
			typed_write(&tt, "-1", 0, .Too_Small)
		} else {
			typed_write(&tt, fmt.tprintf("%v0", min(T)), 0, .Too_Small)
		}
		when size_of(T) < 16 {
			typed_write(&tt, fmt.tprint(i128(max(T)) + 1), 0, .Too_Big)
			typed_write(&tt, fmt.tprint(i128(min(T)) - 1), 0, .Too_Small)
		}
	}
	check(t, i8)
	check(t, u8)
	check(t, i16)
	check(t, u32)
	check(t, i64)
	check(t, u64)
	check(t, i128)
	check(t, u128)
}

@(test)
test_text_entry_number_floats :: proc(t: ^testing.T) {
	tt: Typed_Test(f32)
	tt.value = 0.1
	tt.number_init.max = 0.7
	typed_test_begin(&tt, t)
	frame := typed_frame(f32)
	testing.expect_value(t, focused_text(&tt, frame), "0.1")
	typed_write(&tt, "0.7", 0.7) // The limit is rounded in the same way.
	typed_write(&tt, "-1.5e3", -1500)
	typed_write(&tt, ".5", 0.5)
	typed_write(&tt, "-3.", -3)
	typed_write(&tt, "1e", -3, .Invalid)
	typed_write(&tt, "-1,5", -3, .Invalid)
	typed_write(&tt, "1.5.2", -3, .Invalid)
	typed_write(&tt, "e", -3, .Invalid)
	typed_write(&tt, "1e39", -3, .Too_Big)
	typed_write(&tt, "-1e39", -3, .Too_Small)
	typed_write(&tt, "1e999", -3, .Too_Big)
	for number in ([?]f32{1e30, 1e-30, 16777216, 1.0 / 3, -123.456, max(f32), min(f32)}) {
		tt.number_init.max = nil
		tt.value = 0
		settle(&tt, frame)
		tt.value = number
		settle(&tt, frame)
		text := fmt.tprint(focused_text(&tt, frame))
		testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Valid)
		tt.value = 0
		settle(&tt, frame)
		typed_write(&tt, text, number)
	}
}

// Placeholders are drawn without errors and a different type at the same place does not use the old text.
@(test)
test_text_entry_number_types :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		entry :: proc(wt: ^Widget_Test, value: $T, init: dvui.Text_Entry_Number_Init, loc := #caller_location) {
			value := value
			init := init
			status: dvui.Text_Entry_Status
			init.status_out = &status
			dvui.text_entry_number(&value, init, {id_extra = 1}, loc)
			testing.expect_value(wt.t, status, dvui.Text_Entry_Status.Valid)
		}
		loc := #location()
		switch wt.count {
		case 0:
			entry(wt, u8(200), {}, loc)
		case 1:
			entry(wt, i16(-200), {show_min_max = true}, loc)
		case 2:
			entry(wt, f16(0.1), {min = 0, show_min_max = true}, loc)
		case 3:
			entry(wt, f64(0.1), {max = 1, show_min_max = true}, loc)
		case 4:
			entry(wt, u8(0), {min = 0, max = 1, show_min_max = true}, loc)
		}
	}
	for wt.count < 5 {
		settle(&wt, frame)
		wt.count += 1
	}
}

@(test)
test_text_entry_color :: proc(t: ^testing.T) {
	tt: Typed_Test(dvui.Color)
	tt.value = {1, 2, 3, 4}
	typed_test_begin(&tt, t)
	frame := typed_frame(dvui.Color)
	testing.expect_value(t, focused_text(&tt, frame), "#01020304")
	typed_write(&tt, "#aBcDeF", dvui.Color{0xab, 0xcd, 0xef, 0xff})
	typed_write(&tt, "f80", dvui.Color{0xff, 0x88, 0, 0xff})
	typed_write(&tt, "f808", dvui.Color{0xff, 0x88, 0, 0x88})
	typed_write(&tt, "#12", dvui.Color{0xff, 0x88, 0, 0x88}, .Invalid)
	typed_write(&tt, "", dvui.Color{0xff, 0x88, 0, 0x88}, .Empty)
	testing.expect_value(t, tt.changes, 3)
	dvui.window_add_key(&tt.window, .Tab, .Down)
	settle(&tt, frame)
	testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Valid)

	dvui.window_add_key(&tt.window, .Tab, .Down, SHIFT)
	tt.color_init.no_alpha = true
	tt.value = dvui.TRANSPARENT
	settle(&tt, frame)
	testing.expect_value(t, focused_text(&tt, frame), "#00000000")
	testing.expect_value(t, tt.status, dvui.Text_Entry_Status.Invalid)
	testing.expect_value(t, tt.value, dvui.TRANSPARENT)
	typed_write(&tt, "#ff000080", dvui.TRANSPARENT, .Invalid)
	typed_write(&tt, "#ff0000ff", dvui.Color{0xff, 0, 0, 0xff})
}
