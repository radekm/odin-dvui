package dvui

Corner_Style :: enum {
	Theme, // Style comes from the theme. When x or y is -1, that size comes from the theme too.
	Square,
	Round, // Radius is x.
	Chamfer, // Cut at 45 degrees. Its size is x.
	Nudge, // Moves the corner by x and y instead of cutting it. Useful for trapezoids and diamonds.
	Angular, // Like Chamfer but with separate x and y.
}

Corner :: struct {
	style: Corner_Style,
	x, y:  f32,
}

Corner_Physical :: distinct Corner

Corner_Rect :: struct {
	tl, tr, br, bl: Corner,
}

Corner_Rect_Physical :: struct {
	tl, tr, br, bl: Corner_Physical,
}

CORNER_DEFAULT :: Corner{.Theme, -1, -1}
CORNER_SQUARE :: Corner{.Square, 0, 0}

CORNER_RECT_DEFAULT :: Corner_Rect{CORNER_DEFAULT, CORNER_DEFAULT, CORNER_DEFAULT, CORNER_DEFAULT}
CORNER_RECT_SQUARE :: Corner_Rect{CORNER_SQUARE, CORNER_SQUARE, CORNER_SQUARE, CORNER_SQUARE}

@(require_results)
corner_rect_all :: proc(size: f32, style := Corner_Style.Theme) -> Corner_Rect {
	c := Corner{style, size, size}
	return {c, c, c, c}
}

// How far the corner reaches into the rect. Useful for padding.
@(require_results)
corner_radius :: proc(c: Corner) -> f32 {
	switch c.style {
	case .Square:
		return 0
	case .Theme, .Round, .Chamfer:
		return max(0, c.x)
	case .Nudge, .Angular:
		return max(c.x, c.y)
	}
	unreachable()
}

// Corner size limited to the size of the rect it belongs to.
@(require_results)
corner_rendering_offset :: proc(c: Corner_Physical, rect_size: Size_Physical) -> Point_Physical {
	switch c.style {
	case .Square:
		return {}
	case .Theme, .Round, .Chamfer:
		return min(c.x, rect_size.w, rect_size.h)
	case .Nudge, .Angular:
		return {min(c.x, rect_size.w), min(c.y, rect_size.h)}
	}
	unreachable()
}

// Replaces values which come from the theme. Widgets do it themselves,
// so it is only needed for corners passed directly to rendering.
@(require_results)
corner_rect_finalize :: proc(corners: Corner_Rect, theme_corner: Corner) -> Corner_Rect {
	corners := corners
	for c in ([?]^Corner{&corners.tl, &corners.tr, &corners.br, &corners.bl}) {
		if c.style != .Theme do continue
		c.style = theme_corner.style
		if c.x == -1 do c.x = theme_corner.x
		if c.y == -1 do c.y = theme_corner.y
	}
	return corners
}

@(require_results)
corner_rect_to_physical :: proc(corners: Corner_Rect, s: f32) -> Corner_Rect_Physical {
	return {
		tl = {corners.tl.style, corners.tl.x * s, corners.tl.y * s},
		tr = {corners.tr.style, corners.tr.x * s, corners.tr.y * s},
		br = {corners.br.style, corners.br.x * s, corners.br.y * s},
		bl = {corners.bl.style, corners.bl.x * s, corners.bl.y * s},
	}
}
