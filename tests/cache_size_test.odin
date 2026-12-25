package tests

import "../dvui"
import "core:math"
import "core:math/rand"
import "core:testing"

@(private = "file")
Cache_Size_Test :: struct {
	using wt:   Widget_Test,
	heights:    [40]f32,
	areas:      [40]f32, // When it is not zero, the height is this divided by the width without the side.
	made:       [40]bool, // In the last frame.
	items:      [40]dvui.Widget_Data,
	invalidate: bool, // For one frame.
	unfocus:    bool, // For one frame.
	refresh:    int, // The item which requests a frame.
	button:     int, // The item with a button instead of its height.
	value:      f32,
	slider_id:  dvui.Id,
}

@(private = "file")
SIDE :: 40

// The test window is 200x100.
@(private = "file")
cache_size_frame :: proc(wt: ^Widget_Test) {
	ct := container_of(wt, Cache_Size_Test, "wt")
	ct.made = {}
	wt.init.info = &wt.scroll
	if dvui.scroll_area(wt.init, {expand = .Both}) {
		for i in 0 ..< len(ct.items) {
			opts := dvui.Options{id_extra = i, expand = .Horizontal, data_out = &ct.items[i]}
			if dvui.cache_size({invalidate = ct.invalidate}, opts) {
				ct.made[i] = true
				if ct.refresh == i do dvui.refresh()
				if ct.button == i {
					wd: dvui.Widget_Data
					dvui.slider(&ct.value, opts = {min_size_content = dvui.Size{100, 20}, data_out = &wd})
					ct.slider_id = wd.id
					continue
				}
				if ct.areas[i] == 0 {
					dvui.spacer({min_size_content = dvui.Size{50, ct.heights[i]}})
					continue
				}
				// In the first frame the box does not know that it must leave space for the side.
				if dvui.box({dir = .Horizontal}, {expand = .Horizontal}) {
					if dvui.box({}, {expand = .Horizontal}) {
						height := math.round(ct.areas[i] / dvui.parent_get().rect.w)
						dvui.spacer({min_size_content = dvui.Size{10, height}})
					}
					dvui.spacer({min_size_content = dvui.Size{SIDE, 10}})
				}
			}
		}
	}
	if ct.unfocus do dvui.focus_set(0)
	ct.invalidate, ct.unfocus = false, false
}

@(private = "file")
cache_size_test_begin :: proc(ct: ^Cache_Size_Test) {
	for &h in ct.heights do h = 50
	ct.refresh, ct.button = -1, -1
	settle(ct, cache_size_frame)
	// The content which was made in the last frame is cached in the next one.
	run_frame(ct, cache_size_frame)
}

@(private = "file")
made_range :: proc(ct: ^Cache_Size_Test) -> (range: [2]int) {
	range = {len(ct.made), -1}
	for made, i in ct.made {
		if made do range = {min(range[0], i), i}
	}
	for i in range[0] ..= range[1] do testing.expect(ct.t, ct.made[i])
	return
}

@(test)
test_cache_size :: proc(t: ^testing.T) {
	ct: Cache_Size_Test
	widget_test_begin(&ct, t)
	cache_size_test_begin(&ct)
	// 100 visible units and 200 below them.
	testing.expect_value(t, made_range(&ct), [2]int{0, 5})
	testing.expect_value(t, ct.scroll.virtual_size.h, 2000)
	testing.expect(t, !run_frame(&ct, cache_size_frame))

	// The place is right immediately, also when the content is made again.
	ct.areas[20] = 150 * 50
	ct.invalidate = true
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 2000)
	ct.scroll.offset.y = 1000
	for run_frame(&ct, cache_size_frame) {
		testing.expect_value(t, ct.scroll.virtual_size.h, 2000)
		testing.expect_value(t, ct.items[20].rect_scale.r.y, 0)
	}
	testing.expect_value(t, made_range(&ct), [2]int{16, 25})

	// A change is not known until the item is near.
	ct.heights[0], ct.heights[18] = 80, 70
	settle(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 2020)
	ct.invalidate = true
	settle(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 2050)
	run_frame(&ct, cache_size_frame)
	range := made_range(&ct)
	testing.expect(t, range[0] > 10 && range[1] < 30)
}

