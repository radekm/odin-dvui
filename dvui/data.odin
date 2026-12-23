package dvui

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:mem"
import "core:strings"

// Values which are stored between frames. They belong to a widget and have a name.
//
// A value is freed when nobody reads or writes it for a whole frame, see data_retain to prevent it. Memory owned by
// the value is not freed. Names starting with an underscore are reserved for this library.
Data :: struct {
	values:    map[Data_Key]Data_Value,
	// Replaced and removed values. They are freed at the beginning of the next frame because of existing pointers.
	trash:     [dynamic][]u8,
	allocator: runtime.Allocator,
}

Data_Key :: struct {
	id:   Id,
	name: string,
}

Data_Value :: struct {
	type:     typeid,
	bytes:    []u8,
	used:     bool, // In this frame.
	retained: bool,
}

// Type of values stored by data_set_slice. A slice stored by data_set has a different one.
@(private = "file")
Data_Slice :: struct($T: typeid) {}

data_set :: proc(id: Id, name: string, value: $T, loc := #caller_location) {
	bytes, _ := data_make(id, name, T, size_of(T), align_of(T), loc)
	(^T)(raw_data(bytes))^ = value
}

// Use or_else to get a default value.
@(require_results)
data_get :: proc(id: Id, name: string, $T: typeid, loc := #caller_location) -> (value: T, ok: bool) #optional_ok {
	bytes := data_find(id, name, T, loc) or_return
	return (^T)(raw_data(bytes))^, true
}

// Returns nil when the value does not exist. The pointer is valid until the end of the frame.
@(require_results)
data_get_ptr :: proc(id: Id, name: string, $T: typeid, loc := #caller_location) -> ^T {
	bytes, ok := data_find(id, name, T, loc)
	return (^T)(raw_data(bytes)) if ok else nil
}

// Stores the default when the value does not exist. The pointer is valid until the end of the frame.
@(require_results)
data_get_ptr_default :: proc(id: Id, name: string, default: $T, loc := #caller_location) -> ^T {
	bytes, existed := data_make(id, name, T, size_of(T), align_of(T), loc)
	ptr := (^T)(raw_data(bytes))
	if !existed do ptr^ = default
	return ptr
}

// Stores a copy of all elements. Read them by data_get_slice.
data_set_slice :: proc(id: Id, name: string, values: []$T, loc := #caller_location) {
	bytes, _ := data_make(id, name, Data_Slice(T), len(values) * size_of(T), align_of(T), loc)
	// The source can be the stored slice.
	copy(([^]T)(raw_data(bytes))[:len(values)], values)
}

// The slice is valid until the end of the frame.
@(require_results)
data_get_slice :: proc(
	id: Id,
	name: string,
	$T: typeid,
	loc := #caller_location,
) -> (
	values: []T,
	ok: bool,
) #optional_ok {
	bytes := data_find(id, name, Data_Slice(T), loc) or_return
	return ([^]T)(raw_data(bytes))[:len(bytes) / size_of(T)], true
}

data_remove :: proc(id: Id, name: string) {
	data := &current_window().data
	key, value := delete_key(&data.values, Data_Key{id, name})
	if value.type == nil do return
	delete(key.name, data.allocator)
	append(&data.trash, value.bytes)
}

// Keeps an existing value even when it is not used. Its widget keeps its ID, so it finds the value again after
// it was hidden. The value must be removed by data_remove or released with retain = false.
data_retain :: proc(id: Id, name: string, retain := true, loc := #caller_location) {
	value := &current_window().data.values[{id, name}]
	if value == nil {
		log.errorf("Cannot retain %q because it is not stored", name, location = loc)
		return
	}
	value.retained = retain
	value.used = true
}

@(private = "file")
data_find :: proc(id: Id, name: string, type: typeid, loc: runtime.Source_Code_Location) -> (bytes: []u8, ok: bool) {
	value := &current_window().data.values[{id, name}]
	if value == nil do return
	if value.type != type do fmt.panicf("%q is stored as %v, not %v", name, value.type, type, loc = loc)
	value.used = true
	return value.bytes, true
}

// When the size is different, content of the returned memory is zero.
@(private = "file")
data_make :: proc(
	id: Id,
	name: string,
	type: typeid,
	size, alignment: int,
	loc: runtime.Source_Code_Location,
) -> (
	bytes: []u8,
	existed: bool,
) {
	data := &current_window().data
	bytes, existed = data_find(id, name, type, loc)
	if existed && len(bytes) == size do return
	new_bytes, err := mem.alloc_bytes(size, alignment, data.allocator)
	if err != nil do fmt.panicf("Cannot store %q: %v", name, err, loc = loc)
	if existed {
		append(&data.trash, bytes)
		value := &data.values[{id, name}]
		value.bytes = new_bytes
	} else {
		data.values[{id, strings.clone(name, data.allocator)}] = {
			type  = type,
			bytes = new_bytes,
			used  = true,
		}
	}
	return new_bytes, existed
}

// Frees values which were not used in the previous frame and marks IDs of others as kept.
@(private)
data_reset :: proc(data: ^Data, ids: ^Ids) {
	for bytes in data.trash do mem.free_bytes(bytes, data.allocator)
	clear(&data.trash)
	for key, &value in data.values {
		if !value.used && !value.retained {
			mem.free_bytes(value.bytes, data.allocator)
			delete_key(&data.values, key)
			delete(key.name, data.allocator)
			continue
		}
		value.used = false
		ids_keep(ids, key.id)
	}
}

@(private)
data_destroy :: proc(data: ^Data) {
	for bytes in data.trash do mem.free_bytes(bytes, data.allocator)
	delete(data.trash)
	for key, value in data.values {
		mem.free_bytes(value.bytes, data.allocator)
		delete(key.name, data.allocator)
	}
	delete(data.values)
}
