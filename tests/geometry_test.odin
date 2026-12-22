package tests

import "../dvui"
import "core:testing"

@(test)
test_rect_edges :: proc(t: ^testing.T) {
	r := dvui.Rect{50, 50, 150, 150}
	testing.expect_value(t, dvui.rect_inset(r, {50, 50, 25, 25}), dvui.Rect{100, 100, 75, 75})
	testing.expect_value(t, dvui.rect_inset_all(r, 50), dvui.Rect{100, 100, 50, 50})
	testing.expect_value(t, dvui.rect_inset_all(r, 100), dvui.Rect{150, 150, 0, 0})

	r = {100, 100, 50, 50}
	testing.expect_value(t, dvui.rect_outset(r, {50, 50, 25, 25}), dvui.Rect{50, 50, 125, 125})
	testing.expect_value(t, dvui.rect_outset_all(r, 50), dvui.Rect{50, 50, 150, 150})
}

@(test)
test_rect_intersect_and_union :: proc(t: ^testing.T) {
	a := dvui.Rect{50, 50, 100, 100}
	b := dvui.Rect{100, 100, 100, 100}
	testing.expect_value(t, dvui.rect_intersect(a, b), dvui.Rect{100, 100, 50, 50})
	testing.expect_value(t, dvui.rect_union(a, b), dvui.Rect{50, 50, 150, 150})
	testing.expect(t, dvui.rect_empty(dvui.rect_intersect(a, dvui.Rect{300, 300, 10, 10})))
}

@(test)
test_rect_points :: proc(t: ^testing.T) {
	r := dvui.Rect_Physical{10, 20, 30, 40}
	testing.expect_value(t, dvui.rect_top_left(r), dvui.Point_Physical{10, 20})
	testing.expect_value(t, dvui.rect_top_right(r), dvui.Point_Physical{40, 20})
	testing.expect_value(t, dvui.rect_bottom_left(r), dvui.Point_Physical{10, 60})
	testing.expect_value(t, dvui.rect_bottom_right(r), dvui.Point_Physical{40, 60})
	testing.expect_value(t, dvui.rect_center(r), dvui.Point_Physical{25, 40})

	testing.expect_value(t, dvui.rect_from_points(dvui.rect_top_left(r), dvui.rect_bottom_right(r)), r)
	testing.expect_value(t, dvui.rect_from_point_size(dvui.rect_top_left(r), dvui.rect_size(r)), r)
	testing.expect_value(t, dvui.rect_just_size(r), dvui.Rect_Physical{0, 0, 30, 40})
	testing.expect_value(t, dvui.rect_offset(r, {1, -2}), dvui.Rect_Physical{11, 18, 30, 40})

	testing.expect(t, dvui.rect_contains(r, dvui.rect_top_left(r)))
	testing.expect(t, dvui.rect_contains(r, dvui.rect_bottom_right(r)))
	testing.expect(t, !dvui.rect_contains(r, dvui.Point_Physical{41, 30}))
	testing.expect(t, !dvui.rect_contains(r, dvui.Point_Physical{20, 19}))
}

@(test)
test_size :: proc(t: ^testing.T) {
	padding := dvui.Rect{1, 2, 3, 4}
	testing.expect_value(t, dvui.size_pad(dvui.Size{10, 20}, padding), dvui.Size{14, 26})
	testing.expect_value(t, dvui.size_unpad(dvui.Size{14, 26}, padding), dvui.Size{10, 20})
	testing.expect_value(t, dvui.size_unpad(dvui.size_all(2), padding), dvui.Size{})
	testing.expect_value(t, dvui.size_min(dvui.Size{1, 5}, dvui.Size{2, 3}), dvui.Size{1, 3})
	testing.expect_value(t, dvui.size_max(dvui.Size{1, 5}, dvui.Size{2, 3}), dvui.Size{2, 5})
	testing.expect_value(t, dvui.size_scale(dvui.Size{1, 5}, 2, dvui.Size_Natural), dvui.Size_Natural{2, 10})
}

@(test)
test_rect_scale :: proc(t: ^testing.T) {
	natural := dvui.rect_scale(dvui.rect_all(50), 0.5, dvui.Rect_Natural)
	testing.expect_value(t, natural, dvui.Rect_Natural{25, 25, 25, 25})

	rs := dvui.Rect_Scale{{100, 200, 300, 400}, 2}
	r := dvui.Rect{10, 20, 30, 40}
	physical := dvui.Rect_Physical{120, 240, 60, 80}
	testing.expect_value(t, dvui.rect_to_physical(rs, r), physical)
	testing.expect_value(t, dvui.rect_from_physical(rs, physical), r)
	testing.expect_value(t, dvui.rect_to_rect_scale(rs, r), dvui.Rect_Scale{physical, 2})
	testing.expect_value(t, dvui.point_to_physical(rs, {10, 20}), dvui.Point_Physical{120, 240})
	testing.expect_value(t, dvui.point_from_physical(rs, {120, 240}), dvui.Point{10, 20})
}

@(test)
test_corners :: proc(t: ^testing.T) {
	theme_corner := dvui.Corner{.Angular, 16, 8}
	testing.expect_value(
		t,
		dvui.corner_rect_finalize(
			{tl = dvui.CORNER_DEFAULT, tr = dvui.CORNER_SQUARE, br = {.Theme, 4, -1}, bl = {.Round, 5, 5}},
			theme_corner,
		),
		dvui.Corner_Rect{tl = theme_corner, tr = dvui.CORNER_SQUARE, br = {.Angular, 4, 8}, bl = {.Round, 5, 5}},
	)

	physical := dvui.corner_rect_to_physical(dvui.corner_rect_all(10, .Chamfer), 15)
	testing.expect_value(t, physical.tl, dvui.Corner_Physical{.Chamfer, 150, 150})
	testing.expect_value(t, physical.bl, dvui.Corner_Physical{.Chamfer, 150, 150})

	testing.expect_value(t, dvui.corner_radius(dvui.CORNER_DEFAULT), 0)
	testing.expect_value(t, dvui.corner_radius({.Square, 3, 3}), 0)
	testing.expect_value(t, dvui.corner_radius({.Round, 3, 3}), 3)
	testing.expect_value(t, dvui.corner_radius(theme_corner), 16)

	testing.expect_value(t, dvui.corner_rendering_offset(physical.tl, {200, 100}), dvui.Point_Physical{100, 100})
	testing.expect_value(t, dvui.corner_rendering_offset({.Nudge, 30, 40}, {20, 100}), dvui.Point_Physical{20, 40})
	testing.expect_value(t, dvui.corner_rendering_offset({.Square, 30, 40}, {20, 100}), dvui.Point_Physical{})
}
