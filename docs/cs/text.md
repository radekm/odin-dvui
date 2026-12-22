# Text a fonty

## Font

`Font` říká, jak text nakreslit. Vytvoří ho `font_make` a jeho položky jde podle potřeby měnit:

```odin
font := dvui.font_make(size = 12, weight = .Bold)
title := font
title.size *= 1.5
title.underline = 0.1
```

- `size` je výška písmene M v logických jednotkách. Obvyklé velikosti písma v bodech jsou asi 1,4krát větší.
- `letter_spacing`, `underline` a `strike` jsou poměry k `size`. Nula znamená bez mezer a bez čáry.
- `line_height_factor` je vzdálenost řádků v poměru k výšce textu.

Následující fonty jsou vestavěné. Oba mají obyčejný, tučný, skloněný a tučný skloněný řez:

| Rodina | Konstanta |
|---|---|
| Roboto | `FONT_FAMILY_DEFAULT` |
| Roboto Mono | `FONT_FAMILY_MONO` |

## Vlastní fonty

Soubor TTF nebo OTF přidej do okna po `window_init`:

```odin
dvui.font_add(&window, "Inter", #load("Inter-Regular.ttf"))
dvui.font_add(&window, "Inter", #load("Inter-Bold.ttf"), .Bold)

font := dvui.font_make("Inter")
```

Data se nekopírují, takže musí existovat až do `window_destroy`.

Když font chybí, zapíše se varování do logu a použije se nejpodobnější: nejdřív ze stejné rodiny, potom Roboto.
Chybějící tučný řez se napodobí zesílením obyčejného.

## Měření

```odin
size := dvui.font_text_size(font, "First line\nSecond line")
```

`font_text_size_line` měří jen jeden řádek. Umí také zjistit, kolik textu se vejde do dané šířky:

```odin
size, end, ascent := dvui.font_text_size_line(font, text, max_width = 200)
fits := text[:end]
```

Se `stop = .Nearest` najde znak nejbližší k `max_width`, například pro umístění kurzoru po kliknutí.

Měřit jde jen během snímku, protože velikosti závisí na měřítku rodiče.

## Kreslení

`render_text` nakreslí jeden řádek. `rs` je poloha textu v pixelech spolu s jeho měřítkem:

```odin
size := dvui.font_text_size(font, "Hello")
rs := dvui.rect_to_rect_scale(dvui.window_rect_scale(), {10, 10, size.w, size.h})
dvui.render_text(font, "Hello", rs, dvui.BLACK)
```

Umí také nakreslit pozadí a výběr nebo text otočit. Všechno je v [examples/text](../../examples/text/main.odin).

- Text se podle `rs` neořezává. K tomu slouží `clip`.
- Znaky se kreslí na celé pixely, aby zůstaly ostré. Když ve `Window` nastavíš `snap_to_pixels` na `false`, umístí se
  a zvětší přesně.
- Kerning, který přibližuje dvojice jako AV, vypneš ve `Window` nastavením `kerning` na `false`.
- Každý znak se kreslí samostatně zleva doprava. Ligatury a písma jako arabské nejsou podporované.
