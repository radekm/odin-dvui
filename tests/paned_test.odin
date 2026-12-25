package tests

import "../dvui"
import "core:math"
import "core:math/rand"
import "core:testing"
import "core:time"

@(private = "file")
Paned_Test :: struct {
	using wt:    Widget_Test,
	settings:    dvui.Paned_Init,
	size:        dvui.Size,
	pane_sizes:  [dvui.Pane]dvui.Size,
	pane:        dvui.Pane,
	ratio:       f32,
	animate_to:  Maybe(f32),
	fit:         bool,
	// Output.
	id:          dvui.Id,
	shown:       bit_set[dvui.Pane],
	panes:       [dvui.Pane]dvui.Widget_Data,
	collapsed:   bool,
	content_ids: [dvui.Pane]dvui.Id,
}

@(private = "file", deferred_in = paned_test_end)
paned_test_begin :: proc(pt: ^Paned_Test, t: ^testing.T, content_scale: f32 = 1) {
	widget_test_init(pt, t, content_scale)
	pt.size = {104, 50}
	pt.ratio = 0.5
	pt.settings = {
		ratio          = &pt.ratio,
		pane           = &pt.pane,
		collapsed_size = 60,
	}
}

@(private = "file")
paned_test_end :: proc(pt: ^Paned_Test, t: ^testing.T, content_scale: f32) {
	widget_test_end(pt, t, content_scale)
}

@(private = "file")
paned_frame :: proc(wt: ^Widget_Test) {
	pt := container_of(wt, Paned_Test, "wt")
	pt.shown = {}
	// The same widget can be in both panes.
	content :: proc(pt: ^Paned_Test, pane: dvui.Pane) {
		wd: dvui.Widget_Data
		dvui.spacer({min_size_content = pt.pane_sizes[pane], data_out = &wd})
		pt.content_ids[pane] = wd.id
	}
	p := dvui.paned_begin(pt.settings, {rect = dvui.Rect{10, 20, pt.size.w, pt.size.h}})
	defer dvui.paned_end(p)
	pt.id = p.id
	pt.collapsed = dvui.paned_collapsed()
	if dvui.paned_first({data_out = &pt.panes[.First]}) {
		pt.shown += {.First}
		content(pt, .First)
		if ratio, ok := pt.animate_to.?; ok do dvui.paned_animate_ratio(ratio)
		if pt.fit do dvui.paned_autofit()
	}
	if dvui.paned_second({data_out = &pt.panes[.Second]}) {
		pt.shown += {.Second}
		content(pt, .Second)
	}
	pt.animate_to = nil
	pt.fit = false
}

@(private = "file")
move :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.None) {
	dvui.window_add_mouse_motion(&wt.window, pos, button)
}

@(private = "file")
press :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_button(&wt.window, button, .Press, pos)
}

@(private = "file")
release :: proc(wt: ^Widget_Test, pos: dvui.Point_Physical, button := dvui.Mouse_Button.Left) {
	dvui.window_add_mouse_button(&wt.window, button, .Release, pos)
}

// Makes a frame after the given time.
@(private = "file")
paned_wait :: proc(pt: ^Paned_Test, wait: time.Duration) {
	pt.backend.now += wait
	_ = run_frame(pt, paned_frame)
}

@(private = "file")
expect_pane :: proc(pt: ^Paned_Test, pane: dvui.Pane, expected: dvui.Rect, loc := #caller_location) {
	r := pt.panes[pane].rect
	same := true
	for v in ([4]f32{r.x - expected.x, r.y - expected.y, r.w - expected.w, r.h - expected.h}) do same &&= abs(v) < 0.01
	testing.expect(pt.t, pane in pt.shown, "The pane is not shown", loc = loc)
	testing.expectf(pt.t, same, "%v is at %v, not at %v", pane, r, expected, loc = loc)
}