@(test)
test_cache_size_width :: proc(t: ^testing.T) {
	ct: Cache_Size_Test
	widget_test_begin(&ct, t)
	ct.areas = 150 * 50
	cache_size_test_begin(&ct)
	testing.expect_value(t, ct.scroll.virtual_size.h, 2000)

	// Nothing more is made while the width is changing.
	for width in ([?]f32{180, 160, 140, 110}) {
		ct.backend.pixel_size.w, ct.backend.window_size.w = width, width
		testing.expect(t, run_frame(&ct, cache_size_frame))
		testing.expect_value(t, made_range(&ct), [2]int{0, 5})
	}
	settle(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 125 * 40)
	run_frame(&ct, cache_size_frame)
	testing.expect_value(t, made_range(&ct), [2]int{0, 2})

	// The scale can change rounding.
	ct.window.zoom = 0.5
	made: [40]bool
	for more := true; more; {
		more = run_frame(&ct, cache_size_frame)
		for m, i in ct.made do made[i] ||= m
	}
	for m in made do testing.expect(t, m)
}

@(test)
test_cache_size_keeps_used :: proc(t: ^testing.T) {
	ct: Cache_Size_Test
	widget_test_begin(&ct, t)
	cache_size_test_begin(&ct)
	ct.button = 0
	settle(&ct, cache_size_frame)

	// Dragging of the slider continues when it is not visible.
	r := ct.items[0].rect_scale.r
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, {50, r.y + r.h / 2})
	settle(&ct, cache_size_frame)
	ct.unfocus = true
	run_frame(&ct, cache_size_frame)
	testing.expect_value(t, ct.window.focused, 0)
	ct.scroll.offset.y = 1500
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect(t, ct.made[0] && !ct.made[1])
	previous := ct.value
	dvui.window_add_mouse_motion(&ct.window, {80, 50})
	settle(&ct, cache_size_frame)
	testing.expect(t, ct.value > previous)

	dvui.window_add_mouse_button(&ct.window, .Left, .Release, {80, 50})
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect(t, !ct.made[0])

	// The same with keyboard focus.
	ct.scroll.offset.y = 0
	settle(&ct, cache_size_frame)
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, {50, r.y + r.h / 2})
	dvui.window_add_mouse_button(&ct.window, .Left, .Release, {50, r.y + r.h / 2})
	settle(&ct, cache_size_frame)
	ct.scroll.offset.y = 1500
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect(t, ct.made[0])
	testing.expect_value(t, ct.window.focused, ct.slider_id)

	// A click elsewhere takes it.
	dvui.window_add_mouse_button(&ct.window, .Left, .Press, {80, 50})
	dvui.window_add_mouse_button(&ct.window, .Left, .Release, {80, 50})
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect(t, !ct.made[0])
}

// The Tab key goes through all items, also those which are not made at the beginning.
@(test)
test_cache_size_tab :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		wt.init.info = &wt.scroll
		if dvui.scroll_area(wt.init, {expand = .Both}) {
			for i in 0 ..< 50 {
				if dvui.cache_size({}, {id_extra = i}) {
					wd: dvui.Widget_Data
					_ = dvui.button("Button", opts = {data_out = &wd})
					if dvui.focused_id() == wd.id do wt.count = i
				}
			}
		}
	}
	wt.count = -1
	settle(&wt, frame)
	for i in 0 ..< 50 {
		dvui.window_add_key(&wt.window, .Tab, .Down)
		settle(&wt, frame)
		testing.expect_value(t, wt.count, i)
	}
	for i := 48; i >= 0; i -= 1 {
		dvui.window_add_key(&wt.window, .Tab, .Down, {.Left_Shift})
		settle(&wt, frame)
		testing.expect_value(t, wt.count, i)
	}
}

