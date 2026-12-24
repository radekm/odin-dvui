# Animace a časovače

## Zobrazení a skrytí widgetů

`animate` postupně zobrazí své potomky, když se objeví:

```odin
if dvui.animate({kind = .Vertical}) {
	dvui.label("Saved")
}
```

| `kind` | Co se mění |
|---|---|
| `Alpha` | Průhlednost. |
| `Vertical`, `Horizontal` | Výška nebo šířka. Gravitace widgetu určuje, který okraj zůstane na místě. |
| `None` | Nic, ale `hidden` se i tak nastaví až po uplynutí délky animace. |

Skrytí potřebuje `animate_begin` a `animate_end`, protože aplikace musí widget na konci přestat vytvářet:

```odin
if show_message {
	a := dvui.animate_begin({duration = 200 * time.Millisecond, easing = .Cubic_Out})
	dvui.label("Saved")
	if dvui.button("Close") do dvui.animate_hide(a)
	dvui.animate_end(a)
	if a.hidden do show_message = false
}
```

`easing` určuje, jak se mění rychlost. Jeho hodnoty jsou z `core:math/ease`.

`spinner` je otáčející se oblouk, který ukazuje, že se něco děje.

Vše je v [examples/animations](../../examples/animations/main.odin).

## Animace libovolné hodnoty

Animace je číslo, které se mění v čase. Patří k ID a má jméno, stejně jako [uložená data](widgets.md#uložená-data).
Toto tlačítko po kliknutí uskočí stranou a vrátí se zpět:

```odin
id := dvui.id_get()
offset: f32
if a, ok := dvui.animation_get(id, "offset"); ok do offset = dvui.animation_value(a)
if dvui.button("Jump", opts = {margin = dvui.Rect{4 + offset, 4, 4, 4}}) {
	dvui.animation_start(id, "offset", 500 * time.Millisecond, from = 50, to = 0, easing = .Bounce_Out)
}
```

- `animation_done` platí jen v jednom snímku. V dalším už animace neexistuje.
- ID vydrží do konce animace, i když se jeho widget nezobrazuje.
- `animation_repeat` animaci opakuje, dokud se volá v každém snímku.
- Dokud se něco animuje, vytváří okno snímky tak rychle, jak to jde.

Pro změnu mezi dvěma stavy je jednodušší `state_fade`. Vrací číslo, které jde k 1, když je stav zapnutý, a k 0, když je
vypnutý. `hover_fade` je totéž pro widget pod myší:

```odin
fade := dvui.hover_fade(wd.id, hovered)
color := dvui.color_lerp(normal_color, hover_color, fade)
```

## Časovače

Časovač začne snímek ve správný čas. Okno do té doby spí:

```odin
id := dvui.id_get()
if dvui.timer_done_or_none(id) {
	update()
	dvui.timer_start(id, time.Second)
}
```

`timer_done` platí jen v jednom snímku. `timer_get` vrací zbývající čas a `timer_stop` časovač zruší.
Běžící časovač drží ID, takže ho widget najde i potom, co byl skrytý.

## Nastavení a čas

| Položka ve `Window` | Význam |
|---|---|
| `fade_duration` | Jak dlouho se mění barvy pod myší a při získání fokusu. Nula změnu vypne. |
| `reduce_motion` | Animace skončí v dalším snímku a opakované se nehýbou. Časovače fungují normálně. |
| `frame_time` | Čas aktuálního snímku. Jen roste a neříká, kolik je hodin. |
| `frame_delta` | Čas od předchozího snímku včetně čekání na události. |
