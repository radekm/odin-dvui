package dvui

import "base:runtime"
import "core:strings"
import "core:sync"
import "core:time"

Toast_Init :: struct {
	duration:    Maybe(time.Duration), // How long it is shown. The default is 5 seconds.
	until_click: bool, // It does not disappear by itself.
	// ID of a floating_window in which it is shown, or the ID passed to toasts_show. Zero means the whole window.
	area:        Id,
	// Required outside of a frame and in other threads. Nil means the current window.
	window:      ^Window,
}

@(private)
Toasts :: struct {
	mutex: sync.Mutex, // Only for added.
	added: [dynamic]Toast, // They can come from any thread.
	shown: [dynamic]Toast,
	count: int, // How many were shown since the beginning.
}

@(private)
Toast :: struct {
	init:    Toast_Init,
	message: string,
	number:  int, // Different for each toast.
	end:     time.Duration, // When it starts disappearing. In the same time as Window.frame_time.
	closing: bool,
	drawn:   bool, // In this frame.
	moved:   bool, // The area was not shown, so it is in the whole window.
}

// Shows a message for a while over other widgets. It is called only once and it can be called from any thread:
//
//     if dvui.button("Save") {
//         save()
//         dvui.toast("Saved")
//     }
//
// - The user can close it by a click.
// - More toasts are shown below each other. The same message in the same area is not shown twice, it only starts
//   measuring time again.
// - When its area disappears, it moves to the whole window.
// - The message is copied.
toast :: proc(message: string, init: Toast_Init = {}, loc := #caller_location) {
	w := init.window
	if w == nil do w = current_window(loc)
	t := Toast {
		init    = init,
		message = strings.clone(message, runtime.heap_allocator()),
	}
	if sync.guard(&w.toasts.mutex) do append(&w.toasts.added, t)
	if init.window == nil do refresh()
	else do window_wake(w)
}

// Shows toasts whose area is the given ID, usually of a widget. They are in the middle of the rect, but closer to its
// bottom. It is called automatically for each floating_window and for the whole window, whose ID is in Window.id.
//
//     box := dvui.box_begin()
//     if dvui.button("Copy") do dvui.toast("Copied", {area = box.id})
//     dvui.toasts_show(box.id, dvui.widget_rect_scale(box, .Content).r)
//     dvui.box_end(box)
toasts_show :: proc(area: Id, rect: Rect_Physical) {
	w := current_window()
	toasts := &w.toasts.shown
	is_here :: proc(t: Toast, area: Id, w: ^Window) -> bool {
		return !t.drawn && area == (w.id if t.moved || t.init.area == 0 else t.init.area)
	}
	found := false
	for t in toasts do found ||= is_here(t, area, w)
	if !found do return

	from := Point_Physical{rect.x + rect.w * 0.5, rect.y + rect.h * 0.7}
	f := floating_widget_begin({from = from, raisable = area == w.id}, {name = "Toasts", id_extra = int(area)})
	defer floating_widget_end(f)
	// Windows which were moved to the front should not cover them.
	if area == w.id do subwindow_raise(f.id)
	column := box_begin()
	defer box_end(column)

	for i := 0; i < len(toasts); {
		t := &toasts[i]
		if !is_here(t^, area, w) {
			i += 1
			continue
		}
		t.drawn = true
		if !t.init.until_click && w.frame_time >= t.end do t.closing = true

		a := animate_begin({duration = 500 * time.Millisecond}, {id_extra = t.number, gravity_x = 0.5})
		look := Options {
			name             = "Toast",
			background       = true,
			corners          = corner_rect_all(18), // Half of the height with one line.
			padding          = Rect{16, 8, 16, 8},
			max_size_content = Size{400, UNLIMITED},
		}
		body := box_begin({}, look)
		for &e in events() {
			if !event_match(&e, body) do continue
			ev := e.kind.(Mouse_Event) or_continue
			if ev.action == .Position {
				cursor_set(.Hand)
				continue
			}
			// It does not take keyboard focus, because the user can be writing somewhere.
			e.handled = true
			if ev.action == .Press && button_is_primary(ev.button) do t.closing = true
		}
		tl := text_layout_begin({}, {background = false, padding = Rect{}})
		text_add(t.message)
		text_layout_end(tl)
		box_end(body)
		if t.closing && !a.hidden do animate_hide(a)
		animate_end(a)

		if a.hidden {
			delete(t.message, runtime.heap_allocator())
			ordered_remove(toasts, i)
			refresh()
		} else {
			i += 1
		}
	}
}

// Takes toasts added since the previous frame.
@(private)
toasts_reset :: proc(w: ^Window) {
	toasts := &w.toasts
	for &t in toasts.shown do t.drawn = false
	sync.guard(&toasts.mutex)
	added: for t in toasts.added {
		end := w.frame_time + (t.init.duration.? or_else 5 * time.Second)
		for &other in toasts.shown {
			if other.closing || other.init.area != t.init.area || other.message != t.message do continue
			other.init = t.init
			other.end = end
			delete(t.message, runtime.heap_allocator())
			continue added
		}
		t := t
		toasts.count += 1
		t.number = toasts.count
		t.end = end
		append(&toasts.shown, t)
	}
	clear(&toasts.added)
}

@(private)
toasts_destroy :: proc(toasts: ^Toasts) {
	for t in toasts.added do delete(t.message, runtime.heap_allocator())
	for t in toasts.shown do delete(t.message, runtime.heap_allocator())
	delete(toasts.added)
	delete(toasts.shown)
}
