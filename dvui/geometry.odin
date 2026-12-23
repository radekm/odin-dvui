package dvui

// Positions and sizes come in three units:
//
// - Logical (Point, Size, Rect) is relative to the parent widget and does not depend on scaling.
// - Natural is the unit of the operating system for its windows. It differs from physical pixels on some high DPI
//   screens.
// - Physical is the unit for rendering and events. It always matches pixels of the output.
//
// Units cannot be mixed by accident because each has its own types. Rect_Scale converts between logical and physical.

Point :: distinct [2]f32
Point_Natural :: distinct Point
Point_Physical :: distinct Point

// P is the point type with the same units.
Size_Generic :: struct($P: typeid) {
	w, h: f32,
}

Size :: Size_Generic(Point)
Size_Natural :: Size_Generic(Point_Natural)
Size_Physical :: Size_Generic(Point_Physical)

// Margins, borders and paddings are also stored in Rect: x is left, y is top, w is right and h is bottom.
// P is the point type with the same units.
Rect_Generic :: struct($P: typeid) {
	x, y, w, h: f32,
}

Rect :: Rect_Generic(Point)
Rect_Natural :: Rect_Generic(Point_Natural)
Rect_Physical :: Rect_Generic(Point_Physical)

@(require_results)
size_all :: proc(v: f32) -> Size {
	return {v, v}
}

@(require_results)
size_min :: proc(a, b: Size_Generic($P)) -> Size_Generic(P) {
	return {min(a.w, b.w), min(a.h, b.h)}
}

@(require_results)
size_max :: proc(a, b: Size_Generic($P)) -> Size_Generic(P) {
	return {max(a.w, b.w), max(a.h, b.h)}
}

@(require_results)
size_pad :: proc(s: Size_Generic($P), padding: Rect_Generic(P)) -> Size_Generic(P) {
	return {s.w + padding.x + padding.w, s.h + padding.y + padding.h}
}

// Opposite of size_pad. The result is never negative.
@(require_results)
size_unpad :: proc(s: Size_Generic($P), padding: Rect_Generic(P)) -> Size_Generic(P) {
	return {max(0, s.w - padding.x - padding.w), max(0, s.h - padding.y - padding.h)}
}

// Multiplies by s and changes units to those of T.
@(require_results)
size_scale :: proc(size: Size_Generic($P), s: f32, $T: typeid/Size_Generic($Q)) -> T {
	return {size.w * s, size.h * s}
}

@(require_results)
rect_all :: proc(v: f32) -> Rect {
	return {v, v, v, v}
}

@(require_results)
rect_from_point_size :: proc(top_left: $P, size: Size_Generic(P)) -> Rect_Generic(P) {
	return {top_left.x, top_left.y, size.w, size.h}
}

@(require_results)
rect_from_points :: proc(top_left, bottom_right: $P) -> Rect_Generic(P) {
	return {top_left.x, top_left.y, bottom_right.x - top_left.x, bottom_right.y - top_left.y}
}

// Moves the rect to {0, 0}.
@(require_results)
rect_just_size :: proc(r: Rect_Generic($P)) -> Rect_Generic(P) {
	return {0, 0, r.w, r.h}
}

@(require_results)
rect_size :: proc(r: Rect_Generic($P)) -> Size_Generic(P) {
	return {r.w, r.h}
}

@(require_results)
rect_top_left :: proc(r: Rect_Generic($P)) -> P {
	return {r.x, r.y}
}

@(require_results)
rect_top_right :: proc(r: Rect_Generic($P)) -> P {
	return {r.x + r.w, r.y}
}

@(require_results)
rect_bottom_left :: proc(r: Rect_Generic($P)) -> P {
	return {r.x, r.y + r.h}
}

@(require_results)
rect_bottom_right :: proc(r: Rect_Generic($P)) -> P {
	return {r.x + r.w, r.y + r.h}
}

@(require_results)
rect_center :: proc(r: Rect_Generic($P)) -> P {
	return {r.x + r.w / 2, r.y + r.h / 2}
}

