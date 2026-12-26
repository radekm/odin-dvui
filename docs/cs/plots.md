# Grafy

`plot` zobrazí data jako čáry a sloupce:

```odin
init := dvui.Plot_Init {
	title  = "Temperature",
	x      = {name = "Hour", min = 0, max = 24},
	y      = {name = "°C", gridlines = true},
	legend = .Below,
	hover  = true,
}
if dvui.plot(init, {min_size_content = dvui.Size{300, 200}, expand = .Horizontal}) {
	dvui.plot_line("Prague")
	for value, hour in prague do dvui.plot_point(f64(hour), value)
	dvui.plot_line("Brno", dvui.RED, thickness = 2)
	dvui.plot_points(hours, brno)
}
```

- `plot_line` začne novou čáru. `plot_point` do ní přidá jeden bod a `plot_points` body ze dvou řezů, jejichž prvky
  mohou mít libovolné číselné typy.
- `plot_bars` začne novou skupinu sloupců a `plot_bar` do ní přidá sloupec. Sloupec je daný rohem a velikostí, takže
  sloupce mohou být i vodorovné nebo začínat jinde než na nule. Sloupec může mít vlastní barvu.
- `plot_line` a `plot_bars` jde vynechat, když stačí jediná čára nebo skupina beze jména.
- Čáry a sloupce bez zadané barvy dostanou různé barvy podle pořadí, ve kterém vznikly. Barev je 8, potom se opakují.
- V bodě s NaN nebo nekonečnem se čára přeruší.
- Minimální velikost stačí jen na texty, proto nastav `min_size_content` nebo `expand`.
- `plot` nemůže obsahovat jiné widgety.
- Data se kreslí až na konci bloku a mezi snímky se nic nepamatuje, takže se mohou kdykoliv změnit. Čára, která má víc
  bodů než graf pixelů, se zjednoduší bez viditelného rozdílu. Čára se sto tisíci body trvá několik milisekund.

Vše je v [examples/plots](../../examples/plots/main.odin).

## Osy

Nastavení obou os je v `Plot_Axis`:

| Položka | Význam |
|---|---|
| `name` | Text vedle osy. |
| `min`, `max` | Rozsah osy. Bez nich odpovídá datům. Když je `min` větší než `max`, vede osa opačným směrem. |
| `logarithmic`, `log_base` | Logaritmické měřítko. Výchozí základ je 10. |
| `tick_count` | Přibližný počet značek, výchozí je 5. Jejich hodnoty jsou kulatá čísla. |
| `ticks` | Přesné hodnoty značek. |
| `tick_sides` | Zda jsou značky na obou stranách, na jedné z nich, nebo nikde. |
| `subticks` | Menší značky bez čísel. |
| `gridlines`, `subtick_gridlines`, `gridline_color` | Čáry přes celý graf. |
| `format` | Procedura, která vytvoří text pro hodnotu. |
| `no_ticks` | Skryje značky, čísla i mřížku. |

- Nula a záporná čísla nemají na logaritmické ose místo. Čáru přeruší a sloupec, který tam začíná, sahá až k začátku
  osy.
- Když logaritmická osa obsahuje méně než dvě mocniny základu, má značky u kulatých čísel.
- Čísla, která by se překrývala, se vynechají, jejich značky zůstanou.

Malý graf vedle textu nemá osy:

```odin
hidden := dvui.Plot_Axis{no_ticks = true}
if dvui.plot({x = hidden, y = hidden}, {min_size_content = dvui.Size{120, 24}, padding = dvui.rect_all(2)}) {
	dvui.plot_points(times, loads)
}
```

`format` se používá pro značky i pro hodnoty pod myší, neměl by tedy příliš zaokrouhlovat:

```odin
format_frequency :: proc(value: f64, allocator: runtime.Allocator) -> string {
	if value < 1000 do return fmt.aprintf("%.4v Hz", value, allocator = allocator)
	return fmt.aprintf("%.4v kHz", value / 1000, allocator = allocator)
}
```

## Legenda a hodnoty

- `legend` zobrazí jména vpravo od dat nebo pod nimi. Čáry a sloupce beze jména v ní nejsou.
- S `hover` se zvýrazní nejbližší bod nejvýš 10 jednotek od myši a zobrazí se jeho hodnoty. U sloupce se zobrazí jeho
  rozsah na obou osách, jen nula na začátku rozsahu na ose y se vynechá.
- `border` je tloušťka čáry kolem dat. `border_color` je i barva značek.
