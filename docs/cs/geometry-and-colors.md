# Geometrie a barvy

## Jednotky

| Jednotka | Typy | Použití |
|---|---|---|
| Logická | `Point`, `Size`, `Rect` | Pozice vůči rodičovskému widgetu. Nezávisí na škálování. |
| Přirozená | `Point_Natural`, `Size_Natural`, `Rect_Natural` | Okna operačního systému. |
| Fyzická | `Point_Physical`, `Size_Physical`, `Rect_Physical` | Vykreslování a události. Odpovídá pixelům výstupu. |

Jednotky nejde omylem smíchat. Následující kód se nepřeloží, protože se jednotky liší:

```odin
dvui.rect_contains(dvui.Rect_Physical{0, 0, 10, 10}, dvui.Point{5, 5})
```

Mezi logickými a fyzickými jednotkami převádí `Rect_Scale`:

```odin
rs := dvui.Rect_Scale{r = {100, 200, 300, 400}, s = 2}
dvui.rect_to_physical(rs, {10, 20, 30, 40}) // {120, 240, 60, 80}
dvui.point_from_physical(rs, {120, 240})    // {10, 20}
```

## Body, velikosti a obdélníky

Body jsou pole, takže s nimi fungují operátory i `core:math/linalg`:

```odin
center := (a + b) / 2
distance := linalg.length(a - b)
```

Velikosti a obdélníky jsou struktury s procedurami `size_*` a `rect_*`. Také vnější okraje, rámečky a vnitřní okraje
jsou obdélníky: `x` je vlevo, `y` nahoře, `w` vpravo a `h` dole.

```odin
content := dvui.rect_inset(r, {8, 4, 8, 4})
```

## Rohy

`Corner_Rect` má pro každý roh zvlášť styl a velikost:

```odin
dvui.CORNER_RECT_DEFAULT                          // styl i velikost z tématu
dvui.corner_rect_all(5)                           // styl z tématu
dvui.corner_rect_all(5, .Round)
dvui.Corner_Rect{tl = {.Round, 5, 5}, tr = {.Chamfer, 5, 5}, br = dvui.CORNER_SQUARE, bl = dvui.CORNER_SQUARE}
```

## Barvy

`Color` je pole s červenou, zelenou, modrou a alfou. Vždy je potřeba uvést všechny čtyři hodnoty.

```odin
orange := dvui.Color{0xff, 0x80, 0x00, 0xff}
orange = dvui.color_from_hex("#ff8000")
lighter := dvui.color_lighten(orange, 10)
transparent := dvui.color_opacity(orange, 0.5)
```

- `color_from_hex` vrátí pro neplatný řetězec `MAGENTA`. Druhý výsledek říká, zda byl řetězec platný.
- `HSV` a `HSLuv` jsou jiné barevné prostory. Převádí se pomocí `color_to_hsv`, `hsv_to_color`, `color_to_hsluv`
  a `hsluv_to_color`.
- `Color_PMA` je barva vynásobená alfou, kterou potřebuje vykreslování. Převádí se pomocí `color_to_pma`
  a `color_from_pma`.

## Barevné přechody

Přechod jde použít místo barvy v kreslicích procedurách i v `Options`:

```odin
fire := dvui.Gradient{stops = {{dvui.YELLOW, 0}, {dvui.RED, 1}}}
dvui.button("Burn", opts = {color_fill = &fire})
dvui.label("Hot", opts = {color_text = &fire})
dvui.rect_fill(rs.r, {}, &fire)
```

Přechod musí existovat do konce widgetu nebo procedury, která ho dostane. Stačí lokální proměnná.

| `shape` | Přechod |
|---|---|
| `Gradient_Linear` | Shora dolů. `angle` ho otočí po směru hodinových ručiček. Je výchozí. |
| `Gradient_Radial` | Od středu k elipse nebo kružnici. |
| `Gradient_Scattered` | Barvy v libovolných bodech, které se míchají podle vzdálenosti od nich. |

- Přechod standardně pokrývá kreslený tvar. Aby jeden přechod sdílelo více tvarů, nastav `anchor`. Je v pixelech.
- Barvy pod myší a při stisknutí se z přechodu neodvozují. Nastav `color_fill_hover` a `color_fill_press`, jinak se
  widget nezmění.
- Text má přesnou barvu jen v rozích písmen a mezi nimi se barvy míchají. Více zastávek uvnitř jednoho písmene proto
  není vidět.
- Textury s barvami zůstávají v paměti, dokud se přechod používá. Když se jeho barvy mění v každém snímku, v každém
  snímku vznikne nová textura.
- `options_paint` vrací barvu nebo přechod, který má widget použít. `options_color` vrací jen barvu, u přechodu první
  z nich.

Vše je v [examples/gradients](../../examples/gradients/main.odin).
