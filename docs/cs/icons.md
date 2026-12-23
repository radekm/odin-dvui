# Ikony

Ikony jsou vektorové obrázky ve formátu [TinyVG](https://tinyvg.tech) (`.tvg`). Jsou ostré v každé velikosti. Program je
obvykle obsahuje přímo v sobě:

```odin
TRASH :: #load("trash.tvg")

dvui.icon(TRASH)
if dvui.button_icon(TRASH) do remove()
if dvui.button_label_and_icon("Delete", TRASH, {icon_first = true}) do remove()
```

| Widget | Použití |
|---|---|
| `icon` | Jen zobrazí ikonu. |
| `button_icon` | Tlačítko s ikonou. Vrací, zda na něj uživatel klikl. |
| `button_label_and_icon` | Tlačítko s textem a ikonou vpravo, nebo vlevo s `icon_first`. |

Všechno z této stránky je v [examples/icons](../../examples/icons/main.odin).

## Kde ikony vzít

Odin DVUI žádné ikony neobsahuje. Soubory v `examples/icons` jsou jen ukázky, ale jde je použít pod stejnou licencí jako
knihovnu.

Soubory SVG převede například [svg2tvg](https://github.com/nat3Github/zig-lib-svg2tvg) nebo nástroje
z [TinyVG SDK](https://github.com/TinyVG/sdk). DVUI má jako soubory `.tvg` sadu Entypo. Její licence je CC BY-SA 4.0,
která vyžaduje uvedení autora.

## Velikost

- Bez `min_size_content` je ikona vysoká jako řádek textu.
- Když je šířka v `min_size_content` nula, dopočítá se z výšky: `min_size_content = dvui.Size{h = 32}`.
- U `button_icon` je to velikost ikony bez okraje tlačítka.
- Když je místa méně, než je velikost ikony, zmenší se celá a zachová si poměr stran. Její polohu v daném místě určuje
  gravitace.
- Když ikona díky `expand` dostane místa víc, roztáhne se. Poměr stran zachová `expand = .Ratio`.
- `tvg_size` vrací velikost ze souboru.

## Barvy

Ve výchozím stavu má celá ikona barvu textu. V tlačítkách se mění společně s textem.

```odin
dvui.icon(TRASH, opts = {color_text = dvui.RED})

// Barvy a přechody ze souboru.
dvui.icon(LOGO, {original_colors = true})

// Vlastní barvy nebo přechody výplní a čar.
fire := dvui.Gradient{stops = {{dvui.YELLOW, 0}, {dvui.RED, 1}}}
dvui.icon(LOGO, {fill_color = &fire, stroke_color = dvui.BLACK, stroke_width = 2})
```

- `fill_color` a `stroke_color` mají přednost před `original_colors`. `TRANSPARENT` výplně nebo čáry vynechá.
- `stroke_width` nahradí šířky všech čar. Jednotka je stejná jako v souboru.

## Kreslení bez widgetu

`render_icon` nakreslí ikonu do libovolného obdélníku. `rs` je jeho poloha v pixelech:

```odin
dvui.render_icon(TRASH, rs, dvui.RED)
```

## Rychlost

Trojúhelníky se počítají jen pro novou ikonu nebo když se změní její výška v pixelech. U běžné ikony to trvá méně než
0,1 ms. Snímek s 10 000 voláními `render_icon` trvá asi 5 ms a s 10 000 widgety `icon` asi 12 ms, obojí s `-o:speed` a
bez backendu. Trojúhelníky ikon, které se v předchozím snímku nekreslily, se zapomenou.

## Chyby

Poškozený soubor se nenakreslí a důvod se zapíše do `context.logger` i s místem, kde se ikona použila. Kreslit soubory
od uživatelů je tedy bezpečné. Nenakreslí se ani příliš složité soubory.

Tyto části formátu nejsou podporované:

- různá šířka čáry v jedné cestě, použije se šířka celé cesty,
- kódování barev `Custom`.
