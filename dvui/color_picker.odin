package dvui

import "core:math"

Color_Picker_Init :: struct {
	vertical: bool, // Everything is below the square instead of next to it.
	sliders:  Color_Picker_Sliders,
	alpha:    bool, // The user can change alpha. Otherwise it stays the same.
	no_hex:   bool, // Without the field for writing the color.
	disabled: bool, // It is grayed and ignores all events.
}

Color_Picker_Sliders :: enum {
	RGB,
	HSV,
	None,
}

@(private = "file")
Color_Picker_State :: struct {
	color: Color, // The last known one. When it differs from the current one, the application changed it.
	hsv:   HSV, // More precise than the color. Gray and black colors do not determine all its components.
}

// Lets the user choose a color:
//
//     if dvui.color_picker(&background) do save_settings()
//
// Saturation grows to the right in the square and value to the top. The bar next to it changes hue. Returns whether
// the color changed.
color_picker :: proc(
	color: ^Color,
	init: Color_Picker_Init = {},
	opts: Options = {},
	loc := #caller_location,
) -> (
	changed: bool,
) {
	opts := opts
	opts = options_edited(opts, loc)
	b := box_begin(
		{dir = .Vertical if init.vertical else .Horizontal},
		options_override({name = "Color_Picker"}, opts),
		loc,
	)
	defer box_end(b)
	state := data_get_ptr_default(b.id, "_color_picker", Color_Picker_State{})
	previous := color^
	set_color :: proc(state: ^Color_Picker_State, color: Color) {
		if state.color.rgb != color.rgb {
			old := state.hsv
			state.hsv = color_to_hsv(color)
			if state.hsv.v == 0 do state.hsv.s = old.s
			if state.hsv.v == 0 || state.hsv.s == 0 do state.hsv.h = old.h
		}
		if state.color.a != color.a do state.hsv.a = f32(color.a) / 255
		state.color = color
	}
	set_hsv :: proc(state: ^Color_Picker_State, hsv: HSV) {
		state.hsv = hsv
		state.color = hsv_to_color(hsv)
		refresh()
	}
	set_color(state, color^)

	KNOB_SIZE :: 10
	MAX_HUE :: 359.99
	RIGHT :: -math.PI / 2 // Angle of gradients.
	previous_alpha := alpha(0.5 if init.disabled else 1)
	{
		wd := color_picker_part("Saturation_Value", {100, 100}, .Ratio, opts, init.disabled)
		defer widget_finish(&wd)
		rs := widget_rect_scale(&wd, .Content)
		hsv := state.hsv
		pos := [2]f32{hsv.s, 1 - hsv.v}
		if !init.disabled {
			// The knob can be partially outside.
			mouse_area := rect_outset_all(rs.r, KNOB_SIZE / 2 * rs.s)
			if moved, _ := knob_move(&wd, rs.r, mouse_area, {1, 1}, &pos); moved {
				hsv.s, hsv.v = pos.x, 1 - pos.y
				set_hsv(state, hsv)
			}
		}
		if widget_visible(&wd) {
			hue := hsv_to_color({hsv.h, 1, 1, 1})
			saturation := Gradient {
				stops = {{WHITE, 0}, {hue, 1}},
				shape = Gradient_Linear{RIGHT},
			}
			value := Gradient {
				stops = {{TRANSPARENT, 0}, {BLACK, 1}},
			}
			// Without a fade, because edges of the lower layer would be visible.
			rect_fill(rs.r, {}, &saturation)
			rect_fill(rs.r, {}, &value)
			size := KNOB_SIZE * rs.s
			knob := Rect_Physical{rs.r.x + rs.r.w * pos.x - size / 2, rs.r.y + rs.r.h * pos.y - size / 2, size, size}
			knob_draw(&wd, knob, hsv_to_color({hsv.h, hsv.s, hsv.v, 1}), init.disabled)
		}
	}
	{
		// The bar goes along the side of the square.
		expand := Expand.Horizontal if init.vertical else .Vertical
		wd := color_picker_part("Hue", {20, 20}, expand, opts, init.disabled)
		defer widget_finish(&wd)
		rs := widget_rect_scale(&wd, .Content)
		half := KNOB_SIZE / 2 * rs.s
		pos: [2]f32 = state.hsv.h / MAX_HUE
		if !init.disabled {
			mouse_area := rect_outset(rs.r, Rect_Physical{half, 0, half, 0} if init.vertical else {0, half, 0, half})
			axes := [2]f32{1, 0} if init.vertical else {0, 1}
			if moved, _ := knob_move(&wd, rs.r, mouse_area, axes, &pos); moved {
				hsv := state.hsv
				hsv.h = (pos.x if init.vertical else pos.y) * MAX_HUE
				set_hsv(state, hsv)
			}
		}
		if widget_visible(&wd) {
			hues := Gradient {
				stops = {
					{RED, 0},
					{YELLOW, 1.0 / 6},
					{LIME, 2.0 / 6},
					{AQUA, 3.0 / 6},
					{BLUE, 4.0 / 6},
					{FUCHSIA, 5.0 / 6},
					{RED, 1},
				},
				shape = Gradient_Linear{RIGHT if init.vertical else 0},
			}
			bar, knob := rs.r, rs.r
			if init.vertical {
				bar.y += bar.h / 2 - half
				bar.h = 2 * half
				knob.x += knob.w * pos.x - half
				knob.w = 2 * half
			} else {
				bar.x += bar.w / 2 - half
				bar.w = 2 * half
				knob.y += knob.h * pos.y - half
				knob.h = 2 * half
			}
			rect_fill(bar, {}, &hues, fade = 1)
			knob_draw(&wd, knob, hsv_to_color({state.hsv.h, 1, 1, 1}), init.disabled)
		}
	}
	alpha_set(previous_alpha)

	if init.sliders != .None || !init.no_hex {
		inner := Options {
			expand = .Horizontal,
			font   = opts.font,
			theme  = opts.theme,
		}
		side := box_begin({}, inner)
		defer box_end(side)

		switch init.sliders {
		case .RGB:
			rgba := state.color
			formats := [4]string{"R: %d", "G: %d", "B: %d", "A: %d"}
			for format, i in formats[:4 if init.alpha else 3] {
				o := options_override(inner, {id_extra = i})
				slider_entry(&rgba[i], format, {min = 0, max = 255, disabled = init.disabled}, o)
			}
			set_color(state, rgba)
		case .HSV:
			hsv := state.hsv
			part := Slider_Entry_Init {
				min      = 0,
				max      = 1,
				interval = 0.01,
				disabled = init.disabled,
			}
			hue := part
			hue.max, hue.interval = MAX_HUE, 1
			hsv_changed := slider_entry(&hsv.h, "H: %.0f", hue, inner)
			hsv_changed |= slider_entry(&hsv.s, "S: %.2f", part, inner)
			hsv_changed |= slider_entry(&hsv.v, "V: %.2f", part, inner)
			if init.alpha do hsv_changed |= slider_entry(&hsv.a, "A: %.2f", part, inner)
			if hsv_changed do set_hsv(state, hsv)
		case .None:
		}

		if !init.no_hex {
			written := state.color
			if !init.alpha do written.a = 0xff
			if text_entry_color(&written, {no_alpha = !init.alpha, disabled = init.disabled}, inner) {
				if !init.alpha do written.a = state.color.a
				set_color(state, written)
			}
		}
	}

	color^ = state.color
	return color^ != previous
}

@(private = "file")
color_picker_part :: proc(
	name: string,
	size: Size,
	expand: Expand,
	opts: Options,
	disabled: bool,
	loc := #caller_location,
) -> Widget_Data {
	o := Options {
		name             = name,
		margin           = rect_all(2),
		min_size_content = size,
		expand           = expand,
		theme            = opts.theme,
	}
	wd := widget_init(o, loc = loc)
	widget_register(&wd)
	if !disabled do tab_index_set(&wd)
	return wd
}
