package dvui

// Position in scrolled content. The zero value is the beginning. The application can keep it to know or to change
// the position:
//
//     dvui.scroll_to(&info, 0)        // To the beginning.
//     dvui.scroll_to(&info, max(f32)) // To the end.
//
// Sizes are updated at the end of scroll_area. To show something new at the end of the content, scroll after it.
Scroll_Info :: struct {
	// Which part of the content is at the top left corner. It can be temporarily outside of the content when the user
	// scrolls by a finger.
	offset:        Point,
	viewport_size: Size, // Size of the visible part.
	virtual_size:  Size, // Size of all content.
	velocity:      Point, // After scrolling by a finger.
	// How much the user scrolled in the last frame. It is complete after the end of scroll_area.
	user_scroll:   Point,
}

// Largest offset. It shows the end of the content.
@(require_results)
scroll_max :: proc(info: Scroll_Info, dir := Direction.Vertical) -> f32 {
	switch dir {
	case .Vertical:
		return max(0, info.virtual_size.h - info.viewport_size.h)
	case .Horizontal:
		return max(0, info.virtual_size.w - info.viewport_size.w)
	}
	unreachable()
}

// Returns how far it is scrolled from 0 to 1 and which part of the content is visible.
@(require_results)
scroll_fractions :: proc(info: Scroll_Info, dir := Direction.Vertical) -> (offset, visible: f32) {
	size := info.viewport_size.h if dir == .Vertical else info.viewport_size.w
	if size == 0 do return 0, 1
	maximum := scroll_max(info, dir)
	start := info.offset[axis_index(dir)]
	// Includes the empty space which is visible outside of the content.
	hidden := maximum + max(0, -start, start - maximum)
	if hidden > 0 do offset = clamp(start / hidden, 0, 1)
	return offset, size / (size + hidden)
}

// Never goes outside of the content, as well as the following procedures.
scroll_to :: proc(info: ^Scroll_Info, offset: f32, dir := Direction.Vertical) {
	info.offset[axis_index(dir)] = clamp(offset, 0, scroll_max(info^, dir))
}

// Positive amount scrolls down or right.
scroll_by :: proc(info: ^Scroll_Info, amount: f32, dir := Direction.Vertical) {
	scroll_to(info, info.offset[axis_index(dir)] + amount, dir)
}

// Fraction 0 is the beginning and 1 is the end.
scroll_to_fraction :: proc(info: ^Scroll_Info, fraction: f32, dir := Direction.Vertical) {
	scroll_to(info, fraction * scroll_max(info^, dir), dir)
}

// One page is the size of the visible part. Positive count scrolls down or right.
scroll_by_pages :: proc(info: ^Scroll_Info, count: f32, dir := Direction.Vertical) {
	scroll_by(info, count * (info.viewport_size.h if dir == .Vertical else info.viewport_size.w), dir)
}

// Index into Point.
@(private)
axis_index :: proc(dir: Direction) -> int {
	return 1 if dir == .Vertical else 0
}

// Use it when the user scrolls. Returns how much the offset changed.
@(private)
scroll_by_user :: proc(info: ^Scroll_Info, amount: f32, dir: Direction) -> (moved: f32) {
	axis := axis_index(dir)
	before := info.offset[axis]
	scroll_by(info, amount, dir)
	moved = info.offset[axis] - before
	info.user_scroll[axis] += moved
	if moved != 0 do refresh()
	return
}
