package tests

import "../dvui"
import "core:testing"
import "core:time"

MS :: time.Millisecond

// Returns the result of window_end.
run_frame_at :: proc(
	wt: ^Widget_Test,
	now: time.Duration,
	frame: proc(wt: ^Widget_Test),
) -> (
	wait: Maybe(time.Duration),
) {
	wt.backend.now = now
	assert(dvui.window_begin(&wt.window))
	frame(wt)
	return dvui.window_end(&wt.window)
}

Animation_Test :: struct {
	using wt: Widget_Test,
	id:       dvui.Id,
	a:        dvui.Animation,
	value:    f32,
	exists:   bool,
	done:     bool,
	start:    proc(id: dvui.Id), // Called once.
}

animation_frame :: proc(wt: ^Widget_Test) {
	at := (^Animation_Test)(wt)
	at.id = dvui.id_get()
	if at.start != nil do at.start(at.id)
	at.start = nil
	at.a, at.exists = dvui.animation_get(at.id, "x")
	at.value = dvui.animation_value(at.a)
	at.done = dvui.animation_done(at.a)
}

@(test)
test_animation :: proc(t: ^testing.T) {
	at: Animation_Test
	widget_test_begin(&at, t)
	at.start = proc(id: dvui.Id) {
		dvui.animation_start(id, "x", 100 * MS, 10, 20, .Quadratic_In, delay = 50 * MS)
	}
	// Waits only until the animation starts.
	testing.expect_value(t, run_frame_at(&at, 1000 * MS, animation_frame), 50 * MS)
	testing.expect_value(t, at.value, 10)
	testing.expect_value(t, run_frame_at(&at, 1020 * MS, animation_frame), 30 * MS)
	testing.expect_value(t, at.value, 10)
	testing.expect_value(t, run_frame_at(&at, 1050 * MS, animation_frame), 0)
	testing.expect_value(t, at.value, 10)
	testing.expect_value(t, run_frame_at(&at, 1100 * MS, animation_frame), 0)
	testing.expect_value(t, at.value, 12.5)
	testing.expect(t, at.exists && !at.done)
	testing.expect_value(t, run_frame_at(&at, 1180 * MS, animation_frame), nil)
	testing.expect_value(t, at.value, 20)
	testing.expect(t, at.exists && at.done)
	testing.expect_value(t, run_frame_at(&at, 1190 * MS, animation_frame), nil)
	testing.expect(t, !at.exists)
	testing.expect_value(t, len(at.window.animations), 0)

	// Without a duration it is done in the next frame, even when the clock does not move.
	for reduce_motion in ([?]bool{false, true}) {
		at.window.reduce_motion = reduce_motion
		at.start = proc(id: dvui.Id) {
			duration := time.Hour if dvui.current_window().reduce_motion else 0
			dvui.animation_start(id, "x", duration)
		}
		testing.expect(t, run_frame_at(&at, 1190 * MS, animation_frame) != nil)
		testing.expect(t, at.exists && !at.done)
		testing.expect_value(t, run_frame_at(&at, 1190 * MS, animation_frame), nil)
		testing.expect(t, at.exists && at.done)
	}

	at.start = proc(id: dvui.Id) {
		dvui.animation_start(id, "x", 100 * MS)
		dvui.animation_stop(id, "x")
		dvui.animation_stop(id, "missing")
	}
	testing.expect_value(t, run_frame_at(&at, 1200 * MS, animation_frame), nil)
	testing.expect(t, !at.exists)
}

@(test)
test_animation_keeps_id :: proc(t: ^testing.T) {
	at: Animation_Test
	widget_test_begin(&at, t)
	at.start = proc(id: dvui.Id) {dvui.animation_start(id, "x", 100 * MS)}
	run_frame_at(&at, 0, animation_frame)
	id := at.id
	nothing :: proc(_: ^Widget_Test) {}
	run_frame_at(&at, 40 * MS, nothing)
	run_frame_at(&at, 50 * MS, nothing)
	run_frame_at(&at, 60 * MS, animation_frame)
	testing.expect_value(t, at.id, id)
	expect_near(t, at.value, 0.6)
	run_frame_at(&at, 100 * MS, nothing)
	run_frame_at(&at, 110 * MS, nothing)
	run_frame_at(&at, 120 * MS, animation_frame)
	testing.expect(t, at.id != id && !at.exists)
}

