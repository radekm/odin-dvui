package dvui

import "core:math"
import "core:math/ease"
import "core:strings"
import "core:time"

// Number which changes in time. It belongs to a widget and has a name, as stored data. The window makes frames
// as fast as possible while it changes.
//
// It exists until the first frame in which it is done, including that frame.
Animation :: struct {
	from, to:   f32,
	start, end: time.Duration, // In the same time as frame_time in Window.
	easing:     ease.Ease,
}

// Replaces the animation with the same ID and name. It is never done in the current frame.
animation_start :: proc(
	id: Id,
	name: string,
	duration: time.Duration,
	from: f32 = 0,
	to: f32 = 1,
	easing := ease.Ease.Linear,
	delay: time.Duration = 0,
) {
	w := current_window()
	start := w.frame_time + max(delay, 0)
	animation_set(w, id, name, {from, to, start, start + (1 if w.reduce_motion else max(duration, 1)), easing})
}

@(require_results)
animation_get :: proc(id: Id, name: string) -> (a: Animation, ok: bool) #optional_ok {
	return current_window().animations[{id, name}]
}

// It is outside of the range between from and to for some easings.
@(require_results)
animation_value :: proc(a: Animation) -> f32 {
	now := current_window().frame_time
	if now <= a.start do return a.from
	if now >= a.end do return a.to
	t := f32(f64(now - a.start) / f64(a.end - a.start))
	return math.lerp(a.from, a.to, ease.ease(a.easing, t))
}

@(require_results)
animation_done :: proc(a: Animation) -> bool {
	return current_window().frame_time >= a.end
}

animation_stop :: proc(id: Id, name: string) {
	animations := &current_window().animations
	key, _ := delete_key(animations, Data_Key{id, name})
	delete(key.name, animations.allocator)
}

// Repeats the animation as long as it is called in each frame. Parameters can change between frames.
//
// Returns the current value. Stays at from when the duration is zero or when the window has reduce_motion.
animation_repeat :: proc(
	id: Id,
	name: string,
	duration: time.Duration,
	from: f32 = 0,
	to: f32 = 1,
	easing := ease.Ease.Linear,
) -> f32 {
	w := current_window()
	if duration <= 0 || w.reduce_motion {
		animation_stop(id, name)
		return from
	}
	start := w.frame_time
	// Continue exactly where the previous repetition ended.
	if previous, ok := animation_get(id, name); ok do start -= (w.frame_time - previous.start) % duration
	a := Animation{from, to, start, start + duration, easing}
	animation_set(w, id, name, a)
	return animation_value(a)
}

@(private = "file")
animation_set :: proc(w: ^Window, id: Id, name: string, a: Animation) {
	if previous := &w.animations[{id, name}]; previous != nil {
		previous^ = a
	} else {
		w.animations[{id, strings.clone(name, w.animations.allocator)}] = a
	}
}

// Removes animations which were done in the previous frame and marks IDs of others as kept.
@(private)
animations_reset :: proc(w: ^Window, previous_frame_time: time.Duration) {
	for key, a in w.animations {
		// A widget which returns must not get the timer of the previous one.
		is_lost := key.name == WIDGET_TIMER && !w.ids.states[key.id].used
		if a.end <= previous_frame_time || is_lost {
			delete_key(&w.animations, key)
			delete(key.name, w.animations.allocator)
		} else if key.name != WIDGET_TIMER {
			ids_keep(&w.ids, key.id)
		}
	}
}

// Goes gradually to 1 while on is true and to 0 while it is false. The whole way takes the duration.
//
// It starts at 0, so on can be true also in the first frame. Call it once per frame for each ID and name.
@(require_results)
state_fade :: proc(id: Id, name: string, on: bool, duration: time.Duration) -> f32 {
	Fade :: struct {
		value:   f32,
		running: bool,
	}
	w := current_window()
	target := f32(1 if on else 0)
	fade := data_get_ptr_default(id, name, Fade{})
	if w.reduce_motion || duration <= 0 {
		fade^ = {target, false}
	} else if fade.running {
		step := f32(f64(w.frame_delta) / f64(duration))
		fade.value = min(fade.value + step, 1) if on else max(fade.value - step, 0)
		fade.running = fade.value != target
	} else {
		// Do not make a step yet because the window could wait for a long time before this frame.
		fade.running = fade.value != target
	}
	if fade.running do refresh()
	return fade.value
}

// Fade for colors of a widget which is under the mouse.
@(require_results)
hover_fade :: proc(id: Id, hovered: bool) -> f32 {
	return state_fade(id, "_hover_fade", hovered, current_window().fade_duration)
}

// Each widget can have one timer. It starts a frame when the time is over. An existing timer is replaced.
timer_start :: proc(id: Id, duration: time.Duration) {
	w := current_window()
	end := w.frame_time + max(duration, 1)
	animation_set(w, id, TIMER, {start = end, end = end})
}

// Whether the time is over. It is true only in one frame.
@(require_results)
timer_done :: proc(id: Id) -> bool {
	a, ok := animation_get(id, TIMER)
	return ok && animation_done(a)
}

// Useful for repeated actions:
//
//     if dvui.timer_done_or_none(id) {
//         update()
//         dvui.timer_start(id, time.Second)
//     }
@(require_results)
timer_done_or_none :: proc(id: Id) -> bool {
	a, ok := animation_get(id, TIMER)
	return !ok || animation_done(a)
}

// Returns the remaining time. It is not positive when the timer is done. Nil means that there is no timer.
@(require_results)
timer_get :: proc(id: Id) -> Maybe(time.Duration) {
	a, ok := animation_get(id, TIMER)
	return a.end - current_window().frame_time if ok else nil
}

timer_stop :: proc(id: Id) {
	animation_stop(id, TIMER)
}

@(private = "file")
TIMER :: "_timer"

// Timer for the implementation of a widget. The application can have its own timer with the same ID. This one does not
// keep the ID and it stops when the widget is not shown in some frame.
@(private)
WIDGET_TIMER :: "_widget_timer"

@(private)
widget_timer_start :: proc(id: Id, duration: time.Duration) {
	w := current_window()
	end := w.frame_time + max(duration, 1)
	animation_set(w, id, WIDGET_TIMER, {start = end, end = end})
}
