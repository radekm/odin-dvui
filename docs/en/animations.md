# Animations and timers

## Showing and hiding widgets

`animate` shows its children gradually when it appears:

```odin
if dvui.animate({kind = .Vertical}) {
	dvui.label("Saved")
}
```

| `kind` | What changes |
|---|---|
| `Alpha` | Opacity. |
| `Vertical`, `Horizontal` | Height or width. Gravity of the widget says which edge stays in its place. |
| `None` | Nothing, but `hidden` is still set only after the duration. |

Hiding needs `animate_begin` and `animate_end`, because the application must stop making the widget at the end:

```odin
if show_message {
	a := dvui.animate_begin({duration = 200 * time.Millisecond, easing = .Cubic_Out})
	dvui.label("Saved")
	if dvui.button("Close") do dvui.animate_hide(a)
	dvui.animate_end(a)
	if a.hidden do show_message = false
}
```

`easing` says how the speed changes. Its values come from `core:math/ease`.

`spinner` is a rotating arc which shows that something is happening.

All of this is shown in [examples/animations](../../examples/animations/main.odin).

## Animating any value

An animation is a number which changes in time. It belongs to an ID and has a name, as
[stored data](widgets.md#stored-data). This button jumps to the side when it is clicked and returns back:

```odin
id := dvui.id_get()
offset: f32
if a, ok := dvui.animation_get(id, "offset"); ok do offset = dvui.animation_value(a)
if dvui.button("Jump", opts = {margin = dvui.Rect{4 + offset, 4, 4, 4}}) {
	dvui.animation_start(id, "offset", 500 * time.Millisecond, from = 50, to = 0, easing = .Bounce_Out)
}
```

- `animation_done` is true only in one frame. The animation does not exist in the next one.
- The ID is kept until the animation is done, even when its widget is not shown.
- `animation_repeat` starts the animation again and again while it is called in each frame.
- The window makes frames as fast as possible while something is animated.

`state_fade` is simpler for changes between two states. It returns a number which goes to 1 while the state is on and to
0 while it is off. `hover_fade` is the same for a widget under the mouse:

```odin
fade := dvui.hover_fade(wd.id, hovered)
color := dvui.color_lerp(normal_color, hover_color, fade)
```

## Timers

A timer starts a frame at the right time. The window sleeps before it:

```odin
id := dvui.id_get()
if dvui.timer_done_or_none(id) {
	update()
	dvui.timer_start(id, time.Second)
}
```

`timer_done` is true only in one frame. `timer_get` returns the remaining time and `timer_stop` cancels the timer.
A running timer keeps the ID, so a widget which was hidden finds it again.

## Settings and time

| Field of `Window` | Meaning |
|---|---|
| `fade_duration` | How long colors change for hovering and keyboard focus. Zero turns it off. |
| `reduce_motion` | Animations are done in the next frame and repeated ones do not move. Timers work as usual. |
| `frame_time` | Time of the current frame. It only grows and does not say what time of day it is. |
| `frame_delta` | Time since the previous frame, including waiting for events. |