@(test)
test_cache_size_unsettled :: proc(t: ^testing.T) {
	ct: Cache_Size_Test
	widget_test_begin(&ct, t)
	cache_size_test_begin(&ct)

	// The item is made as long as it requests frames. Others are not affected.
	ct.refresh = 3
	for _ in 0 ..< 3 do run_frame(&ct, cache_size_frame)
	ct.scroll.offset.y = 1000
	for _ in 0 ..< 10 do testing.expect(t, run_frame(&ct, cache_size_frame))
	testing.expect(t, ct.made[3] && !ct.made[2] && !ct.made[4])
	// Its size is not held forever.
	ct.heights[3] = 20
	for _ in 0 ..< 3 do run_frame(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 1970)

	// Also after the content is made again.
	ct.refresh = -1
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect(t, !ct.made[3])
	ct.refresh, ct.heights[3] = 3, 90
	ct.scroll.offset.y = 0
	for _ in 0 ..< 10 do run_frame(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 2040)
	ct.refresh = -1

	// Content can appear in an empty item.
	ct.heights[1] = 0
	settle(&ct, cache_size_frame)
	run_frame(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 1990)
	ct.heights[1] = 60
	settle(&ct, cache_size_frame)
	testing.expect_value(t, ct.scroll.virtual_size.h, 2050)
}

// Items which are temporarily moved away remember their size.
@(test)
test_cache_size_hidden :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		wt.init.info = &wt.scroll
		wt.count = 0
		if dvui.scroll_area(wt.init, {expand = .Both}) {
			for i in 0 ..< 40 {
				opts := dvui.Options{id_extra = i}
				if wt.hidden && i % 4 != 0 do opts.rect = dvui.Rect{-10_000, 0, 0, 0}
				if dvui.cache_size({}, opts) {
					dvui.spacer({min_size_content = dvui.Size{50, 50}})
					wt.count += 1
				}
			}
		}
	}
	for hidden in ([?]bool{false, true, false}) {
		wt.hidden = hidden
		run_frame(&wt, frame)
		if hidden do testing.expect_value(t, wt.scroll.virtual_size.h, 500)
		settle(&wt, frame)
		run_frame(&wt, frame)
		testing.expect_value(t, wt.scroll.virtual_size.h, 500 if hidden else 2000)
		testing.expect_value(t, wt.count, 6)
	}
	wt.hidden = true
	settle(&wt, frame)
	wt.hidden = false
	for more := true; more; {
		more = run_frame(&wt, frame)
		testing.expect_value(t, wt.scroll.virtual_size.h, 2000)
		testing.expect(t, wt.count < 10)
	}
}

// The layout must be the same as when everything is made.
@(test)
test_cache_size_random :: proc(t: ^testing.T) {
	ct: Cache_Size_Test
	widget_test_begin(&ct, t)
	ct.refresh, ct.button = -1, -1
	for _ in 0 ..< 300 {
		// Changes in the content must be reported.
		if rand.int_max(3) == 0 {
			for _ in 0 ..< 1 + rand.int_max(5) {
				i := rand.int_max(len(ct.items))
				ct.heights[i] = f32(rand.int_max(150))
				ct.areas[i] = f32(rand.int_max(3) * 3000)
			}
			ct.invalidate = true
		}
		if rand.int_max(3) == 0 {
			width := f32(100 + rand.int_max(200))
			ct.backend.pixel_size.w, ct.backend.window_size.w = width, width
		}
		if rand.int_max(2) == 0 do dvui.scroll_to_fraction(&ct.scroll, rand.float32())
		for _ in 0 ..< rand.int_max(3) do run_frame(&ct, cache_size_frame)
		// Returning from the place outside of the content takes some time.
		for _ in 0 ..< 50 {
			ct.backend.now += 100_000_000
			if !run_frame(&ct, cache_size_frame) do break
		}

		y: f32
		for item, i in ct.items {
			height := ct.heights[i]
			if ct.areas[i] > 0 do height = max(math.round(ct.areas[i] / (item.rect.w - SIDE)), 10)
			testing.expect_value(t, item.rect, dvui.Rect{0, y, ct.scroll.viewport_size.w, height})
			y += height
			r := item.rect_scale.r
			if r.y < 100 && r.y + r.h > 0 do testing.expect(t, ct.made[i])
		}
	}
}
