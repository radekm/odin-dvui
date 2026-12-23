package tests

import "../dvui"
import dvui_testing "../dvui/testing"
import "core:math/rand"
import "core:slice"
import "core:strings"
import "core:testing"
import "core:time"

Cache_Run :: struct {
	text: string,
	font: dvui.Font,
	kind: enum {
		Add,
		Click,
		Hover,
		Link,
	},
	red:  bool,
}

// What both windows show.
Cache_Scene :: struct {
	entry:       bool, // Otherwise there is text_layout.
	runs:        [dynamic]Cache_Run, // Only for text_layout.
	corners:     [2][2]dvui.Size,
	size:        dvui.Size,
	font:        dvui.Font,
	layout_init: dvui.Text_Layout_Init,
	entry_init:  dvui.Text_Entry_Init,
}

Cache_Window :: struct {
	backend:   dvui_testing.Backend,
	window:    dvui.Window,
	selection: dvui.Text_Selection,
	scroll:    dvui.Scroll_Info,
	builder:   strings.Builder, // Only for text_entry.
	clicked:   int, // Index of the run plus one.
	hovered:   dvui.Rect_Physical,
	wait:      Maybe(time.Duration),
}

cache_window_frame :: proc(cw: ^Cache_Window, scene: ^Cache_Scene, t: ^testing.T) {
	cw.backend.now += 20 * time.Millisecond
	cw.clicked, cw.hovered = 0, {}
	testing.expect(t, dvui.window_begin(&cw.window))
	o := dvui.Options {
		font = scene.font,
		rect = dvui.Rect{0, 0, scene.size.w, scene.size.h},
	}
	scene.entry_init.selection = &cw.selection
	scene.layout_init.selection = &cw.selection
	if scene.entry {
		dvui.text_entry(&cw.builder, scene.entry_init, o)
		cw.wait = dvui.window_end(&cw.window)
		return
	}
	horizontal := dvui.Scroll_Mode.Auto if scene.layout_init.no_break_lines else .None
	if dvui.scroll_area({info = &cw.scroll, horizontal = horizontal}, o) {
		if dvui.text_layout(scene.layout_init, {expand = .Horizontal, font = scene.font}) {
			for row, y in scene.corners do for size, x in row {
				if size == {} do continue
				dvui.spacer(
					{gravity_x = f32(x), gravity_y = f32(y), id_extra = 2 * y + x, min_size_content = size},
				)
			}
			for run, i in scene.runs {
				run_options := dvui.Options{font = run.font}
				if run.red do run_options.color_text = dvui.RED
				switch run.kind {
				case .Add:
					dvui.text_add(run.text, run_options)
				case .Click:
					if dvui.text_click(run.text, run_options) do cw.clicked = i + 1
				case .Hover:
					if r, ok := dvui.text_hover(run.text, run_options); ok do cw.hovered = r
				case .Link:
					dvui.text_link("https://example.com", run.text, run_options)
				}
			}
		}
	}
	cw.wait = dvui.window_end(&cw.window)
}

