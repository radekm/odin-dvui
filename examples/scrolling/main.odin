package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:              dvui.Window,
	first, last:         int, // Shown messages.
	messages:            dvui.Scroll_Info,
	keep_position:       bool,
	add_automatically:   bool,
	overlay:             bool,
	header, side, table: dvui.Scroll_Info,
	rows:                dvui.Scroll_Info,
	selected_row:        int,
	articles:            dvui.Scroll_Info,
	articles_wanted:     int,
	articles_filtered:   bool,
	articles_made:       int, // In the previous frame.
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Scrolling", size = {1290, 520}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		first         = 100,
		last          = 120,
		keep_position = true,
		selected_row  = -1,
	}
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&state.window) {
			frame(&state)
			wait = dvui.window_end(&state.window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &state.window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	page := dvui.Options {
		expand     = .Both,
		background = true,
		style      = .Window,
		padding    = dvui.rect_all(6),
	}
	if dvui.box({dir = .Horizontal, equal_space = true}, page) {
		if dvui.group_box("Messages", {expand = .Both}) do messages(state)
		if dvui.box({equal_space = true}, {expand = .Both}) {
			if dvui.group_box("Synchronized areas", {expand = .Both}) do synchronized_areas(state)
			if dvui.group_box("Many rows", {expand = .Both}) do many_rows(state)
		}
		if dvui.group_box("Rows with different heights", {expand = .Both}) do articles(state)
	}
}

messages :: proc(state: ^State) {
	info := &state.messages
	// New messages are shown immediately when the user is at the end.
	at_end := info.offset.y >= dvui.scroll_max(info^)
	previous_last := state.last
	changed_above := false

	if dvui.box({dir = .Horizontal}) {
		if dvui.button("Add above") do state.first, changed_above = max(state.first - 5, 0), true
		if dvui.button("Remove above") do state.first, changed_above = min(state.first + 5, state.last), true
		if dvui.button("Add below") do state.last += 5
		if dvui.button("Remove below") do state.last = max(state.last - 5, state.first)
	}
	if dvui.box({dir = .Horizontal}) {
		if dvui.button("To the beginning") do dvui.scroll_to(info, 0)
		if dvui.button("To the end") do dvui.scroll_to(info, max(f32))
	}
	dvui.checkbox(&state.keep_position, "Keep position when something changes above")
	dvui.checkbox(&state.add_automatically, "Add a message every second")
	dvui.checkbox(&state.overlay, "Scroll bar over the content")
	timer := dvui.id_get()
	if state.add_automatically && dvui.timer_done_or_none(timer) {
		if _, running := dvui.timer_get(timer).?; running do state.last += 1
		dvui.timer_start(timer, time.Second)
	}

	init := dvui.Scroll_Area_Init {
		info         = info,
		vertical_bar = .Auto_Overlay if state.overlay else .Auto,
		lock_visible = changed_above && state.keep_position,
	}
	if dvui.scroll_area(init, {expand = .Both, style = .Content}) {
		for i in state.first ..< state.last {
			reply := i % 3 == 2
			o := dvui.Options {
				id_extra   = i,
				gravity_x  = 1 if reply else 0,
				margin     = dvui.rect_all(4),
				background = true,
				corners    = dvui.CORNER_RECT_DEFAULT,
				style      = .Highlight if reply else .Window,
			}
			dvui.labelf("Reply %v" if reply else "Message %v", i, opts = o)
		}
	}
	if at_end && state.last > previous_last && info.user_scroll.y >= 0 do dvui.scroll_to(info, max(f32))
}

synchronized_areas :: proc(state: ^State) {
	CELL :: dvui.Size{70, 20}
	SIDE :: 80
	// Space next to scroll bars of the table. The areas must be equally large to reach the same end.
	BAR :: dvui.SCROLL_BAR_SIZE
	// All areas use the same offset in this frame.
	offset := state.table.offset

	if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
		dvui.spacer({min_size_content = dvui.Size{SIDE, 0}})
		header := dvui.Scroll_Area_Init {
			info           = &state.header,
			horizontal     = .Auto,
			horizontal_bar = .Hide,
			frame_offset   = dvui.Point{offset.x, 0},
		}
		if dvui.scroll_area(header, {expand = .Horizontal, margin = dvui.Rect{0, 0, BAR, 0}}) {
			if dvui.box({dir = .Horizontal}) {
				for x in 0 ..< 15 do dvui.labelf("Column %v", x, opts = {id_extra = x, min_size_content = CELL})
			}
		}
	}
	if dvui.box({dir = .Horizontal}, {expand = .Both}) {
		side := dvui.Scroll_Area_Init {
			info         = &state.side,
			vertical_bar = .Hide,
			frame_offset = dvui.Point{0, offset.y},
		}
		side_options := dvui.Options {
			expand           = .Vertical,
			margin           = dvui.Rect{0, 0, 0, BAR},
			min_size_content = dvui.Size{SIDE, 0},
			max_size_content = dvui.Size{SIDE, dvui.UNLIMITED},
		}
		if dvui.scroll_area(side, side_options) {
			for y in 0 ..< 20 {
				dvui.labelf("Row %v", y, opts = {id_extra = y, min_size_content = dvui.Size{0, CELL.h}})
			}
		}
		table := dvui.Scroll_Area_Init {
			info           = &state.table,
			horizontal     = .Auto,
			vertical_bar   = .Show,
			horizontal_bar = .Show,
			frame_offset   = offset,
		}
		if dvui.scroll_area(table, {expand = .Both, style = .Content}) {
			for y in 0 ..< 20 {
				if dvui.box({dir = .Horizontal}, {id_extra = y}) {
					for x in 0 ..< 15 do dvui.labelf("%v", x * y, opts = {id_extra = x, min_size_content = CELL})
				}
			}
		}
	}

	// The user can scroll any of them.
	if state.header.offset.x != offset.x do state.table.offset.x = state.header.offset.x
	if state.side.offset.y != offset.y do state.table.offset.y = state.side.offset.y
	state.header.offset.x = state.table.offset.x
	state.side.offset.y = state.table.offset.y
}

