package dvui

@(require) import "base:sanitizer"
@(require) import "core:mem"
import "core:mem/virtual"
@(require) import "core:sync"

// Frees memory which is valid only during one frame.
//
// AddressSanitizer does not know about memory in arenas. When it is used, the memory stays inaccessible for some time
// instead, so the program ends when something uses it after the frame.
@(private)
frame_memory_free :: proc(arena: ^virtual.Arena) {
	when .Address not_in ODIN_SANITIZER_FLAGS {
		virtual.arena_free_all(arena)
	} else {
		@(static) mutex: sync.Mutex
		@(static) freed: [64]virtual.Arena
		@(static) next: int
		page_size := uintptr(mem.PAGE_SIZE)

		for block := arena.curr_block; block != nil; block = block.prev {
			sanitizer.address_poison(rawptr(block.base), block.used)
			// Comparing of strings is not checked by the sanitizer, so also protect whole pages.
			start := mem.align_forward_uintptr(uintptr(block.base), page_size)
			end := mem.align_backward_uintptr(uintptr(block.base) + uintptr(block.used), page_size)
			if start < end do virtual.protect(rawptr(start), uint(end - start), {})
		}
		sync.guard(&mutex)
		oldest := &freed[next]
		for block := oldest.curr_block; block != nil; block = block.prev {
			sanitizer.address_unpoison(rawptr(block.base), block.used)
		}
		virtual.arena_destroy(oldest)
		oldest^ = arena^
		arena^ = {}
		next = (next + 1) % len(freed)
	}
}
