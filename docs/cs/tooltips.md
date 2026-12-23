# Tooltipy

Vše zde popsané ukazuje [examples/tooltips](../../examples/tooltips/main.odin).

`tooltip` zobrazí text, když myš zůstane nad předchozím widgetem:

```odin
if dvui.button("Save") do save()
dvui.tooltip("Writes changes to the disk")
```

- Předchozí widget je poslední, který skončil ve stejném rodiči, například celý `box`. Může být i vypnutý.
- Jiné místo se předá v pixelech v `rect`.
- Objeví se po `Window.tooltip_delay`, což je půl sekundy, nebo po vlastním `delay`. Když myš přijede z jiného widgetu
  s tooltipem, objeví se hned.
- Zmizí, když myš widget opustí nebo když nad ním uživatel stiskne tlačítko myši. Aby se pak objevil znovu, musí myš
  widget opustit a vrátit se.
- Prstem ho zobrazit nejde.
- Řádky jsou dlouhé nejvýš 400 logických jednotek. Změní to `max_size_content` v nastavení.
- V cyklu potřebuje vlastní `id_extra` jako ostatní widgety.

| `position` v `Tooltip_Init` | Kde tooltip je |
|---|---|
| `.Below` | Pod widgetem, nebo nad ním, když pod ním není dost místa. Je to výchozí hodnota. |
| `.Right` | Vpravo od widgetu, nebo vlevo. |
| `.Mouse` | Vedle místa, kde byla myš, když se tooltip objevil. |

S `rect` v nastavení (`Options`) je tooltip na tomto místě, v logických jednotkách celého okna.

## Jiný obsah

Blok `floating_tooltip` může obsahovat libovolné widgety:

```odin
dvui.label("Disk")
if dvui.floating_tooltip({interactive = true}) {
	dvui.label("Almost full")
	if dvui.button("Clean") do clean()
}
```

- S `interactive` může myš do tooltipu najet a používat jeho widgety. Jinak na myš reagují widgety pod tooltipem.
- Widgety v interaktivním tooltipu mohou mít vlastní tooltipy.
- Pro něco, co má zůstat vidět i po odjetí myši, použij [`popup`](dropdowns.md#vyskakovací-okno).

## Část textu

`text_tooltip` přidá do [`text_layout`](text.md#delší-texty) text s tooltipem:

```odin
if dvui.text_layout() {
	dvui.text_add("The file is ")
	dvui.text_tooltip("read-only", "You are not its owner.")
}
```

Pro jiná nastavení použij `text_hover`. Když nad textem není myš, obdélník je prázdný a nezobrazí se nic:

```odin
r, _ := dvui.text_hover("read-only")
dvui.tooltip("You are not its owner.", {rect = r, delay = 0})
```
