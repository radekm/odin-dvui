package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	window:      dvui.Window,
	theme:       int,
	size:        Maybe(int),
	align:       Align,
	quality:     Maybe(Quality),
	number:      int,
	color:       int,
	font_size:   strings.Builder,
	city:        strings.Builder,
	show_volume: bool,
	show_about:  bool,
	volume:      f32,
}

Align :: enum {
	Top_Left,
	Center,
	Bottom_Right,
}

Quality :: enum {
	Low,
	High,
}

Named_Color :: struct {
	name:  string,
	color: dvui.Color,
}

COLORS := []Named_Color{{"Red", {220, 60, 60, 255}}, {"Green", {60, 160, 80, 255}}, {"Blue", {60, 110, 220, 255}}}

CITIES := []string {
	"Amsterdam", "Athens", "Barcelona", "Belgrade", "Berlin", "Bratislava", "Brno", "Brussels", "Bucharest", "Budapest",
	"Copenhagen", "Dublin", "Hamburg", "Helsinki", "Lisbon", "Ljubljana", "London", "Madrid", "Milan", "Munich",
	"Oslo", "Ostrava", "Paris", "Prague", "Riga", "Rome", "Sofia", "Stockholm", "Tallinn", "Vienna", "Vilnius",
	"Warsaw", "Zagreb", "Zurich",
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Dropdowns", size = {520, 480}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	state := State {
		number    = 41,
		font_size = strings.builder_make(),
		city      = strings.builder_make(),
		volume    = 0.5,
	}
	defer strings.builder_destroy(&state.font_size)
	defer strings.builder_destroy(&state.city)
	strings.write_string(&state.font_size, "12")
	dvui.window_init(&state.window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&state.window)
	for theme, i in dvui.builtin_themes do if theme.name == state.window.theme.name do state.theme = i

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
	if dvui.box({}, {expand = .Both, background = true, style = .Window, padding = dvui.rect_all(6)}) {
		align := dvui.alignment_begin()
		defer dvui.alignment_end(&align)

		if row("Theme", &align) {
			names := make([]string, len(dvui.builtin_themes), dvui.frame_allocator())
			for theme, i in dvui.builtin_themes do names[i] = theme.name
			if dvui.dropdown(&state.theme, names) do state.window.theme = dvui.builtin_themes[state.theme]^
		}
		if row("Size", &align) do dvui.dropdown(&state.size, {"Small", "Medium", "Large"})
		if row("Alignment", &align) do dvui.dropdown_enum(&state.align)
		if row("Quality", &align) {
			init := dvui.Dropdown_Enum_Init {
				names       = {"Nízká", "Vysoká"},
				placeholder = "Vyberte kvalitu",
				no_clear    = true,
			}
			dvui.dropdown_enum(&state.quality, init)
		}
		if row("Long menu", &align) {
			entries: [100]string
			for &entry, i in entries do entry = fmt.aprintf("Item %v", i + 1, allocator = dvui.frame_allocator())
			dvui.dropdown(&state.number, entries[:])
		}
		if row("Any content", &align) do color_dropdown(state)
		if row("Disabled", &align) do dvui.dropdown(&state.number, {}, {disabled = true})
		dvui.separator({expand = .Horizontal, margin = dvui.rect_all(6)})

		if row("Combo box", &align) {
			dvui.combo_box(&state.font_size, {"8", "10", "12", "14", "18", "24", "36"})
		}
		if row("Suggestions", &align) do city_entry(state)
		dvui.separator({expand = .Horizontal, margin = dvui.rect_all(6)})
		popups(state)
	}
}

@(deferred_none = row_end)
row :: proc(title: string, align: ^dvui.Alignment, loc := #caller_location) -> bool {
	_ = dvui.box_begin({dir = .Horizontal}, {expand = .Horizontal}, loc)
	dvui.label(title, opts = {gravity_y = 0.5})
	dvui.alignment_spacer(align, loc = loc)
	return true
}

row_end :: proc() {
	dvui.box_end(container_of(dvui.parent_get(), dvui.Box_Widget, "wd"))
}

// The dropdown and its items can have any content.
color_dropdown :: proc(state: ^State) {
	swatch := dvui.Options {
		background       = true,
		min_size_content = dvui.Size{16, 16},
		margin           = dvui.Rect{0, 0, 6, 0},
		gravity_y        = 0.5,
	}
	d := dvui.dropdown_begin()
	swatch.color_fill = COLORS[state.color].color
	dvui.spacer(swatch)
	dvui.label(COLORS[state.color].name, opts = d.content_options)
	if dvui.dropdown_open(d) {
		for sample, i in COLORS {
			item := dvui.menu_item_begin({selected = i == state.color}, {id_extra = i})
			swatch.color_fill = sample.color
			dvui.spacer(swatch)
			dvui.label(sample.name, opts = item.content_options)
			dvui.menu_item_end(item)
			if item.chosen do state.color = i
		}
	}
	dvui.dropdown_end(d)
}

// Shows only cities which contain the text.
city_entry :: proc(state: ^State) {
	entry: dvui.Widget_Data
	dvui.text_entry(&state.city, {placeholder = "City"}, {data_out = &entry})
	if dvui.suggestion(&entry, opts = {max_size_content = dvui.Size{dvui.UNLIMITED, 150}}) {
		allocator := dvui.frame_allocator()
		wanted := strings.to_lower(strings.to_string(state.city), allocator)
		for city, i in CITIES {
			if !strings.contains(strings.to_lower(city, allocator), wanted) do continue
			if dvui.menu_item(city, opts = {id_extra = i}) do dvui.text_entry_set(&entry, &state.city, city)
		}
	}
}

popups :: proc(state: ^State) {
	if dvui.box({dir = .Horizontal}) {
		volume: dvui.Widget_Data
		if dvui.button("Volume", opts = {data_out = &volume}) do state.show_volume = true
		if dvui.popup(&state.show_volume, {from = dvui.widget_rect_scale(&volume, .Border).r}) {
			dvui.slider(&state.volume, opts = {min_size_content = dvui.Size{150, 16}})
			if dvui.button("Mute") do state.volume = 0
		}

		if dvui.button("About") do state.show_about = true
		if dvui.popup(&state.show_about) {
			dvui.label("This is an example of dropdowns.\nClick anywhere else to close it.")
			if dvui.button("Close", opts = {gravity_x = 0.5}) do dvui.menu_close()
		}
	}
}
