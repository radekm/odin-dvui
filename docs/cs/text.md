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
- Tabulátor je široký jako 4 mezery, ať je kdekoliv.

## Delší texty

`text_layout` zobrazuje text s různými fonty a barvami, láme řádky a umožňuje uživateli text vybrat a zkopírovat:

```odin
if dvui.text_layout({}, {expand = .Horizontal}) {
	if dvui.button("Close", opts = {gravity_x = 1}) do close()
	dvui.text_add("Title\n", {font = title})
	dvui.text_add("Text can contain ")
	dvui.text_link("https://odin-lang.org", "links")
	dvui.text_addf(" and %v items.", count)
}
```

| Procedura | Použití |
|---|---|
| `text_add`, `text_addf` | Přidají text. Druhá ho formátuje jako `core:fmt`. |
| `text_click` | Vrátí také, zda uživatel na text klikl. |
| `text_hover` | Vrátí také, zda je nad textem myš a kde text je. |
| `text_tooltip` | Když je nad textem myš, zobrazí [tooltip](tooltips.md#část-textu). |
| `text_link` | Po kliknutí otevře URL ve webovém prohlížeči. |

- Z `Options` textu se použije jen font, barvy a téma. `color_fill` je pozadí textu.
- Widgety vytvořené před textem se umístí do rohů podle své `gravity` a text je obtéká.
- S `no_break_lines` končí řádky jen znakem nového řádku. Takový text vlož do `scroll_area` s `horizontal = .Auto`.
- Výběr si widget pamatuje sám. Když ho aplikace chce znát nebo měnit, předá vlastní `Text_Selection`.
- S `no_events` text nejde vybrat a kliknutí dostane widget pod ním, například buňka [tabulky](grids.md#kurzor).
- Pozice textu si widget pamatuje sám, i v `text_entry`. Po změně se znovu rozvrhnou jen řádky kolem ní, takže nevadí ani
  text s milionem znaků. Celý text se dál v každém snímku porovnává s předchozím, ale to je rychlé.
- Po změně šířky, fontu nebo měřítka se řádky rozvrhnou znovu. U 800 tisíc znaků to trvá desítky milisekund. Když se změní
  jen šířka, řádky, které nejsou zalomené, zůstanou.
- Řádek se rozvrhuje a kreslí vždy celý, proto je pomalý velmi dlouhý řádek, který se neláme. Například velký soubor bez
  konců řádků.
- Když se text v jednom snímku změní na více místech, rozvrhne se znovu všechno mezi první a poslední změnou.
- Text jde vybrat i [prstem](#výběr-prstem).

Klávesy popisuje [vstup](input.md#klávesnice). Příklad je
v [examples/text_layout](../../examples/text_layout/main.odin).

## Psaní textu

`text_entry` umožňuje uživateli text psát a upravovat. Text je ve `strings.Builder`, který vlastní aplikace:

```odin
name: strings.Builder

if dvui.text_entry(&name) do check(strings.to_string(name))
```

První výsledek říká, zda uživatel text změnil, druhý zda stiskl Enter:

```odin
if _, enter := dvui.text_entry(&name, {placeholder = "Name"}); enter {
	add(strings.to_string(name))
	strings.builder_reset(&name)
}
```

| Položka `Text_Entry_Init` | Význam |
|---|---|
| `placeholder` | Text zobrazený v prázdném poli. |
| `multiline` | Text může mít více řádků. Enter píše nový řádek, takže druhý výsledek je vždy `false`. |
| `break_lines` | Dlouhé řádky se lámou, jinak se text posouvá vodorovně. Jen s `multiline`. |
| `limit` | Největší počet bajtů. |
| `password_char` | Znak zobrazený místo všech ostatních, například `'•'`. Heslo nejde zkopírovat. |
| `selection` | Vlastní `Text_Selection`, když aplikace chce znát nebo měnit kurzor a výběr. |
| `allowed_characters` | Ostatní znaky se z psaného i vkládaného textu vynechají. |
| `space_after` | Volné místo u pravého okraje, například pro tlačítko. |
| `disabled` | Pole zešedne a uživatel v něm nemůže psát ani vybírat text. Více řádků jde dál posouvat. |

- Aplikace může text mezi snímky měnit. Paměť uvolní pomocí `strings.builder_destroy`.
- Prázdný builder použije `context.allocator`. Pole pevné velikosti vznikne pomocí `strings.builder_from_bytes`.
- Text, který se nevejde do limitu nebo do pole pevné velikosti, se při psaní i vkládání zkrátí.
- Výchozí velikost je jeden řádek se 14 písmeny M. Šířka na textu nezávisí. S `multiline` se pole zvyšuje podle textu,
  což omezí `max_size_content`.
- V jednom řádku se z vloženého textu odstraní znaky nového řádku.
- Znaky, které uživatel teprve skládá (mrtvé klávesy, čínština, japonština), jsou podtržené a v builderu ještě nejsou.
  Vestavěné fonty čínské a japonské znaky nemají, je potřeba [přidat vlastní](#vlastní-fonty).
- Změny jde vrátit po slovech. Historie se zahodí, když aplikace změní text jinak než pomocí
  [`text_entry_set`](dropdowns.md#našeptávač), když se pole přestane zobrazovat, a její
  nejstarší kroky, když přesáhne 1 MB. Pro heslo není.

Menu s texty na výběr přidá [`combo_box` nebo `suggestion`](dropdowns.md#combo-box).

Klávesy popisuje [vstup](input.md#klávesnice). Příklad je
v [examples/text_entry](../../examples/text_entry/main.odin).

## Výběr prstem

Na dotykové obrazovce fungují `text_layout` i `text_entry`:

- Podržení prstu na slově ho vybere. Když se pak stejný prst posune, vybírá další slova.
- Ťuknutí v `text_entry` přesune kurzor a v `text_layout` zruší výběr.
- Úchyty pod textem posouvají konce výběru nebo kurzor. Když je prst mimo viditelnou část, text se posouvá.
- Nabídka u výběru umí text vyjmout, zkopírovat, vložit a vybrat všechen. Ukazuje jen to, co jde právě udělat. Bez výběru
  ji zobrazí podržení prstu v `text_entry` nebo ťuknutí na úchyt kurzoru.
- Úchyty zmizí po stisknutí klávesy, použití myši nebo když widget přijde o fokus.

`Window.hold_duration` určuje, jak dlouho musí uživatel prst držet. `context_menu` kolem textu se prstem otevře jen mimo
text.

Bez dotykové obrazovky to jde vyzkoušet nastavením `mouse_is_finger` v backendu pro SDL3. Oba příklady pro to mají
zaškrtávátko.

## Psaní čísel a barev

`text_entry_number` pracuje přímo s číslem libovolného celočíselného nebo desetinného typu a `text_entry_color`
s `Color`:

```odin
if dvui.text_entry_number(&count, {min = 1, max = 100}) do resize_table(count)
dvui.text_entry_color(&background)
```

Výsledky jsou stejné jako u `text_entry`, jen první říká, zda se změnila hodnota. Mění se už během psaní, ale jen když
je text platný. Jinak hodnota zůstane a pole má červený rámeček. Důvod může aplikace zjistit:

```odin
status: dvui.Text_Entry_Status
dvui.text_entry_number(&count, {min = 1, max = 100, status_out = &status})
if status == .Too_Big do dvui.label("At most 100")
```

| `Text_Entry_Status` | Význam |
|---|---|
| `Valid` | Text jde použít. |
| `Empty` | Pole je prázdné. Po jeho opuštění se text znovu vytvoří z hodnoty. |
| `Invalid` | Text není číslo nebo barva. |
| `Too_Small`, `Too_Big` | Číslo je mimo meze nebo se nevejde do svého typu. |

- Když hodnotu změní aplikace, změní se i text.
- Desetinná čísla se píšou s tečkou. S čárkou, nebo s tečkou v celém čísle, je text neplatný. Písmena, mezery a další
  znaky, které k číslům nepatří, napsat nejde.
- `show_min_max` zobrazí v prázdném poli meze.
- Barvy se píšou jako `#rgb`, `#rgba`, `#rrggbb` nebo `#rrggbbaa`, i bez `#`. S `no_alpha` průhlednost zadat nejde.

Číslo jde měnit i tažením pomocí [`slider_entry`](input.md#posuvník-s-číslem) a barvu vybrat pomocí
[`color_picker`](input.md#výběr-barvy). Vše je v [examples/numbers](../../examples/numbers/main.odin).
