package dvui

import "base:runtime"
import "core:log"

// Identifies a widget between frames. Zero means no widget.
//
// IDs come from a counter in Window. Two widgets never share one and an ID is never used again
// after its widget disappears.
Id :: distinct u64

// Everything that distinguishes one widget from others. Keys are compared whole, not by their hashes.
Id_Key :: struct {
	parent:       Id,
	file:         string,
	line, column: i32,
	id_extra:     int,
	// Number of previous widgets in the frame with the same values above. It is not zero only when the user
	// forgot to set id_extra.
	occurrence:   int,
}

Id_State :: struct {
	key:             Id_Key,
	used:            bool, // In this frame.
	kept:            bool, // Stored data or animations of the widget or its descendants need the ID.
	widget_count:    int, // Widgets created in this frame. Used only when occurrence in the key is zero.
	min_size:        Maybe(Size), // Nil when the widget was not shown in the previous frame.
	min_size_is_new: bool, // Set in this frame.
	// The widget is there, although its parent is not. Zero means that it is with its parent.
	subwindow:       Id,
	name:            string, // From options. Set only for logging and only during the frame.
}

// IDs of one window.
Ids :: struct {
	by_key: map[Id_Key]Id,
	states: map[Id]Id_State,
	last:   Id,
}

// Returns the ID which the next widget with the same parent, loc and id_extra will get.
//
// It can also be used without making a widget, for example to store data.
@(require_results)
id_get :: proc(id_extra := 0, loc := #caller_location) -> Id {
	id, _ := id_find(id_extra, loc)
	return id
}

@(private)
id_find :: proc(id_extra: int, loc: runtime.Source_Code_Location) -> (id: Id, first: ^Id_State) {
	w := current_window()
	key := Id_Key{w.current_parent.id, loc.file_path, loc.line, loc.column, id_extra, 0}
	id, first = id_find_key(&w.ids, key)
	if first.widget_count == 0 do return
	key.occurrence = first.widget_count
	first_id, last := id, w.ids.last
	id, _ = id_find_key(&w.ids, key)
	if key.occurrence == 1 && w.ids.last != last {
		log.error(
			"More widgets have the same ID, they are highlighted in red. Set id_extra in their options,",
			"for example to the index of the loop",
			location = loc,
		)
	}
	return id, &w.ids.states[first_id]
}

@(private = "file")
id_find_key :: proc(ids: ^Ids, key: Id_Key) -> (id: Id, state: ^Id_State) {
	ok: bool
	if id, ok = ids.by_key[key]; ok {
		state = &ids.states[id]
		state.used = true
		return
	}
	ids.last += 1
	id = ids.last
	ids.by_key[key] = id
	ids.states[id] = {
		key  = key,
		used = true,
	}
	return id, &ids.states[id]
}

// Size of the widget from the previous frame. Nil means that it was not shown in it.
@(require_results)
min_size_get :: proc(id: Id) -> Maybe(Size) {
	return current_window().ids.states[id].min_size
}

// Whether the widget is the other one or its descendant, also when they are in different subwindows.
@(private)
id_is_inside :: proc(id, ancestor: Id) -> bool {
	states := &current_window().ids.states
	for id := id; id != 0; id = states[id].key.parent do if id == ancestor do return true
	return false
}

// Keeps the ID also when it was not used in the previous frame. Call it before ids_reset.
@(private)
ids_keep :: proc(ids: ^Ids, id: Id) {
	// Without its ancestors the widget would get a different ID.
	for id := id; id != 0; {
		state := &ids.states[id]
		if state == nil || state.kept do break
		state.kept = true
		id = state.key.parent
	}
}

// Forgets IDs which were not used in the previous frame, except for the kept ones.
@(private)
ids_reset :: proc(ids: ^Ids) {
	for id, &state in ids.states {
		if !state.used && !state.kept {
			delete_key(&ids.by_key, state.key)
			delete_key(&ids.states, id)
			continue
		}
		if !state.min_size_is_new do state.min_size = nil
		state.used, state.kept, state.min_size_is_new = false, false, false
		state.widget_count = 0
		state.name = ""
	}
}