@(test)
test_paned_layout :: proc(t: ^testing.T) {
	pt: Paned_Test
	paned_test_begin(&pt, t, content_scale = 0.5)
	pt.pane_sizes = {.First = {30, 20}, .Second = {10, 45}}
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 50, 50})
	expect_pane(&pt, .Second, {54, 0, 50, 50})
	testing.expect_value(t, pt.panes[.Second].rect_scale.r, dvui.Rect_Physical{32, 10, 25, 25})
	testing.expect_value(t, pt.window.ids.states[pt.id].min_size, dvui.Size{30, 45})
	testing.expect(t, pt.content_ids[.First] != pt.content_ids[.Second])
	testing.expect_value(t, pt.collapsed, false)

	// The ratio can be changed immediately. The gap for the handle stays also when a pane is hidden.
	pt.settings.handle_size = 2
	pt.settings.handle_margin = 1
	pt.ratio = 0.25
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 25, 50})
	expect_pane(&pt, .Second, {29, 0, 75, 50})
	for ratio in ([?]f32{0, -1, math.nan_f32()}) {
		pt.ratio = ratio
		settle(&pt, paned_frame)
		testing.expect_value(t, pt.shown, bit_set[dvui.Pane]{.Second})
		expect_pane(&pt, .Second, {4, 0, 100, 50})
	}
	pt.ratio = 2
	settle(&pt, paned_frame)
	testing.expect_value(t, pt.shown, bit_set[dvui.Pane]{.First})
	expect_pane(&pt, .First, {0, 0, 100, 50})

	pt.settings.vertical = true
	pt.settings.collapsed_size = 0
	pt.size = {50, 24}
	pt.ratio = 0.25
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 50, 5})
	expect_pane(&pt, .Second, {0, 9, 50, 15})

	pt.size = {}
	settle(&pt, paned_frame)
}

@(test)
test_paned_drag :: proc(t: ^testing.T) {
	for vertical in ([?]bool{false, true}) {
		pt: Paned_Test
		paned_test_begin(&pt, t)
		pt.settings.vertical = vertical
		pt.settings.handle_margin = 3
		pt.size = {60, 110} if vertical else {110, 60}
		pt.backend.pixel_size, pt.backend.window_size = {200, 200}, {200, 200}
		settle(&pt, paned_frame)
		// Along the direction of panes. The handle is from 50 to 60 with its margins.
		at :: proc(pt: ^Paned_Test, pos: f32) -> dvui.Point_Physical {
			return {30, 20 + pos} if pt.settings.vertical else {10 + pos, 40}
		}

		move(&pt, at(&pt, 49))
		settle(&pt, paned_frame)
		testing.expect_value(t, pt.backend.cursor, dvui.Cursor.Arrow)
		move(&pt, at(&pt, 51))
		settle(&pt, paned_frame)
		testing.expect_value(t, pt.backend.cursor, dvui.Cursor.Resize_N_S if vertical else dvui.Cursor.Resize_W_E)

		// Pressing does not move the handle.
		press(&pt, at(&pt, 51))
		settle(&pt, paned_frame)
		testing.expect_value(t, pt.ratio, 0.5)
		for pos in ([?]f32{41, 71, 11, 91}) {
			move(&pt, at(&pt, pos))
			settle(&pt, paned_frame)
			expect_near(t, pt.ratio, (pos - 1) / 100)
			first := pt.panes[.First].rect
			expect_near(t, first.h if vertical else first.w, pos - 1)
		}
		// Going outside and back does not change the place where the user holds it.
		for pos in ([?]f32{-50, 200, 31}) {
			move(&pt, at(&pt, pos))
			settle(&pt, paned_frame)
			expect_near(t, pt.ratio, clamp((pos - 1) / 100, 0, 1))
		}
		testing.expect_value(t, pt.backend.cursor, dvui.Cursor.Resize_N_S if vertical else dvui.Cursor.Resize_W_E)
		release(&pt, at(&pt, 31))
		settle(&pt, paned_frame)
		move(&pt, at(&pt, 61))
		settle(&pt, paned_frame)
		expect_near(t, pt.ratio, 0.3)

		// The handle can be taken also at both ends.
		for end in ([?]f32{0, 1}) {
			pt.ratio = end
			settle(&pt, paned_frame)
			press(&pt, at(&pt, 5 + 100 * end))
			settle(&pt, paned_frame)
			testing.expect_value(t, pt.ratio, end)
			move(&pt, at(&pt, 55))
			settle(&pt, paned_frame)
			release(&pt, at(&pt, 55))
			settle(&pt, paned_frame)
			expect_near(t, pt.ratio, 0.5)
		}

		// A finger moves it too and other buttons do not.
		press(&pt, at(&pt, 55), .Right)
		move(&pt, at(&pt, 75))
		release(&pt, at(&pt, 75), .Right)
		settle(&pt, paned_frame)
		expect_near(t, pt.ratio, 0.5)
		press(&pt, at(&pt, 55), .Touch_0)
		move(&pt, at(&pt, 75), .Touch_0)
		release(&pt, at(&pt, 75), .Touch_0)
		settle(&pt, paned_frame)
		expect_near(t, pt.ratio, 0.7)
	}
}

