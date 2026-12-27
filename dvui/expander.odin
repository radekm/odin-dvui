package dvui

Expander_Init :: struct {
	expanded:         ^bool, // Where to keep whether it is expanded. Nil means in data of the widget.
	default_expanded: bool, // Used in the first frame when expanded is nil.
	disabled:         bool, // It is grayed and ignores all events.
}

// Heading with an arrow which shows or hides something by clicking. It returns whether it is expanded. The content
// goes after it into the same parent:
//
//     if dvui.expander("Details", opts = {expand = .Horizontal}) {
//         dvui.label("Size: 10 kB")
//     }
@(require_results)
expander :: proc(
	text: string,
	init: Expander_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	expanded: bool,
) {
	opts := opts
	opts = options_edited(opts, loc)
	o := Options {
		name    = "Expander",
		padding = rect_all(4),
		font    = options_theme(opts).font_heading,
	}
	o = options_override(o, opts)
	if init.disabled do o = options_disabled(o)
	b := box_begin({dir = .Horizontal}, o, loc)
	defer box_end(b)

	value := init.expanded
	if value == nil do value = data_get_ptr_default(b.id, "_expanded", init.default_expanded)
	if !init.disabled {
		tab_index_set(b)
		if clicked, _ := widget_clicked(b); clicked do value^ = !value^
		widget_draw_focus(b)
	}

	arrow: Widget_Data
	spacer({min_size_content = size_all(font_text_height(options_font(o))), gravity_y = 0.5, data_out = &arrow})
	draw_expander_arrow(&arrow, value^, options_paint(o, .Text))
	label(text, opts = options_override(options_strip(o), {gravity_y = 0.5}))
	return value^
}

@(private)
draw_expander_arrow :: proc(wd: ^Widget_Data, expanded: bool, color: Paint) {
	if !widget_visible(wd) do return
	r := widget_rect_scale(wd, .Content).r
	center, size := rect_center(r), r.h / 4
	path: Path
	if expanded {
		path_add_point(&path, center + {-size, -size / 2})
		path_add_point(&path, center + {size, -size / 2})
		path_add_point(&path, center + {0, size / 2})
	} else {
		path_add_point(&path, center + {-size / 2, -size})
		path_add_point(&path, center + {size / 2, 0})
		path_add_point(&path, center + {-size / 2, size})
	}
	path_fill_convex(path, color, fade = 1)
}
