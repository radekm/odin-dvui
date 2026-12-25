package dvui

// Position in scrolled content. The zero value is the beginning. The application can keep it to know or to change
// the position:
//
//     dvui.scroll_to(&info, 0)        // To the beginning.
//     dvui.scroll_to(&info, max(f64)) // To the end.
//
// Sizes are updated at the end of scroll_area. To show something new at the end of the content, scroll after it.
// Positions in very large content need f64 to stay precise.
Scroll_Info :: struct {
	// Which part of the content is at the top left corner. It can be temporarily outside of the content when the user
	// scrolls by a finger.
	offset:        [2]f64,
	viewport_size: Size, // Size of the visible part.
	virtual_size:  Scroll_Size, // Size of all content.
	velocity:      Point, // After scrolling by a finger.
	// How much the user scrolled in the last frame. It is complete after the end of scroll_area.
	user_scroll:   Point,
}

Scroll_Size :: struct {
	w, h: f64,
}

// Largest offset. It shows the end of the content.
@(require_results)
scroll_max :: proc(info: Scroll_Info, dir := Direction.Vertical) -> f64 {
	switch dir {
	case .Vertical:
		return max(0, info.virtual_size.h - f64(info.viewport_size.h))
	case .Horizontal:
		return max(0, info.virtual_size.w - f64(info.viewport_size.w))
	}
	unreachable()
}

// Returns how far it is scrolled from 0 to 1 and which part of the content is visible.
@(require_results)
scroll_fractions :: proc(info: Scroll_Info, dir := Direction.Vertical) -> (offset, visible: f32) {
	size := f64(info.viewport_size.h if dir == .Vertical else info.viewport_size.w)
	if size == 0 do return 0, 1
	maximum := scroll_max(info, dir)
	start := info.offset[axis_index(dir)]
	// Includes the empty space which is visible outside of the content.
	hidden := maximum + max(0, -start, start - maximum)
	if hidden > 0 do offset = f32(clamp(start / hidden, 0, 1))
	return offset, f32(size / (size + hidden))
}

// Never goes outside of the content, as well as the following procedures.
scroll_to :: proc(info: ^Scroll_Info, offset: f64, dir := Direction.Vertical) {
	info.offset[axis_index(dir)] = clamp(offset, 0, scroll_max(info^, dir))
}

// Positive amount scrolls down or right.
scroll_by :: proc(info: ^Scroll_Info, amount: f64, dir := Direction.Vertical) {
	scroll_to(info, info.offset[axis_index(dir)] + amount, dir)
}

// Fraction 0 is the beginning and 1 is the end.
scroll_to_fraction :: proc(info: ^Scroll_Info, fraction: f32, dir := Direction.Vertical) {
	scroll_to(info, f64(fraction) * scroll_max(info^, dir), dir)
}

// One page is the size of the visible part. Positive count scrolls down or right.
scroll_by_pages :: proc(info: ^Scroll_Info, count: f32, dir := Direction.Vertical) {
	scroll_by(info, f64(count * (info.viewport_size.h if dir == .Vertical else info.viewport_size.w)), dir)
}

// Index into Point.
@(private)
axis_index :: proc(dir: Direction) -> int {
	return 1 if dir == .Vertical else 0
}

// Use it when the user scrolls. Returns how much the offset changed.
@(private)
scroll_by_user :: proc(info: ^Scroll_Info, amount: f64, dir: Direction) -> (moved: f32) {
	axis := axis_index(dir)
	before := info.offset[axis]
	scroll_by(info, amount, dir)
	moved = f32(info.offset[axis] - before)
	info.user_scroll[axis] += moved
	if moved != 0 do refresh()
	return
}