// Random changes of everything that has influence on the layout. One window uses the cache normally, the other one
// forgets it before each frame. Everything must be exactly the same.
@(test)
test_text_layout_cache_random :: proc(t: ^testing.T) {
	SCENARIOS :: #config(CACHE_TEST_SCENARIOS, 200)
	context.random_generator = rand.default_random_generator()
	PIECES := [?]string{"a", "ř", " ", "\n", "word ", "AV", "\t", "\r\n", "\xff", "\xe2\x82", "long_long_long", "😀"}
	KEYS := [?]dvui.Key{.Left, .Right, .Up, .Down, .Home, .End, .Page_Up, .Page_Down, .Backspace, .Delete, .Enter}
	random_text :: proc(pieces: []string, max_count: int) -> string {
		b := strings.builder_make(context.temp_allocator)
		for _ in 0 ..< rand.int_max(max_count + 1) do strings.write_string(&b, rand.choice(pieces))
		return strings.to_string(b)
	}
	random_font :: proc() -> dvui.Font {
		font := dvui.font_make(size = f32(8 + rand.int_max(3) * 4))
		switch rand.int_max(8) {
		case 0:
			font.family = dvui.FONT_FAMILY_MONO
		case 1:
			font.letter_spacing = 0.2
		case 2:
			font.line_height_factor = 0.7 if rand.int_max(2) == 0 else 1.6
		case 3:
			font.weight = .Bold
		case 4:
			font.underline = 0.1
		case 5:
			font.size = 0 if rand.int_max(4) == 0 else 10.3
		}
		return font
	}

	for scenario in 0 ..< SCENARIOS {
		rand.reset(u64(scenario))
		scene := Cache_Scene {
			entry = scenario % 2 == 0,
			size  = {200, 150},
			font  = dvui.font_make(),
			runs  = make([dynamic]Cache_Run, context.temp_allocator),
		}
		scene.entry_init.multiline = scenario % 8 != 0
		scene.entry_init.break_lines = scenario % 4 == 0
		scene.entry_init.placeholder = "Some placeholder"
		windows: [2]Cache_Window
		for &cw in windows {
			dvui_testing.init(&cw.backend, 400, 300)
			dvui.window_init(&cw.window, dvui_testing.backend(&cw.backend))
			cw.window.fade_duration = 0
		}
		defer for &cw in windows {
			dvui.window_destroy(&cw.window)
			dvui_testing.destroy(&cw.backend)
			strings.builder_destroy(&cw.builder)
		}
		initial := random_text(PIECES[:], 200)
		for &cw in windows do strings.write_string(&cw.builder, initial)
		if !scene.entry {
			for _ in 0 ..< rand.int_max(12) {
				append(&scene.runs, Cache_Run{text = random_text(PIECES[:], 30), font = random_font()})
			}
		}
		for &cw in windows {
			cache_window_frame(&cw, &scene, t)
			dvui.window_add_key(&cw.window, .Tab, .Down)
		}

		for step in 0 ..< 60 {
			// Sometimes nothing changes. Everything is then placed at once in the second window.
			for _ in 0 ..< max(0, rand.int_max(5) - 1) {
				choice := rand.int_max(26)
				pos := dvui.Point_Physical{rand.float32() * 220, rand.float32() * 170}
				key := rand.choice(KEYS[:])
				mods := dvui.Mods{.Left_Shift} if rand.int_max(3) == 0 else {}
				if rand.int_max(3) == 0 do mods += WORD
				text := random_text(PIECES[:], 3)
				ticks := f32(rand.int_max(3) - 1)
				at, count := rand.float32(), rand.int_max(4)
				switch choice {
				case 0, 1:
					scene.size.w = f32(20 + rand.int_max(190))
				case 2:
					scene.font = random_font()
				case 3:
					scene.layout_init.no_break_lines ~= true
					scene.entry_init.break_lines ~= true
				case 4:
					scene.layout_init.kerning = rand.choice([]Maybe(bool){nil, true, false})
					scene.entry_init.kerning = scene.layout_init.kerning
				case 5:
					scene.corners = {}
					for _ in 0 ..< rand.int_max(3) {
						size := dvui.Size{rand.float32() * 120, rand.float32() * 60}
						scene.corners[rand.int_max(2)][rand.int_max(2)] = size
					}
				case 6:
					if scenario % 3 == 0 do scene.entry_init.password_char = rand.choice([]rune{0, '•', '*'})
				case 7, 8, 9:
					if scene.entry do break
					run := Cache_Run {
						text = random_text(PIECES[:], 20),
						font = random_font(),
						kind = rand.choice_enum(type_of(Cache_Run{}.kind)),
						red  = rand.int_max(2) == 0,
					}
					if choice == 7 || len(scene.runs) == 0 {
						inject_at(&scene.runs, rand.int_max(len(scene.runs) + 1), run)
						break
					}
					changed := &scene.runs[rand.int_max(len(scene.runs))]
					switch rand.int_max(6) {
					case 0:
						ordered_remove(&scene.runs, rand.int_max(len(scene.runs)))
					case 1:
						changed^ = run
					case 2:
						changed.font = run.font
					case 3:
						changed.kind, changed.red = run.kind, run.red
					case 4:
						// Move the boundary between two runs without changing the whole text.
						index := rand.int_max(len(scene.runs))
						if index + 1 >= len(scene.runs) do break
						a, b := &scene.runs[index], &scene.runs[index + 1]
						both := strings.concatenate({a.text, b.text}, context.temp_allocator)
						boundary := rand.int_max(len(both) + 1)
						a.text, b.text = both[:boundary], both[boundary:]
					case 5:
						changed.text = changed.text[:rand.int_max(len(changed.text) + 1)]
					}
				}
				for &cw in windows do switch choice {
				case 10:
					cw.backend.content_scale = 1 + f32(count) * 0.3
				case 11:
					if count < 2 do cw.window.kerning ~= true
					else do cw.window.snap_to_pixels ~= true
				case 12:
					// The same name, but a different font.
					if count > 0 do break
					data := #load("../dvui/fonts/RobotoMono-Regular.ttf")
					if at < 0.5 do data = #load("../dvui/fonts/Roboto-Regular.ttf")
					dvui.font_add(&cw.window, dvui.FONT_FAMILY_DEFAULT, data)
				case 13:
					// The application changes the text.
					buf := &cw.builder.buf
					start := int(at * f32(len(buf)))
					remove_range(buf, start, min(start + count, len(buf)))
					inject_at_elem_string(buf, start, text)
				case 14, 15, 16:
					dvui.window_add_text(&cw.window, text)
				case 17:
					dvui.window_add_composition(&cw.window, text, {0, count})
				case 18, 19:
					dvui.window_add_key(&cw.window, key, .Down, mods)
				case 20:
					dvui.window_add_key(&cw.window, .Z, .Down, COMMAND + (SHIFT if count == 0 else {}))
				case 21:
					dvui.window_add_mouse_button(&cw.window, .Left, .Press, pos)
					if count > 0 do dvui.window_add_mouse_button(&cw.window, .Left, .Release, pos)
				case 22, 24, 25:
					dvui.window_add_mouse_motion(&cw.window, pos)
				case 23:
					dvui.window_add_mouse_wheel(&cw.window, .Vertical, ticks)
				}
			}

			a, b := &windows[0], &windows[1]
			for _, c in b.window.text_layouts {
				clear(&c.text)
				clear(&c.runs)
				clear(&c.segments)
				clear(&c.lines)
			}
			for &cw in windows do cache_window_frame(&cw, &scene, t)

			ok := testing.expect_value(t, a.selection, b.selection)
			ok &= testing.expect_value(t, a.scroll, b.scroll)
			ok &= testing.expect_value(t, a.clicked, b.clicked)
			ok &= testing.expect_value(t, a.hovered, b.hovered)
			ok &= testing.expect_value(t, a.wait, b.wait)
			ok &= testing.expect_value(t, a.backend.cursor, b.backend.cursor)
			ok &= testing.expect_value(t, len(a.backend.opened_urls), len(b.backend.opened_urls))
			ok &= testing.expect(t, string(a.builder.buf[:]) == string(b.builder.buf[:]))
			ok &= testing.expect_value(t, len(a.window.text_layouts), 1)
			for id, ca in a.window.text_layouts {
				cb := b.window.text_layouts[id]
				ok &= testing.expect(t, slice.equal(ca.text[:], cb.text[:]))
				ok &= testing.expect(t, slice.equal(ca.segments[:], cb.segments[:]))
				if ok &= testing.expect_value(t, len(ca.lines), len(cb.lines)); !ok do break
				for la, i in ca.lines {
					lb := cb.lines[i]
					// They can be higher than needed after changes.
					ok &= la.examined >= lb.examined && la.tested_h >= lb.tested_h
					la := la
					la.examined, la.tested_h = lb.examined, lb.tested_h
					ok &= la == lb
				}
			}
			calls_a, calls_b := a.backend.draw_calls[:], b.backend.draw_calls[:]
			ok &= len(calls_a) == len(calls_b)
			for i in 0 ..< min(len(calls_a), len(calls_b)) {
				ok &= slice.equal(calls_a[i].vertices, calls_b[i].vertices) && calls_a[i].clip == calls_b[i].clip
			}
			if !testing.expectf(t, ok, "Scenario %v differs in step %v", scenario, step) do return
		}
	}
}