@(test)
test_paned_collapse :: proc(t: ^testing.T) {
	pt: Paned_Test
	paned_test_begin(&pt, t)
	pt.ratio = 0.3
	settle(&pt, paned_frame)

	// The second pane disappears gradually.
	pt.size.w = 54
	paned_wait(&pt, 0)
	expect_pane(&pt, .First, {0, 0, 15, 50})
	paned_wait(&pt, 125 * time.Millisecond)
	expect_pane(&pt, .First, {0, 0, 52 * 0.65, 50})
	testing.expect_value(t, pt.collapsed, false)
	paned_wait(&pt, 126 * time.Millisecond)
	testing.expect_value(t, pt.collapsed, true)
	testing.expect_value(t, pt.shown, bit_set[dvui.Pane]{.First})
	expect_pane(&pt, .First, {0, 0, 54, 50})
	settle(&pt, paned_frame)
	testing.expect_value(t, pt.ratio, 0.3)

	// Collapsed panes slide with their full size.
	pt.pane = .Second
	paned_wait(&pt, 0)
	paned_wait(&pt, 125 * time.Millisecond)
	testing.expect_value(t, pt.collapsed, true)
	expect_pane(&pt, .First, {-27, 0, 54, 50})
	expect_pane(&pt, .Second, {27, 0, 54, 50})
	paned_wait(&pt, 126 * time.Millisecond)
	testing.expect_value(t, pt.shown, bit_set[dvui.Pane]{.Second})
	expect_pane(&pt, .Second, {0, 0, 54, 50})

	// There is no handle.
	press(&pt, {12, 40})
	move(&pt, {40, 40})
	release(&pt, {40, 40})
	settle(&pt, paned_frame)
	expect_pane(&pt, .Second, {0, 0, 54, 50})

	// It returns to the same ratio and remembers the pane.
	pt.size.w = 104
	paned_wait(&pt, 0)
	testing.expect_value(t, pt.collapsed, false)
	paned_wait(&pt, 125 * time.Millisecond)
	expect_near(t, pt.panes[.First].rect.w, 102 * 0.15)
	// It can turn back in the middle.
	pt.size.w = 54
	paned_wait(&pt, 0)
	expect_near(t, pt.panes[.First].rect.w, 52 * 0.15)
	paned_wait(&pt, 250 * time.Millisecond)
	testing.expect_value(t, pt.shown, bit_set[dvui.Pane]{.Second})
	pt.size.w = 104
	paned_wait(&pt, 0)
	paned_wait(&pt, 250 * time.Millisecond)
	expect_pane(&pt, .First, {0, 0, 30, 50})

	// Without the application the larger pane is shown.
	pt.settings.pane = nil
	pt.pane = .First
	for ratio in ([?]f32{0.4, 0.5}) {
		pt.ratio = ratio
		pt.size.w = 54
		paned_wait(&pt, 0)
		paned_wait(&pt, time.Second)
		testing.expect_value(t, pt.shown, bit_set[dvui.Pane]{.First} if ratio == 0.5 else {.Second})
		pt.size.w = 104
		paned_wait(&pt, 0)
		paned_wait(&pt, time.Second)
		testing.expect_value(t, pt.ratio, ratio)
	}
}

// Nothing moves when paned appears, even when its size is not known in the first frame.
@(test)
test_paned_first_frames :: proc(t: ^testing.T) {
	for final_size in ([?]f32{54, 104}) {
		pt: Paned_Test
		paned_test_begin(&pt, t)
		pt.pane = .Second
		pt.size.w = 158 - final_size
		_ = run_frame(&pt, paned_frame)
		pt.size.w = final_size
		settle(&pt, paned_frame)
		testing.expect_value(t, pt.collapsed, final_size == 54)
		testing.expect_value(t, len(pt.window.animations), 0)
		expect_pane(&pt, .Second, {0, 0, 54, 50} if final_size == 54 else {54, 0, 50, 50})
	}
}

