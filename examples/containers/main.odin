package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Containers", size = {560, 640}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame()
			wait = dvui.window_end(&window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc() {
	if dvui.scroll_area({}, {expand = .Both, padding = dvui.rect_all(10)}) {
		heading := dvui.Options{expand = .Horizontal}
		if dvui.expander("Flexbox", {default_expanded = true}, heading) do flexboxes()
		if dvui.expander("Overlay", {default_expanded = true}, heading) do overlays()
		if dvui.expander("Scale", {default_expanded = true}, heading) do scaled()
		if dvui.expander("Paned", {default_expanded = true}, heading) do panes()
		if dvui.expander("Virtual parent", opts = heading) do virtual_parents()
		_ = dvui.expander("Disabled expander", {disabled = true}, heading)
	}
}

flexboxes :: proc() {
	WORDS :: "Children are placed next to each other and continue in a new row"
	@(static) justify: dvui.Flexbox_Justify
	if dvui.box({dir = .Horizontal}) {
		dvui.label("Rows are in the", opts = {gravity_y = 0.5})
		dvui.dropdown_enum(&justify)
	}
	if dvui.flexbox({justify_content = justify}, {expand = .Horizontal}) {
		for word, i in strings.fields(WORDS, dvui.frame_allocator()) do dvui.button(word, opts = {id_extra = i})
	}

	dvui.label("Cells with a common border and a different color in each row and column:")
	border := dvui.rect_all(1)
	flexbox := dvui.flexbox_begin({justify, {1, 1}}, {expand = .Horizontal})
	defer dvui.flexbox_end(flexbox)
	for i in 0 ..< 16 {
		// The position is known after the cell starts.
		if dvui.box({}, {id_extra = i, border = border}) {
			style := dvui.Style.Content if (flexbox.row + flexbox.col) % 2 == 0 else .Control
			cell := dvui.Options {
				background       = true,
				style            = style,
				min_size_content = dvui.Size{60, 0},
			}
			dvui.labelf("%v\n(%v, %v)", i, flexbox.row, flexbox.col, init = {align = {0.5, 0.5}}, opts = cell)
		}
	}
}

overlays :: proc() {
	if dvui.overlay({min_size_content = dvui.Size{240, 110}, background = true, border = dvui.rect_all(1)}) {
		dvui.label("Top left")
		dvui.label("Bottom right", opts = {gravity_x = 1, gravity_y = 1})
		large := dvui.Options {
			gravity_x  = 0.4,
			gravity_y  = 0.4,
			padding    = dvui.rect_all(20),
			background = true,
			style      = .Highlight,
		}
		dvui.label("Under", opts = large)
		dvui.button("Over", opts = {gravity_x = 0.65, gravity_y = 0.7})
	}
}

scaled :: proc() {
	@(static) factor: f32 = 1.5
	@(static) checked: bool
	@(static) value: f32 = 0.5
	@(static) expand: dvui.Expand
	dvui.slider_entry(&factor, "Factor: %.2f", {min = 0.2, max = 4}, {min_size_content = dvui.Size{200, 0}})
	if dvui.scale(factor) {
		if dvui.box({dir = .Horizontal}, {background = true, border = dvui.rect_all(1), padding = dvui.rect_all(4)}) {
			dvui.checkbox(&checked, "Checkbox", opts = {gravity_y = 0.5})
			dvui.slider(&value, opts = {gravity_y = 0.5, min_size_content = dvui.Size{80, 16}})
			dvui.dropdown_enum(&expand, opts = {gravity_y = 0.5})
		}
	}
}

panes :: proc() {
	@(static) collapsed_size: f32 = 400
	@(static) pane: dvui.Pane
	@(static) chosen := 0
	border := dvui.Options{background = true, border = dvui.rect_all(1)}
	size := dvui.Options {
		expand           = .Horizontal,
		min_size_content = dvui.Size{0, 130},
		max_size_content = dvui.Size{dvui.UNLIMITED, 130},
	}

	dvui.label("The handle between panes is shown under the mouse. Drag it, or make the window narrower.")
	slider := dvui.Options{expand = .Horizontal}
	dvui.slider_entry(&collapsed_size, "Collapse under %.0f", {min = 0, max = 800, interval = 10}, slider)
	if dvui.paned({collapsed_size = collapsed_size, pane = &pane, default_ratio = 0.3, handle_margin = 4}, size) {
		if dvui.paned_first(border) {
			if dvui.scroll_area({}, {expand = .Both}) {
				for i in 0 ..< 10 {
					text := fmt.aprintf("Item %v", i + 1, allocator = dvui.frame_allocator())
					if !dvui.label_click(text, opts = {id_extra = i}) do continue
					chosen = i
					pane = .Second
				}
			}
		}
		if dvui.paned_second(border) {
			if dvui.paned_collapsed() && dvui.button("Back") do pane = .First
			dvui.labelf("Details of item %v", chosen + 1)
		}
	}

	size.min_size_content, size.max_size_content = dvui.Size{0, 180}, nil
	dvui.label("The first pane has the size of its content:")
	if dvui.paned({vertical = true, handle_show_distance = 60, autofit = dvui.Paned_Autofit{max_ratio = 0.8}}, size) {
		if dvui.paned_first(border) {
			dvui.label("First line\nSecond line")
			if dvui.button("Hide") do dvui.paned_animate_ratio(0)
		}
		if dvui.paned_second(border) {
			dvui.label("The handle appears when the mouse is near.")
			if dvui.button("Fit the first pane") do dvui.paned_autofit()
		}
	}
}

virtual_parents :: proc() {
	@(static) names := [?]string{"First", "Second", "Third"}
	@(static) enabled: [len(names)]bool
	// All widgets are directly in the box, but rows have different IDs.
	row :: proc(name: string, enabled: ^bool) {
		dvui.checkbox(enabled, name)
		if enabled^ do dvui.labelf("%v is enabled", name, opts = {margin = dvui.Rect{20, 0, 0, 0}})
	}
	for name, i in names {
		if dvui.virtual_parent({id_extra = i}) do row(name, &enabled[i])
	}
}
