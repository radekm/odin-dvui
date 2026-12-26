package dvui

import "base:runtime"
import "core:log"

Pop_Window_Init :: struct {
	title:  string,
	text:   string, // On the right side of the header.
	// The closing button changes it to false. Without it the floating window does not have the button and closing the
	// window of the operating system makes it floating again.
	open:   ^bool,
	// Whether it is a window of the operating system. The application and the user can change it at any time. Without
	// it the window starts as floating.
	popped: ^bool,
	// Position and size of the floating window like in Floating_Window_Init. Changing the size of the window of the
	// operating system does not change it.
	rect:   ^Rect,
}

Pop_Window :: struct {
	// Only one of them is not nil.
	floating: ^Floating_Window,
	os:       ^Os_Window,
}

@(private)
Pop_Window_State :: struct {
	popped: bool,
	rect:   Rect, // Of the floating window while it is not shown.
}

// Floating window which the user can change by a button in its header to a window of the operating system and back:
//
//     if show_tools {
//         if dvui.pop_window({title = "Tools", open = &show_tools}) {
//             dvui.checkbox(&grid, "Show grid")
//         }
//     }
//
// - The window has its header, so do not call window_header.
// - Widgets are new after each change, so they forget for example keyboard focus or how far they are scrolled unless
//   the application stores it.
// - Options are the same as in floating_window. The window of the operating system does not use margin, border, corners
//   and box_shadow.
// - The window of the operating system starts as large as the floating window, or 640x480 when the size is not known.
// - When it cannot be created, the reason is logged and the window is floating.
// - The result is false when children should not be made in this frame.
@(require_results)
@(deferred_in_out = pop_window_end_of_block)
pop_window :: proc(init: Pop_Window_Init, opts: Options = {}, loc := #caller_location) -> (shown: bool) {
	return pop_window_begin(init, opts, loc) != nil
}

@(private)
pop_window_end_of_block :: proc(_: Pop_Window_Init, _: Options, loc: runtime.Source_Code_Location, shown: bool) {
	if !shown do return
	// It must be the first one, because the same code can make a floating window in a window of the operating system.
	for wd := parent_get(); wd != nil; wd = wd.parent {
		if wd.procs != &floating_window_procs || wd.loc != loc do continue
		floating_window_end(container_of(wd, Floating_Window, "wd"))
		return
	}
	w := current_window()
	if w.loc == loc {
		os_window_end(container_of(w, Os_Window, "window"))
	} else {
		log.error("The window was already ended", location = loc)
	}
}

// Like pop_window, but it must be ended by pop_window_end unless the result is nil.
@(require_results)
pop_window_begin :: proc(init: Pop_Window_Init, opts: Options = {}, loc := #caller_location) -> ^Pop_Window {
	w := current_window(loc)
	id := id_get(opts.id_extra, loc)
	state := data_get_ptr_default(id, "_pop_window", Pop_Window_State{})
	popped := init.popped if init.popped != nil else &state.popped
	rect := init.rect if init.rect != nil else &state.rect
	p := new(Pop_Window, frame_allocator())

	if popped^ && w.backend.window_create != nil {
		r := rect^ if rect^ != {} else opts.rect.? or_else {}
		open := true
		os_init := Os_Window_Init {
			title = init.title,
			open  = &open,
			// The size does not include zoom.
			size  = {r.w * w.zoom, r.h * w.zoom},
		}
		os_opts := opts
		os_opts.rect = nil
		os_opts.expand = nil
		os_opts.margin = nil
		os_opts.border = nil
		os_opts.corners = nil
		os_opts.box_shadow = nil
		p.os = os_window_begin(os_init, os_opts, loc)
		failed: bool
		for o in w.os_windows do if o.id == id do failed = o.failed
		if !failed {
			if !open {
				if init.open != nil do init.open^ = false
				else do popped^ = false
			}
			if p.os == nil do return nil
			window_header("", text = init.text, popped = popped)
			return p
		}
		popped^ = false
	}

	p.floating = floating_window_begin({rect = rect}, opts, loc)
	window_header(init.title, init.open, init.text, popped)
	return p
}

pop_window_end :: proc(p: ^Pop_Window) {
	if p.floating != nil do floating_window_end(p.floating)
	else do os_window_end(p.os)
}