@(test)
test_paned_drag_and_animation :: proc(t: ^testing.T) {
	pt: Paned_Test
	paned_test_begin(&pt, t)
	settle(&pt, paned_frame)
	pt.animate_to = 0.1
	paned_wait(&pt, 0)
	expect_pane(&pt, .First, {0, 0, 50, 50})
	testing.expect_value(t, pt.ratio, 0.1)
	paned_wait(&pt, 125 * time.Millisecond)
	expect_pane(&pt, .First, {0, 0, 30, 50})

	// Taking the handle stops it.
	press(&pt, {10 + 32, 40})
	paned_wait(&pt, 0)
	paned_wait(&pt, time.Second)
	expect_near(t, pt.ratio, 0.3)
	expect_pane(&pt, .First, {0, 0, 30, 50})

	// Collapsing ends dragging.
	pt.size.w = 54
	move(&pt, {10 + 40, 40})
	paned_wait(&pt, 0)
	paned_wait(&pt, time.Second)
	release(&pt, {10 + 40, 40})
	settle(&pt, paned_frame)
	expect_near(t, pt.ratio, 0.3)
	testing.expect_value(t, is_captured(&pt), false)
}

@(private = "file")
is_captured :: proc(pt: ^Paned_Test) -> bool {
	for pointer in pt.window.pointers do if pointer.captured_by != 0 do return true
	return false
}

@(test)
test_paned_autofit :: proc(t: ^testing.T) {
	pt: Paned_Test
	paned_test_begin(&pt, t)
	pt.pane_sizes[.First] = {30, 20}
	pt.settings.autofit = dvui.Paned_Autofit{}
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 30, 50})

	// Only on request after that.
	pt.pane_sizes[.First] = {45, 20}
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 30, 50})
	pt.fit = true
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 45, 50})

	limits := [?]dvui.Paned_Autofit{{min_size = 60}, {max_ratio = 0.4}, {min_ratio = 0.7}, {min_size = 1000}}
	expected := [?]f32{0.6, 0.4, 0.7, 1}
	for l, i in limits {
		pt.settings.autofit = l
		pt.ratio = 0.5
		pt.fit = true
		settle(&pt, paned_frame)
		expect_near(t, pt.ratio, expected[i])
	}

	// It waits until paned is not collapsed.
	pt.settings.autofit = nil
	pt.size.w = 54
	paned_wait(&pt, 0)
	paned_wait(&pt, time.Second)
	pt.fit = true
	settle(&pt, paned_frame)
	testing.expect_value(t, pt.ratio, 1)
	pt.size.w = 104
	paned_wait(&pt, 0)
	paned_wait(&pt, time.Second)
	settle(&pt, paned_frame)
	expect_pane(&pt, .First, {0, 0, 45, 50})
}

@(test)
test_paned_own_ratio :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		if dvui.paned({default_ratio = 0.25}, {expand = .Both}) {
			if dvui.paned_first({data_out = &wt.wds[0], padding = dvui.rect_all(3)}) {
				dvui.spacer({expand = .Both, data_out = &wt.wds[2]})
			}
			if dvui.paned_second() {
				// The closest one is used.
				if dvui.paned({vertical = true}, {expand = .Both}) {
					if dvui.paned_second({data_out = &wt.wds[1]}) {
						if wt.hidden do dvui.paned_animate_ratio(1)
					}
				}
			}
		}
	}
	settle(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 49, 100})
	testing.expect_value(t, wt.wds[2].rect, dvui.Rect{0, 0, 43, 94})
	testing.expect_value(t, wt.wds[1].rect_scale.r, dvui.Rect_Physical{53, 52, 147, 48})
	wt.hidden = true
	_ = run_frame(&wt, frame)
	wt.hidden = false
	wt.backend.now += 125 * time.Millisecond
	_ = run_frame(&wt, frame)
	testing.expect_value(t, wt.wds[0].rect, dvui.Rect{0, 0, 49, 100})
	testing.expect_value(t, wt.wds[1].rect_scale.r.h, 24)
}

