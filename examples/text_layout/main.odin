package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:log"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

LONG_TEXT :: "Lines which do not fit are broken between words. Select a part of the text by the mouse and copy it by "
SOURCE :: `main :: proc() {
	for i in 0 ..< 3 {
		fmt.println("This line is too long, so it can be scrolled horizontally.", i)
	}
}
`

State :: struct {
	selection:       dvui.Text_Selection,
	no_break_lines:  bool,
	clicks:          int,
	mouse_is_finger: bool,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Text layout", size = {560, 480}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state: State
	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame(&state)
			wait = dvui.window_end(&window)
		}
		backend.mouse_is_finger = state.mouse_is_finger

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(10),
	}
	if dvui.box({}, page) {
		if dvui.box({dir = .Horizontal}) {
			dvui.checkbox(&state.no_break_lines, "Do not break lines", opts = {gravity_y = 0.5})
			if dvui.button("Select all", opts = {gravity_y = 0.5}) do state.selection = {0, max(int), .After}
			start, end := dvui.text_selection_range(state.selection)
			dvui.labelf("Selected: %v bytes", end - start, opts = {gravity_y = 0.5})
		}
		dvui.checkbox(&state.mouse_is_finger, "Use the mouse as a finger")
		// It is at the bottom. The article is the last one, because it takes the remaining space.
		source()
		if dvui.scroll_area({horizontal = .Auto if state.no_break_lines else .None}, {expand = .Both}) {
			article(state)
		}
	}
}

article :: proc(state: ^State) {
	init := dvui.Text_Layout_Init {
		selection      = &state.selection,
		no_break_lines = state.no_break_lines,
	}
	if dvui.text_layout(init, {expand = .Both}) {
		// Widgets in corners must be before the text.
		if dvui.button("Click me", opts = {gravity_x = 1}) do state.clicks += 1

		title := dvui.font_make(size = 18, weight = .Bold)
		bold := dvui.font_make(weight = .Bold)
		mono := dvui.font_make(dvui.FONT_FAMILY_MONO)

		dvui.text_add("Text layout\n", {font = title})
		dvui.text_add(LONG_TEXT)
		dvui.text_add("Cmd+C" if ODIN_OS == .Darwin else "Ctrl+C", {font = mono})
		dvui.text_add(". Two clicks select a word, three clicks a line. Dragging outside of the area scrolls it.\n\n")

		dvui.text_add("Parts of the text can have different ")
		dvui.text_add("fonts", {font = bold})
		dvui.text_add(", ")
		dvui.text_add("sizes", {font = dvui.font_make(size = 16)})
		dvui.text_add(", ")
		dvui.text_add("colors", {color_text = dvui.Color{0x1c, 0x71, 0xd8, 0xff}})
		dvui.text_add(" and ")
		dvui.text_add("backgrounds", {color_fill = dvui.Color{0xf8, 0xe4, 0x5c, 0xff}, color_text = dvui.BLACK})
		dvui.text_add(". They can also contain ")
		dvui.text_link("https://github.com/radekm/odin-dvui", "links")
		dvui.text_add(" and ")
		if dvui.text_click("clickable text", {font = dvui.font_make(underline = 0.1)}) do state.clicks += 1
		dvui.text_addf(". Number of clicks: %v.\n\n", state.clicks)

		dvui.text_add("Příliš žluťoučký kůň úpěl ďábelské ódy. ŮŘČ\n\n")
		for i in 1 ..= 20 do dvui.text_addf("Paragraph %v. %s\n", i, LONG_TEXT)
	}
}

source :: proc() {
	area := dvui.Options {
		expand           = .Horizontal,
		gravity_y        = 1,
		border           = dvui.rect_all(1),
		margin           = dvui.Rect{0, 8, 0, 0},
		min_size_content = dvui.Size{0, 90},
		max_size_content = dvui.Size{dvui.UNLIMITED, 90},
	}
	if dvui.scroll_area({horizontal = .Auto}, area) {
		font := dvui.font_make(dvui.FONT_FAMILY_MONO)
		if dvui.text_layout({no_break_lines = true}, {expand = .Both, font = font}) do dvui.text_add(SOURCE)
	}
}