// Points on all four edges are inside.
@(require_results)
rect_contains :: proc(r: Rect_Generic($P), p: P) -> bool {
	return p.x >= r.x && p.x <= r.x + r.w && p.y >= r.y && p.y <= r.y + r.h
}

@(require_results)
rect_empty :: proc(r: Rect_Generic($P)) -> bool {
	return r.w == 0 || r.h == 0
}

@(require_results)
rect_offset :: proc(r: Rect_Generic($P), offset: P) -> Rect_Generic(P) {
	return {r.x + offset.x, r.y + offset.y, r.w, r.h}
}

// Multiplies by s and changes units to those of T.
@(require_results)
rect_scale :: proc(r: Rect_Generic($P), s: f32, $T: typeid/Rect_Generic($Q)) -> T {
	return {r.x * s, r.y * s, r.w * s, r.h * s}
}

// The result is empty when the rects do not overlap.
@(require_results)
rect_intersect :: proc(a, b: Rect_Generic($P)) -> Rect_Generic(P) {
	x := max(a.x, b.x)
	y := max(a.y, b.y)
	x2 := min(a.x + a.w, b.x + b.w)
	y2 := min(a.y + a.h, b.y + b.h)
	return {x, y, max(0, x2 - x), max(0, y2 - y)}
}

// Smallest rect that contains both a and b, even when one of them is empty.
@(require_results)
rect_union :: proc(a, b: Rect_Generic($P)) -> Rect_Generic(P) {
	x := min(a.x, b.x)
	y := min(a.y, b.y)
	x2 := max(a.x + a.w, b.x + b.w)
	y2 := max(a.y + a.h, b.y + b.h)
	return {x, y, max(0, x2 - x), max(0, y2 - y)}
}

// Moves edges inside. The resulting size is never negative.
@(require_results)
rect_inset :: proc(r: Rect_Generic($P), edges: Rect_Generic(P)) -> Rect_Generic(P) {
	return {r.x + edges.x, r.y + edges.y, max(0, r.w - edges.x - edges.w), max(0, r.h - edges.y - edges.h)}
}

@(require_results)
rect_inset_all :: proc(r: Rect_Generic($P), v: f32) -> Rect_Generic(P) {
	return rect_inset(r, Rect_Generic(P){v, v, v, v})
}

// Moves edges outside.
@(require_results)
rect_outset :: proc(r: Rect_Generic($P), edges: Rect_Generic(P)) -> Rect_Generic(P) {
	return {r.x - edges.x, r.y - edges.y, r.w + edges.x + edges.w, r.h + edges.y + edges.h}
}

@(require_results)
rect_outset_all :: proc(r: Rect_Generic($P), v: f32) -> Rect_Generic(P) {
	return rect_outset(r, Rect_Generic(P){v, v, v, v})
}

// Physical rect r whose content uses logical units. One logical unit is s pixels.
Rect_Scale :: struct {
	r: Rect_Physical,
	s: f32,
}

@(require_results)
rect_to_rect_scale :: proc(rs: Rect_Scale, r: Rect) -> Rect_Scale {
	return {rect_to_physical(rs, r), rs.s}
}

@(require_results)
rect_to_physical :: proc(rs: Rect_Scale, r: Rect) -> Rect_Physical {
	return rect_offset(rect_scale(r, rs.s, Rect_Physical), rect_top_left(rs.r))
}

@(require_results)
rect_from_physical :: proc(rs: Rect_Scale, r: Rect_Physical) -> Rect {
	return rect_scale(rect_offset(r, -rect_top_left(rs.r)), 1 / rs.s, Rect)
}

@(require_results)
point_to_physical :: proc(rs: Rect_Scale, p: Point) -> Point_Physical {
	return Point_Physical(p * rs.s) + rect_top_left(rs.r)
}

@(require_results)
point_from_physical :: proc(rs: Rect_Scale, p: Point_Physical) -> Point {
	return Point((p - rect_top_left(rs.r)) / rs.s)
}
