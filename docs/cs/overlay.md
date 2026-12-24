# GUI nad cizím obsahem

Aplikace, která si okno kreslí sama, například hra, nad ním může zobrazit GUI. Vše zde popsané ukazuje
[examples/overlay](../../examples/overlay/main.odin).

```odin
backend: dvui_sdl3.Backend
dvui_sdl3.init(&backend, sdl_window, renderer)

for {
	event: sdl.Event
	for sdl.PollEvent(&event) {
		if event.type == .QUIT do return
		if dvui_sdl3.add_event(&backend, &window, &event) do continue // Událost patří GUI.
		process_event(&game, event)
	}

	draw(&game, renderer)
	if dvui.window_begin(&window) {
		if dvui.floating_window() do dvui.label("Hello!")
		dvui.window_end(&window)
	}
	sdl.RenderPresent(renderer)
}
```

- Všechny widgety dávej do [podoken](subwindows.md), například do `floating_widget` nebo `floating_window`. Zbytek okna
  patří aplikaci, a to i pod widgety, které jsou přímo v okně.
- Podokna kreslí `window_end`, jsou tedy nad vším, co se nakreslilo před ním.
- Během `window_end` musí renderer kreslit do celého okna bez výřezu (viewport), měřítka a logického rozlišení (logical
  presentation). GUI mu změní ořez, barvu a způsob míchání barev.
- Aplikace, která kreslí pořád, výsledek `window_end` nepotřebuje.

## Komu patří událost

`add_event` vrací, zda událost patří GUI. Aplikace ji pak má ignorovat. Totéž vracejí procedury jako `window_add_key`,
které jsou pro jiné backendy.

| Událost | Kdy patří GUI |
|---|---|
| Pohyb myši, kolečko | Myš je nad podoknem. |
| Stisknutí tlačítka myši, tažení a puštění | První tlačítko bylo stisknuté nad podoknem. |
| Prst | Dotkl se obrazovky nad podoknem. |
| Stisknutí klávesy, text | Fokus má podokno. |
| Puštění klávesy | Když byla klávesa stisknutá, mělo fokus podokno. |

- Aplikace dostane puštění každého tlačítka a klávesy, jejichž stisknutí dostala, i když se mezitím objevilo GUI.
- Dokud je zobrazené modální podokno nebo [souborový dialog](dialogs.md), patří vše nové GUI.
- Podokno s `ignore_mouse` patří aplikaci.
- V relativním režimu myši v SDL, například při rozhlížení ve hře, patří myš aplikaci.

Aplikace, která místo událostí čte stav myši a klávesnice, může použít `window_has_mouse` a `window_has_keyboard`.
`window_covers` řekne, zda je GUI na dané pozici.

## Fokus

`floating_window` si vezme fokus, když se objeví, `floating_widget` až když uživatel klikne na některý jeho widget.
Kliknutí na aplikaci jí fokus vrátí. Aplikace si ho může vzít i sama:

```odin
if dvui.button("Clear") {
	clear_map()
	dvui.subwindow_focus(window.id)
}
```

Kliknutí, které aplikaci vrátilo fokus, aplikace také dostane. Když ho má ignorovat, zjisti před přidáním události, komu
patřila klávesnice:

```odin
gui_had_keyboard := dvui.window_has_keyboard(&window)
if dvui_sdl3.add_event(&backend, &window, &event) do continue
is_click := event.type == .MOUSE_BUTTON_DOWN && event.button.button == sdl.BUTTON_LEFT
if gui_had_keyboard && is_click do continue
```

GUI zpracovává i klávesy, které patří aplikaci. Bez widgetů přímo v okně ale něco dělají jen zkratky pro
[zvětšení](input.md#klávesnice). Vypne je `window.keybinds[.Zoom_In] = {}` a totéž pro `.Zoom_Out`.

## Kurzor

GUI nastavuje kurzor, jen dokud mu patří myš. Potom vrátí kurzor aplikace, a to i skrytý. Aplikace tedy používá
`sdl.SetCursor`, `sdl.ShowCursor` a `sdl.HideCursor` jako obvykle.