@(test)
test_animation_repeat :: proc(t: ^testing.T) {
	at: Animation_Test
	widget_test_begin(&at, t)
	frame :: proc(wt: ^Widget_Test) {
		at := (^Animation_Test)(wt)
		at.value = dvui.animation_repeat(dvui.id_get(), "x", time.Duration(at.count) * MS, 1, 2)
	}
	at.count = 100
	testing.expect_value(t, run_frame_at(&at, 1000 * MS, frame), 0)
	testing.expect_value(t, at.value, 1)
	run_frame_at(&at, 1050 * MS, frame)
	expect_near(t, at.value, 1.5)
	// Frames are missed, but the position in the repetition is right.
	testing.expect_value(t, run_frame_at(&at, 1420 * MS, frame), 0)
	expect_near(t, at.value, 1.2)
	at.count = 200
	run_frame_at(&at, 1500 * MS, frame)
	expect_near(t, at.value, 1.5)

	at.window.reduce_motion = true
	testing.expect_value(t, run_frame_at(&at, 1510 * MS, frame), nil)
	testing.expect_value(t, at.value, 1)
	at.window.reduce_motion = false
	run_frame_at(&at, 1520 * MS, frame)
	at.count = 0
	testing.expect_value(t, run_frame_at(&at, 1530 * MS, frame), nil)
	testing.expect_value(t, at.value, 1)
}

@(test)
test_timer :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {
		id := dvui.id_get()
		left, exists := dvui.timer_get(id).?
		testing.expect_value(wt.t, dvui.timer_done(id), exists && left <= 0)
		if dvui.timer_done_or_none(id) {
			wt.count += 1
			dvui.timer_start(id, 100 * MS)
		}
		if wt.hidden do dvui.timer_stop(id)
	}
	testing.expect_value(t, run_frame_at(&wt, 1000 * MS, frame), 100 * MS)
	testing.expect_value(t, wt.count, 1)
	testing.expect_value(t, run_frame_at(&wt, 1030 * MS, frame), 70 * MS)
	testing.expect_value(t, wt.count, 1)
	testing.expect_value(t, run_frame_at(&wt, 1100 * MS, frame), 100 * MS)
	testing.expect_value(t, wt.count, 2)

	// Making the frame takes some time too.
	slow_frame :: proc(wt: ^Widget_Test) {
		frame(wt)
		wt.backend.now += 25 * MS
	}
	testing.expect_value(t, run_frame_at(&wt, 1110 * MS, slow_frame), 65 * MS)
	testing.expect_value(t, run_frame_at(&wt, 1190 * MS, slow_frame), 0)

	wt.hidden = true
	testing.expect_value(t, run_frame_at(&wt, 1195 * MS, frame), nil)
}

@(test)
test_fade :: proc(t: ^testing.T) {
	at: Animation_Test
	widget_test_begin(&at, t)
	at.window.fade_duration = 100 * MS
	frame :: proc(wt: ^Widget_Test) {
		at := (^Animation_Test)(wt)
		at.value = dvui.hover_fade(dvui.id_get(), !at.hidden)
	}
	Step :: struct {
		now:       time.Duration,
		hidden:    bool,
		value:     f32,
		refreshes: bool,
	}
	steps := [?]Step {
		{1000, false, 0, true},
		{1030, false, 0.3, true},
		{1200, false, 1, false},
		// Waiting before the change does not count.
		{5000, true, 1, true},
		{5060, true, 0.4, true},
		{5080, false, 0.6, true},
		{5130, false, 1, false},
	}
	for step in steps {
		at.hidden = step.hidden
		wait := run_frame_at(&at, step.now * MS, frame)
		expect_near(t, at.value, step.value)
		testing.expect_value(t, wait != nil, step.refreshes)
	}
	at.hidden = true
	at.window.reduce_motion = true
	testing.expect_value(t, run_frame_at(&at, 5140 * MS, frame), nil)
	testing.expect_value(t, at.value, 0)
}