// Finds out which lines were placed again by a mark in the others.
@(test)
test_text_layout_cache_reuse :: proc(t: ^testing.T) {
	cw: Cache_Window
	dvui_testing.init(&cw.backend, 400, 300)
	dvui.window_init(&cw.window, dvui_testing.backend(&cw.backend))
	defer {
		dvui.window_destroy(&cw.window)
		dvui_testing.destroy(&cw.backend)
		strings.builder_destroy(&cw.builder)
	}
	scene := Cache_Scene {
		entry = true,
		size  = {200, 150},
		font  = dvui.font_make(),
	}
	scene.entry_init.multiline = true
	scene.entry_init.break_lines = true
	for _ in 0 ..< 100 do strings.write_string(&cw.builder, "First words which are too long for a line.\nshort\n")
	for _ in 0 ..< 3 do cache_window_frame(&cw, &scene, t)
	dvui.window_add_key(&cw.window, .Tab, .Down)
	cache_window_frame(&cw, &scene, t)

	expect_placed :: proc(
		cw: ^Cache_Window,
		scene: ^Cache_Scene,
		t: ^testing.T,
		low, high: int,
		loc := #caller_location,
	) {
		MARK :: 12345
		for _, c in cw.window.text_layouts do for &s in c.segments do s.ascent = MARK
		cache_window_frame(cw, scene, t)
		placed := 0
		for _, c in cw.window.text_layouts do for s in c.segments do if s.ascent != MARK do placed += 1
		testing.expectf(t, placed >= low && placed <= high, "%v lines were placed", placed, loc = loc)
	}
	expect_placed(&cw, &scene, t, 0, 0)
	dvui.window_add_mouse_motion(&cw.window, {50, 50})
	dvui.window_add_mouse_wheel(&cw.window, .Vertical, 1)
	expect_placed(&cw, &scene, t, 0, 0)
	cw.selection = {2500, 2500, .After}
	dvui.window_add_text(&cw.window, "x")
	expect_placed(&cw, &scene, t, 1, 4)
	dvui.window_add_key(&cw.window, .Enter, .Down)
	expect_placed(&cw, &scene, t, 1, 4)
	dvui.window_add_key(&cw.window, .Z, .Down, COMMAND)
	expect_placed(&cw, &scene, t, 1, 4)
	inject_at_elem_string(&cw.builder.buf, 100, "words ")
	expect_placed(&cw, &scene, t, 1, 4)
	// Only broken lines depend on the width.
	scene.size.w += 1
	line_count := 0
	for _, c in cw.window.text_layouts do line_count = len(c.lines)
	expect_placed(&cw, &scene, t, 100, line_count - 99)
	// The cache is freed together with the widget.
	testing.expect_value(t, len(cw.window.text_layouts), 1)
	for _ in 0 ..< 2 {
		testing.expect(t, dvui.window_begin(&cw.window))
		dvui.window_end(&cw.window)
	}
	testing.expect_value(t, len(cw.window.text_layouts), 0)
}