@(test)
test_paned_handle :: proc(t: ^testing.T) {
	pt: Paned_Test
	paned_test_begin(&pt, t)
	// Panes draw nothing, so everything drawn is the handle.
	handle :: proc(pt: ^Paned_Test) -> (r: dvui.Rect_Physical) {
		low, high := dvui.Point_Physical(max(f32)), dvui.Point_Physical(min(f32))
		for call in pt.backend.draw_calls {
			for v in call.vertices {
				low = {min(low.x, v.pos.x), min(low.y, v.pos.y)}
				high = {max(high.x, v.pos.x), max(high.y, v.pos.y)}
			}
		}
		if low.x > high.x do return
		return {low.x, low.y, high.x - low.x, high.y - low.y}
	}
	settle(&pt, paned_frame)
	testing.expect_value(t, handle(&pt), dvui.Rect_Physical{})
	move(&pt, {62, 40})
	settle(&pt, paned_frame)
	r := handle(&pt)
	// The fade adds a pixel.
	testing.expectf(t, abs(r.x - 60) <= 1 && abs(r.w - 4) <= 2 && abs(r.y - 40) <= 1 && abs(r.h - 10) <= 2, "%v", r)

	pt.settings.handle_show_distance = 20
	settle(&pt, paned_frame)
	testing.expect(t, abs(handle(&pt).h - 10) <= 2)
	move(&pt, {72, 40})
	settle(&pt, paned_frame)
	testing.expect(t, abs(handle(&pt).h - 6) <= 2)
	move(&pt, {90, 40})
	settle(&pt, paned_frame)
	testing.expect_value(t, handle(&pt), dvui.Rect_Physical{})

	// It does not cover the end of the pane even at the edge.
	pt.ratio = 1
	settle(&pt, paned_frame)
	press(&pt, {10 + 99, 40})
	settle(&pt, paned_frame)
	testing.expect(t, !is_captured(&pt))
	release(&pt, {10 + 99, 40})
	press(&pt, {10 + 101, 40})
	settle(&pt, paned_frame)
	testing.expect(t, is_captured(&pt))
	release(&pt, {10 + 101, 40})
	settle(&pt, paned_frame)
}

@(test)
test_paned_errors :: proc(t: ^testing.T) {
	frame :: proc(wt: ^Widget_Test) {
		if dvui.paned({}, {expand = .Both}) {
			if wt.hidden {
				dvui.label("Outside of panes")
			} else {
				if dvui.paned_second() {
					if dvui.paned_first() do wt.text = "shown"
				}
			}
		}
	}
	for hidden in ([?]bool{false, true}) {
		wt: Widget_Test
		widget_test_begin(&wt, t)
		wt.hidden = hidden
		logger := context.logger
		context.logger = count_errors(&wt.count)
		for _ in 0 ..< 3 do _ = run_frame(&wt, frame)
		context.logger = logger
		testing.expect(t, wt.count > 0)
		testing.expect_value(t, wt.text, "")
	}
}

// Random input must not break it.
@(test)
test_paned_random :: proc(t: ^testing.T) {
	for _ in 0 ..< 100 {
		pt: Paned_Test
		paned_test_begin(&pt, t, rand.float32_range(0.5, 2))
		pt.settings.vertical = rand.int_max(2) == 0
		pt.settings.handle_margin = rand.float32_range(0, 5)
		pt.settings.handle_show_distance = rand.float32_range(0, 50)
		pt.settings.autofit = dvui.Paned_Autofit{} if rand.int_max(2) == 0 else nil
		if rand.int_max(2) == 0 do pt.settings.ratio = nil
		if rand.int_max(2) == 0 do pt.settings.pane = nil
		for _ in 0 ..< 100 {
			pos := dvui.Point_Physical{rand.float32_range(0, 200), rand.float32_range(0, 100)}
			switch rand.int_max(10) {
			case 0:
				pt.size = {rand.float32_range(0, 150), rand.float32_range(0, 80)}
			case 1:
				pt.pane = rand.choice_enum(dvui.Pane)
			case 2:
				pt.animate_to = rand.float32_range(0, 1)
			case 3:
				pt.fit = true
			case 4:
				pt.pane_sizes[.First] = {rand.float32_range(0, 100), rand.float32_range(0, 50)}
			case 5, 6:
				press(&pt, pos)
			case 7:
				release(&pt, pos)
			case:
				move(&pt, pos)
			}
			paned_wait(&pt, time.Duration(rand.int_max(200)) * time.Millisecond)
			testing.expect(t, pt.shown != {})
			testing.expect(t, pt.ratio >= 0 && pt.ratio <= 1)
			for pane in pt.shown {
				r := pt.panes[pane].rect
				testing.expect(t, r.w >= 0 && r.h >= 0)
				if !pt.collapsed do testing.expect(t, r.x + r.w <= pt.size.w + 0.01 && r.y + r.h <= pt.size.h + 0.01)
			}
		}
		release(&pt, {})
		// Animations end.
		paned_wait(&pt, 0)
		paned_wait(&pt, time.Second)
		settle(&pt, paned_frame)
	}
}