@(test)
test_animate :: proc(t: ^testing.T) {
	Animate_Test :: struct {
		using wt:   Widget_Test,
		kind:       dvui.Animate_Kind,
		opts:       dvui.Options,
		show, hide: bool,
		was_hidden: bool,
		alpha:      f32,
	}
	frame :: proc(wt: ^Widget_Test) {
		at := (^Animate_Test)(wt)
		opts := dvui.options_override(at.opts, {data_out = &at.wds[0]})
		a := dvui.animate_begin({kind = at.kind, duration = 100 * MS}, opts)
		at.alpha = dvui.current_window().alpha
		dvui.spacer({min_size_content = dvui.Size{40, 20}})
		dvui.spacer({min_size_content = dvui.Size{50, 20}})
		if at.show do dvui.animate_show(a)
		if at.hide do dvui.animate_hide(a)
		at.show, at.hide = false, false
		dvui.animate_end(a)
		at.was_hidden = a.hidden
		at.wds[1] = a.wd
		testing.expect_value(at.t, dvui.current_window().alpha, 1)
	}

	for kind in dvui.Animate_Kind {
		at := Animate_Test {
			kind = kind,
		}
		widget_test_begin(&at, t)
		check :: proc(at: ^Animate_Test, value: f32, loc := #caller_location) {
			size := dvui.Size{50, 40}
			alpha: f32 = 1
			switch at.kind {
			case .Alpha:
				alpha = value
			case .Vertical:
				size.h *= value
			case .Horizontal:
				size.w *= value
			case .None:
			}
			expect_near(at.t, at.wds[1].min_size.w, size.w, loc = loc)
			expect_near(at.t, at.wds[1].min_size.h, size.h, loc = loc)
			expect_near(at.t, at.alpha, alpha, loc = loc)
			testing.expect(at.t, !at.was_hidden, loc = loc)
		}

		run_frame_at(&at, 0, frame)
		check(&at, 0)
		at.show = kind != .None // It is already running.
		run_frame_at(&at, 50 * MS, frame)
		check(&at, 0.5)
		run_frame_at(&at, 100 * MS, frame)
		check(&at, 1)
		run_frame_at(&at, 110 * MS, frame)
		testing.expect_value(t, run_frame_at(&at, 120 * MS, frame), nil)
		check(&at, 1)

		at.hide = true
		run_frame_at(&at, 200 * MS, frame)
		run_frame_at(&at, 250 * MS, frame)
		check(&at, 0.5)
		// Changing the direction continues from the current value.
		at.show = true
		run_frame_at(&at, 260 * MS, frame)
		check(&at, 0.4)
		run_frame_at(&at, 310 * MS, frame)
		check(&at, 0.7)
		// Hiding can be requested in every frame.
		for now := time.Duration(320); now < 420; now += 10 {
			at.hide = true
			run_frame_at(&at, now * MS, frame)
			testing.expect(t, !at.was_hidden)
		}
		run_frame_at(&at, 420 * MS, frame)
		testing.expect(t, at.was_hidden)
	}

	// Expanded widget at the bottom.
	at := Animate_Test {
		kind = .Vertical,
		opts = {expand = .Both, gravity_y = 1},
	}
	widget_test_begin(&at, t)
	run_frame_at(&at, 0, frame)
	run_frame_at(&at, 50 * MS, frame)
	testing.expect_value(t, at.wds[0].rect, dvui.Rect{0, 50, 200, 50})
	run_frame_at(&at, 100 * MS, frame)
	testing.expect_value(t, at.wds[0].rect, dvui.Rect{0, 0, 200, 100})
}

@(test)
test_animate_block :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	run_frame_at(&wt, 0, proc(wt: ^Widget_Test) {
		if dvui.animate({easing = .Cubic_Out}) {
			dvui.label("A")
			testing.expect_value(wt.t, dvui.parent_get().options.name, "Animate")
		}
		testing.expect(wt.t, dvui.parent_get() == &wt.window.wd)
		testing.expect_value(wt.t, dvui.current_window().alpha, 1)
	})
}

@(test)
test_spinner :: proc(t: ^testing.T) {
	wt: Widget_Test
	widget_test_begin(&wt, t)
	frame :: proc(wt: ^Widget_Test) {dvui.spinner(opts = {data_out = &wt.wds[0]})}
	run_frame_at(&wt, 0, frame)
	testing.expect_value(t, run_frame_at(&wt, 1500 * MS, frame), 0)
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
	wt.window.reduce_motion = true
	testing.expect_value(t, run_frame_at(&wt, 1510 * MS, frame), nil)
	testing.expect_value(t, len(wt.backend.draw_calls), 1)
}