// Only visible rows are created, so the number of rows does not matter.
many_rows :: proc(state: ^State) {
	ROW_COUNT :: 100_000
	ROW_HEIGHT :: 24
	info := &state.rows
	info.virtual_size.h = ROW_COUNT * ROW_HEIGHT
	if dvui.scroll_area({info = info, vertical = .Given}, {expand = .Both, style = .Content}) {
		first := int(info.offset.y / ROW_HEIGHT)
		last := min(first + int(info.viewport_size.h / ROW_HEIGHT) + 2, ROW_COUNT)
		for i in max(first, 0) ..< last {
			o := dvui.Options {
				id_extra   = i,
				rect       = dvui.Rect{0, f32(i) * ROW_HEIGHT, 0, ROW_HEIGHT},
				expand     = .Horizontal,
				padding    = dvui.Rect{6, 2, 6, 2},
				background = true,
				style      = .Highlight if i == state.selected_row else .Content,
				tab_index  = 0,
			}
			text := fmt.aprintf("Row %v", i, allocator = dvui.frame_allocator())
			if dvui.label_click(text, opts = o) do state.selected_row = i
		}
	}
}

// Heights of rows depend on their content and width. They are remembered, so only rows near the visible ones are made.
articles :: proc(state: ^State) {
	ARTICLE_COUNT :: 5000
	SENTENCE :: "This text is broken into lines, so its height depends on the width of the window. "
	info := &state.articles
	wanted: Maybe(int)

	dvui.checkbox(&state.articles_filtered, "Only every tenth")
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Article", opts = {gravity_y = 0.5})
		init := dvui.Text_Entry_Number_Init{min = 0, max = ARTICLE_COUNT - 1}
		_, enter := dvui.text_entry_number(&state.articles_wanted, init, {min_size_content = dvui.Size{60, 0}})
		if dvui.button("Show") || enter do wanted = state.articles_wanted
	}
	dvui.labelf("Made in the previous frame: %v of %v", state.articles_made, ARTICLE_COUNT)

	state.articles_made = 0
	wanted_y: Maybe(f32)
	if dvui.scroll_area({info = info}, {expand = .Both, style = .Content}) {
		for i in 0 ..< ARTICLE_COUNT {
			wd: dvui.Widget_Data
			o := dvui.Options{id_extra = i, expand = .Horizontal, data_out = &wd}
			// A row outside of the area takes no space, but its height is still remembered.
			if state.articles_filtered && i % 10 != 0 do o.rect = dvui.Rect{-10_000, 0, 0, 0}
			if dvui.cache_size({}, o) {
				state.articles_made += 1
				if dvui.text_layout({}, {expand = .Horizontal, margin = dvui.rect_all(4), style = .Window}) {
					dvui.text_addf("Article %v. ", i, opts = {font = dvui.font_make(weight = .Bold)})
					for _ in 0 ..< i % 5 do dvui.text_add(SENTENCE)
				}
			}
			if wanted == i && o.rect == nil do wanted_y = wd.rect.y
		}
	}
	if y, ok := wanted_y.?; ok do dvui.scroll_to(info, y)
}
