package main

import "../../dvui"
import dvui_sdl3 "../../dvui/sdl3"
import "base:runtime"
import "core:fmt"
import "core:log"
import "core:math"
import "core:math/rand"
import "core:os"
import "core:strings"
import "core:time"
import sdl "vendor:sdl3"

State :: struct {
	legend:                 dvui.Plot_Legend,
	hover:                  bool,
	saving:                 bool, // The dialog for choosing a file is shown.
	frequency:              f64, // Of the sine wave.
	resistance:             f64, // Of the filter, in ohms.
	capacitance:            f64, // In microfarads.
	logarithmic, gridlines: bool,
	mean, deviation:        f64, // Of random numbers.
	random_count:           int,
}

main :: proc() {
	context.logger = log.create_console_logger()

	if !sdl.Init({.VIDEO}) {
		log.errorf("Cannot initialize SDL: %v", sdl.GetError())
		os.exit(1)
	}
	defer sdl.Quit()

	backend: dvui_sdl3.Backend
	if !dvui_sdl3.init_window(&backend, {title = "Plots", size = {640, 760}}) do os.exit(1)
	defer dvui_sdl3.destroy(&backend)

	window: dvui.Window
	dvui.window_init(&window, dvui_sdl3.backend(&backend))
	defer dvui.window_destroy(&window)

	state := State {
		legend       = .Below,
		hover        = true,
		frequency    = 2,
		resistance   = 159,
		capacitance  = 1,
		logarithmic  = true,
		gridlines    = true,
		deviation    = 0.6,
		random_count = 2000,
	}
	for {
		wait: Maybe(time.Duration)
		if dvui.window_begin(&window) {
			frame(&state)
			wait = dvui.window_end(&window)
		}

		event: sdl.Event
		for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
			if event.type == .QUIT do return
			dvui_sdl3.add_event(&backend, &window, &event)
		}
	}
}

