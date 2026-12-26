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

Zavření hlavního okna pošle událost `QUIT`, i když jsou otevřená další okna. Ta zruší `window_destroy`.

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
