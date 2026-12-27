package tests

import "base:runtime"
import "core:mem"
import "core:mem/virtual"
@(require) import "core:sync"

// Allocator which finds using of freed memory and of memory after the end of an allocation. The test then ends with
// Segmentation_Fault. It returns context.allocator when tests run without AddressSanitizer.
//
// The sanitizer itself is not enough. Tests get memory from an allocator which it does not know, and it does not check
// comparing of strings.
guarded_allocator :: proc() -> runtime.Allocator {
	return {guarded_allocator_proc, nil} when .Address in ODIN_SANITIZER_FLAGS else context.allocator
}

// Each allocation has its own pages. The first one contains only Guarded_Header and the last one is inaccessible.
@(private = "file")
guarded_allocator_proc :: proc(
	_: rawptr,
	mode: runtime.Allocator_Mode,
	size, alignment: int,
	old_memory: rawptr,
	old_size: int,
	_ := #caller_location,
) -> (
	memory: []byte,
	err: runtime.Allocator_Error,
) {
	Header :: struct {
		pages: []byte,
	}
	@(static) mutex: sync.Mutex
	// Freed pages stay inaccessible for some time, so new allocations do not get them.
	@(static) freed: [4096][]byte
	@(static) next: int

	if mode == .Query_Features || mode == .Query_Info || mode == .Free_All do return nil, .Mode_Not_Implemented
	if mode != .Free && size > 0 {
		assert(alignment <= mem.PAGE_SIZE)
		// The end of the allocation is as close to the inaccessible page as the alignment allows.
		aligned_size := mem.align_forward_int(size, alignment)
		used := mem.PAGE_SIZE + mem.align_forward_int(aligned_size, mem.PAGE_SIZE)
		pages := virtual.reserve(uint(used + mem.PAGE_SIZE)) or_return
		virtual.commit(raw_data(pages), uint(used)) or_return
		(^Header)(raw_data(pages)).pages = pages
		memory = pages[used - aligned_size:][:size]
	}
	if old_memory != nil && (mode == .Free || mode == .Resize || mode == .Resize_Non_Zeroed) {
		// Growing always moves the memory, so using of the old one is found too.
		copy(memory, ([^]byte)(old_memory)[:old_size])
		start := mem.align_backward_uintptr(uintptr(old_memory), uintptr(mem.PAGE_SIZE)) - uintptr(mem.PAGE_SIZE)
		pages := (^Header)(start).pages
		virtual.protect(raw_data(pages), len(pages), {})
		virtual.decommit(raw_data(pages), len(pages))
		sync.guard(&mutex)
		if freed[next] != nil do virtual.release(raw_data(freed[next]), len(freed[next]))
		freed[next] = pages
		next = (next + 1) % len(freed)
	}
	return
}