frame :: proc(state: ^State) {
	if dvui.scroll_area({}, {expand = .Both, style = .Window}) {
		size := dvui.Options {
			min_size_content = dvui.Size{300, 200},
			expand           = .Horizontal,
		}

		if dvui.group_box("Without axes", {expand = .Horizontal}) {
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Load of the processor", opts = {gravity_y = 0.5})
				hidden := dvui.Plot_Axis {
					no_ticks = true,
				}
				small := dvui.Options {
					min_size_content = dvui.Size{120, 24},
					padding          = dvui.rect_all(2),
					gravity_y        = 0.5,
				}
				if dvui.plot({x = hidden, y = hidden}, small) {
					dvui.plot_points([]int{0, 1, 2, 3, 4, 5, 6}, []f32{10, 40, 20, 60, 50, 90, 70})
				}
			}
		}

		if dvui.group_box("Lines", {expand = .Horizontal}) {
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Legend", opts = {gravity_y = 0.5})
				dvui.dropdown_enum(&state.legend)
				dvui.checkbox(&state.hover, "Values under the mouse", opts = {gravity_y = 0.5})
				if dvui.button("Save", opts = {gravity_y = 0.5}) do state.saving = true
			}
			filters := []dvui.File_Filter{{"PNG", "png"}, {"JPEG", "jpg;jpeg"}}
			paths, response := dvui.file_dialog(&state.saving, .Save, {filters = filters, path = "waves.png"})
			dvui.slider_entry(&state.frequency, "Frequency: %.1f", {min = 0.5, max = 20}, {expand = .Horizontal})
			init := dvui.Plot_Init {
				title = "Waves",
				x = {name = "Time (s)", gridlines = true, subticks = true},
				y = {name = "Value", gridlines = true},
				legend = state.legend,
				hover = state.hover,
				border = 1,
			}
			// The picture has the size of the box.
			if dvui.box({}, {expand = .Horizontal}) {
				picture: dvui.Picture
				if response == .Ok do picture = dvui.picture_begin()
				if dvui.plot(init, size) {
					COUNT :: 1000
					sine :: proc(state: ^State, x: f64) -> f64 {
						return math.sin(math.TAU * state.frequency * x)
					}
					dvui.plot_line("Sine", thickness = 2)
					for i in 0 ..= COUNT {
						x := f64(i) / COUNT
						dvui.plot_point(x, sine(state, x))
					}
					dvui.plot_line("Fading", thickness = 2)
					for i in 0 ..= COUNT {
						x := f64(i) / COUNT
						dvui.plot_point(x, sine(state, x) * math.exp(-3 * x))
					}
					dvui.plot_line("Positive", thickness = 2)
					for i in 0 ..= COUNT {
						x := f64(i) / COUNT
						y := sine(state, x) / 2
						// The line is interrupted there.
						dvui.plot_point(x, y if y >= 0 else math.nan_f64())
					}
				}
				dvui.picture_end(picture)
				if response == .Ok {
					allocator := dvui.frame_allocator()
					extension := strings.to_lower(os.ext(paths[0]), allocator)
					is_jpeg := extension == ".jpg" || extension == ".jpeg"
					file, ok := dvui.picture_encode(picture, .Jpeg if is_jpeg else .Png, allocator = allocator)
					if ok && os.write_entire_file(paths[0], file) == nil {
						dvui.toast("Saved")
					} else {
						dvui.dialog_add("Error", fmt.aprintf("%v cannot be saved", paths[0], allocator = allocator))
					}
				}
			}
		}

		if dvui.group_box("Logarithmic axis", {expand = .Horizontal}) {
			if dvui.box({dir = .Horizontal}) {
				dvui.label("Resistance (Ω)", opts = {gravity_y = 0.5})
				dvui.text_entry_number(&state.resistance, {min = 0.001})
				dvui.label("Capacitance (µF)", opts = {gravity_y = 0.5})
				dvui.text_entry_number(&state.capacitance, {min = 0.001})
			}
			if dvui.box({dir = .Horizontal}) {
				dvui.checkbox(&state.logarithmic, "Logarithmic")
				dvui.checkbox(&state.gridlines, "Gridlines")
			}
			time_constant := state.resistance * state.capacitance * 1e-6
			dvui.labelf("Cutoff frequency: %.2f Hz", 1 / (math.TAU * time_constant))
			init := dvui.Plot_Init {
				title = "RC low-pass filter",
				x = {
					name = "Frequency",
					logarithmic = state.logarithmic,
					subticks = true,
					gridlines = state.gridlines,
					subtick_gridlines = state.gridlines,
					format = format_frequency,
				},
				y = {name = "Amplitude (dB)", max = 10, gridlines = state.gridlines},
				hover = true,
				border = 1,
			}
			if dvui.plot(init, size) {
				dvui.plot_line(thickness = 2)
				for i in 0 ..= 1000 {
					frequency := math.pow(10, f64(i) * 8 / 1000)
					ratio := math.TAU * frequency * time_constant
					dvui.plot_point(frequency, -10 * math.log10(1 + ratio * ratio))
				}
			}
		}

		if dvui.group_box("Bars", {expand = .Horizontal}) {
			dvui.slider_entry(&state.mean, "Mean: %.2f", {min = -2, max = 2}, {expand = .Horizontal})
			dvui.slider_entry(&state.deviation, "Deviation: %.2f", {min = 0.01, max = 2}, {expand = .Horizontal})
			dvui.slider_entry(&state.random_count, "Count: %v", {min = 1, max = 100_000}, {expand = .Horizontal})
			MIN :: -2.0
			MAX :: 2.0
			histogram: [40]int
			width := (MAX - MIN) / f64(len(histogram))
			// The same numbers in each frame.
			random := rand.create(1)
			generator := runtime.default_random_generator(&random)
			for _ in 0 ..< state.random_count {
				value := rand.float64_normal(state.mean, state.deviation, generator)
				if index := math.floor((value - MIN) / width); index >= 0 && index < f64(len(histogram)) {
					histogram[int(index)] += 1
				}
			}
			init := dvui.Plot_Init {
				title = "Random numbers",
				x = {name = "Value", min = MIN, max = MAX, tick_count = 9},
				y = {name = "Count", min = 0, gridlines = true},
				hover = true,
				border = 1,
			}
			if dvui.plot(init, size) {
				for count, i in histogram do dvui.plot_bar(MIN + f64(i) * width, 0, width, f64(count))
			}
		}
	}
}

format_frequency :: proc(value: f64, allocator: runtime.Allocator) -> string {
	switch {
	case value < 1e3:
		return fmt.aprintf("%.4v Hz", value, allocator = allocator)
	case value < 1e6:
		return fmt.aprintf("%.4v kHz", value / 1e3, allocator = allocator)
	case:
		return fmt.aprintf("%.4v MHz", value / 1e6, allocator = allocator)
	}
}
