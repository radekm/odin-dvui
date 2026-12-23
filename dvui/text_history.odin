package dvui

import "core:unicode"
import "core:unicode/utf8"

// The oldest steps are forgotten above this number of bytes. The last one is always kept.
@(private)
TEXT_HISTORY_MAX_SIZE :: 1_000_000

// Changes of the text in one text_entry which can be undone.
@(private)
Text_History :: struct {
	steps:  [dynamic]Text_Step,
	done:   int, // Steps after it were undone.
	size:   int, // Bytes used by all steps.
	closed: bool, // The next change must not be joined with the last step.
	text:   [dynamic]u8, // After the last change. When the application changes the text, steps are not valid.
	used:   bool, // In this frame.
}

// Replaces removed by inserted.
@(private)
Text_Step :: struct {
	kind:              Text_Step_Kind,
	pos:               int,
	removed, inserted: [dynamic]u8,
	selection:         Text_Selection, // Before the change.
}

// Only following changes of the same kind can be joined.
@(private)
Text_Step_Kind :: enum {
	Other, // Never joined.
	Typing,
	Delete_Left, // One character before the cursor.
	Delete_Right,
}

@(private)
text_history_add :: proc(
	h: ^Text_History,
	kind: Text_Step_Kind,
	pos: int,
	removed, inserted: string,
	selection: Text_Selection,
) {
	allocator := h.steps.allocator
	for len(h.steps) > h.done do text_history_remove(h, len(h.steps) - 1)
	defer {
		h.closed = false
		for h.size > TEXT_HISTORY_MAX_SIZE && len(h.steps) > 1 do text_history_remove(h, 0)
		h.done = len(h.steps)
	}

	if h.done > 0 && !h.closed && h.steps[h.done - 1].kind == kind {
		last := &h.steps[h.done - 1]
		joined := false
		switch kind {
		case .Other:
		case .Typing:
			// Each word is one step together with spaces after it.
			previous, _ := utf8.decode_last_rune(last.inserted[:])
			first, _ := utf8.decode_rune(inserted)
			new_word := len(last.inserted) > 0 && unicode.is_space(previous) && !unicode.is_space(first)
			joined = removed == "" && pos == last.pos + len(last.inserted) && !new_word && first != '\n'
			if joined do append(&last.inserted, inserted)
		case .Delete_Left:
			joined = pos + len(removed) == last.pos
			if joined {
				inject_at(&last.removed, 0, removed)
				last.pos = pos
			}
		case .Delete_Right:
			joined = pos == last.pos
			if joined do append(&last.removed, removed)
		}
		if joined {
			h.size += len(removed) + len(inserted)
			return
		}
	}

	step := Text_Step {
		kind      = kind,
		pos       = pos,
		removed   = make([dynamic]u8, 0, len(removed), allocator),
		inserted  = make([dynamic]u8, 0, len(inserted), allocator),
		selection = selection,
	}
	append(&step.removed, removed)
	append(&step.inserted, inserted)
	append(&h.steps, step)
	h.size += size_of(Text_Step) + len(removed) + len(inserted)
}

// Finds the history of a text_entry or makes an empty one.
@(private)
text_history_of :: proc(id: Id) -> ^Text_History {
	w := current_window()
	h := w.text_histories[id]
	if h == nil {
		allocator := w.text_histories.allocator
		h = new(Text_History, allocator)
		h.steps = make([dynamic]Text_Step, allocator)
		h.text = make([dynamic]u8, allocator)
		w.text_histories[id] = h
	}
	h.used = true
	return h
}

@(private)
text_history_clear :: proc(h: ^Text_History) {
	for len(h.steps) > 0 do text_history_remove(h, len(h.steps) - 1)
	h.done = 0
}

@(private = "file")
text_history_remove :: proc(h: ^Text_History, index: int) {
	step := h.steps[index]
	h.size -= size_of(Text_Step) + len(step.removed) + len(step.inserted)
	delete(step.removed)
	delete(step.inserted)
	ordered_remove(&h.steps, index)
}

// Forgets histories of widgets which were not shown in the previous frame.
@(private)
text_histories_reset :: proc(w: ^Window) {
	for id, h in w.text_histories {
		if h.used {
			h.used = false
			continue
		}
		text_history_free(h)
		delete_key(&w.text_histories, id)
	}
}

@(private)
text_history_free :: proc(h: ^Text_History) {
	allocator := h.steps.allocator
	text_history_clear(h)
	delete(h.steps)
	delete(h.text)
	free(h, allocator)
}
