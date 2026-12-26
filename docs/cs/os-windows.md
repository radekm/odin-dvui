# Okna operačního systému

`os_window` zobrazí své potomky v dalším okně operačního systému. Vše z této stránky ukazuje
[examples/os_windows](../../examples/os_windows/main.odin). Okna uvnitř jednoho okna operačního systému popisují
[podokna](subwindows.md#okno).

```odin
if show_log {
	if dvui.os_window({title = "Log", open = &show_log, size = {400, 300}}) {
		dvui.label("Started")
	}
}
```

- Okno existuje, dokud se volá v každém snímku. Když se zavolá znovu později, je to nové okno.
- [Hlavní smyčka](rendering.md#snímek) je stejná jako s jedním oknem.
- Vše se vytváří ve snímku hlavního okna, takže změny jsou hned vidět ve všech oknech.
- Potomci jsou ve svislém `box`, který vyplňuje okno. Patří mu `Options`, takže jde změnit například `padding`. Jen
  `id_extra` patří oknu.
- `title` může být v každém snímku jiný. `size`, `min_size` a `max_size` se použijí, jen když se okno objeví. Výchozí
  velikost je 640x480.
- `os_window_begin` a `os_window_end` dělají totéž bez bloku. `os_window_begin` vrátí `nil`, když se potomci nemají
  vytvářet, a `os_window_end` se pak nesmí volat.

## Zavření

Zavírací tlačítko okna změní `open` na `false`. Bez `open` nedělá nic. Potomci se v tomto snímku ještě vytvoří, takže
aplikace může okno nechat otevřené:

```odin
if dvui.os_window({title = "Note", open = &open}) {
	if !open && changed do open, confirm = true, true
	if dvui.dialog(&confirm, "Close", "Discard changes?", {cancel = "Cancel"}) == .Ok do open = false
}
```

Když zmizí okno s fokusem klávesnice, dostane ho okno, ve kterém vzniklo, pokud není minimalizované.

Zavření hlavního okna pošle událost `QUIT`, i když jsou otevřená další okna. Ta zruší `window_destroy`.

## Okno uvnitř nebo venku

`pop_window` je [`floating_window`](subwindows.md#okno) s tlačítkem v záhlaví, které ho změní na okno operačního
systému. Stejné tlačítko ho tam vrátí zpět:

```odin
if show_tools {
	if dvui.pop_window({title = "Tools", open = &show_tools}) {
		dvui.checkbox(&grid, "Show grid")
	}
}
```

- Záhlaví má vlastní, `window_header` se tedy nevolá. `text` je v něm vpravo.
- `popped` je ukazatel, který říká, zda je to okno operačního systému. Měnit ho může i aplikace. Bez `popped` je okno
  po každém zavření zase plovoucí.
- `rect` je ukazatel na polohu a velikost plovoucího okna. Bez něj se po zavření okna zapomenou. Změna velikosti okna
  operačního systému je nemění.
- Okno operačního systému je na začátku stejně velké jako plovoucí. Polohu mu určí operační systém.
- Zavírací tlačítko obou oken změní `open` na `false`. Bez `open` plovoucí okno tlačítko nemá a zavření okna operačního
  systému ho vrátí mezi plovoucí.
- `Options` jsou stejné jako u `floating_window`. Okno operačního systému nepoužije `margin`, `border`, `corners`
  a `box_shadow`.
- Po každé změně jsou widgety nové. Zapomenou, co si pamatují jen samy, například fokus, posunutí obsahu a historii pro
  undo. Kde na tom záleží, předej proměnné aplikace, například `Scroll_Info`.
- Když backend další okna nepodporuje, je okno vždy plovoucí a tlačítko nemá. Když okno nejde vytvořit, důvod se zapíše
  do logu, okno zůstane plovoucí a `popped` se změní na `false`.

`pop_window_begin` a `pop_window_end` dělají totéž bez bloku. `pop_window_begin` vrátí `nil`, když se potomci nemají
vytvářet. Jinak je ve výsledku `floating`, nebo `os` jiné než `nil`:

```odin
if window := dvui.pop_window_begin({title = "Log"}); window != nil {
	if window.floating != nil && dvui.button("Fit") do dvui.floating_window_auto_size(window.floating)
	dvui.pop_window_end(window)
}
```

## Co mají okna společné

| Stejné jako v okně, ve kterém vzniklo | Vlastní |
|---|---|
| Téma, klávesové zkratky, fonty | Fokus klávesnice, poloha myši |
| `scroll_speed`, `button_order`, `reduce_motion` a další nastavení | Zvětšení, které je na začátku stejné |
| | ID a data widgetů, `tag` |
| | Podokna, dialogy a toasty, i modální |

- Společná nastavení se kopírují na začátku každého snímku. Měň je v hlavním okně. Změna uvnitř `os_window` vydrží jen
  do jeho dalšího snímku, takže například vlastní téma je potřeba oknu nastavit v každém snímku.
- `current_window` vrací uvnitř `os_window` vnitřní okno. Jeho paměť z `frame_allocator` platí jen do konce `os_window`.
- Modální okno ani [souborový dialog](dialogs.md) neblokuje ostatní okna operačního systému.
- [Přetahování](input.md#přetahování-mezi-widgety) mezi okny operačního systému nefunguje.

## Přístup k SDL

Pro nastavení, která `os_window` nemá, například ikonu, použij okno z SDL:

```odin
if dvui.os_window({title = "Tools"}) {
	backend := (^dvui_sdl3.Backend)(dvui.current_window().backend.data)
	sdl.SetWindowAlwaysOnTop(backend.window, true)
}
```

## Když okno nejde vytvořit

Důvod se zapíše do logu, `os_window` vrátí `false` a změní `open` na `false`. Bez `open` to zkusí znovu, až když se
aspoň jeden celý snímek nevolal. Backendy, které další okna nepodporují, mají v `Backend.window_create` hodnotu `nil`.

Na obnovení displeje (VSync) čeká jen hlavní okno, protože jinak by každé okno mohlo snímek prodloužit.
