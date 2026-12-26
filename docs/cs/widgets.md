# Widgety a layout

## První widgety

```odin
if dvui.window_begin(&window) {
	if dvui.box({}, {expand = .Both, background = true, style = .Window}) {
		dvui.label("Hello!", opts = {gravity_x = 0.5})
		dvui.labelf("%v items", count)
	}
	wait = dvui.window_end(&window)
}
```

- Widgety se vytvářejí znovu v každém snímku. Co se má pamatovat, drží aplikace nebo [uložená data](#uložená-data).
- `box` skončí sám na konci bloku. Vždy se používá s `if`, jinak se program nepřeloží.
- Čekání na další snímek popisuje [vykreslování](rendering.md#snímek).

Všechny následující možnosti jsou v [examples/layout](../../examples/layout/main.odin) a
[examples/containers](../../examples/containers/main.odin).

| Widget | Použití |
|---|---|
| `box` | Skládá potomky pod sebe nebo vedle sebe. |
| `group_box` | Jako svislý `box`, ale s okrajem a nadpisem v něm. Je v [examples/controls](../../examples/controls/main.odin). |
| `overlay` | Každého potomka umístí do celé své plochy, takže se mohou překrývat. |
| `flexbox` | Skládá potomky vedle sebe a pokračuje na [novém řádku](#flexbox). |
| `grid_layout` | Zarovná potomky do [sloupců a řádků](#grid-layout), například ve formuláři. |
| `expander` | Nadpis, který [zobrazí nebo skryje](#expander) to, co je za ním. |
| `paned` | [Dvě části](#paned), mezi kterými je úchyt, který může uživatel táhnout. |
| `tabs` | [Karty](#tabs), kterými uživatel přepíná obsah. |
| `reorder` | Seznam, jehož položky může uživatel [přesouvat](#reorder). |
| `tree` | [Strom](#tree), jehož větve může uživatel rozbalit a sbalit. |
| `scale` | Svůj obsah [zvětší nebo zmenší](#scale). |
| `scroll_area` | Zobrazuje část obsahu a umožňuje ho [posouvat](scrolling.md). Je v [examples/scrolling](../../examples/scrolling/main.odin). |
| `cache_size` | Pamatuje si velikost svého obsahu, takže jsou [dlouhé seznamy](scrolling.md#řádky-s-různou-výškou) rychlé. |
| `grid` | [Tabulka](grids.md) se záhlavím a libovolným počtem řádků. |
| `plot` | [Graf](plots.md) s čárami a sloupci. |
| `label` | Text, může mít více řádků. |
| `labelf` | Jako `label`, ale text formátuje jako `core:fmt`. |
| `text_layout` | [Delší text](text.md#delší-texty) s různými fonty. Láme řádky a jde vybrat a zkopírovat. |
| `text_entry` | [Pole pro psaní textu](text.md#psaní-textu), i s více řádky nebo pro heslo. |
| `text_entry_number`, `text_entry_color` | [Pole pro psaní čísla nebo barvy](text.md#psaní-čísel-a-barev). |
| `dropdown`, `combo_box` | [Výběr z menu](dropdowns.md). |
| `tooltip` | [Nápověda k předchozímu widgetu](tooltips.md), když je nad ním myš. |
| `dialog`, `toast` | [Otázka nebo zpráva pro uživatele](dialogs.md). |
| `spacer` | Prázdné místo. |
| `separator` | Čára mezi widgety. |
| `floating_widget` | [Zobrazí své potomky nad ostatními widgety](subwindows.md). Je v [examples/subwindows](../../examples/subwindows/main.odin). |

Tlačítka a další ovládací prvky popisuje [vstup](input.md), ikony stránka [Ikony](icons.md) a obrázky stránka
[Obrázky](images.md).

## Nastavení

Widget má nejvýš dvě struktury s nastavením. První je jen pro daný druh widgetu, například `Box_Init`. Druhá je `Options`
a je pro všechny stejná.

```odin
dvui.box({dir = .Horizontal}, {expand = .Horizontal, margin = dvui.rect_all(4)})
dvui.label("Total", {align = {1, 0}}, {min_size_content = dvui.Size{80, 0}})
```

Nenastavená položka znamená výchozí hodnotu widgetu nebo tématu. Nula je skutečná nula, takže `margin = dvui.Rect{}`
zruší okraj, který by widget jinak měl.

| Položky | Význam |
|---|---|
| `expand` | Směr, ve kterém widget zabere volné místo. |
| `gravity_x`, `gravity_y` | Poloha ve volném místě, 0 je vlevo nebo nahoře, 1 vpravo nebo dole. |
| `margin`, `border`, `padding` | Okraje od vnějšího k vnitřnímu. |
| `min_size_content`, `max_size_content` | Meze velikosti bez okrajů. Neomezený rozměr je `UNLIMITED`. |
| `rect` | Pevná poloha v rodiči. Rodič pak s widgetem při skládání nepočítá. |
| `background`, `corners`, `box_shadow` | Vzhled pozadí. |
| `style`, `color_fill`, `color_text`, `color_border` | Barvy nebo [přechody](geometry-and-colors.md#barevné-přechody). `style` vybírá barvy z tématu. |
| `ninepatch_fill` | [Obrázek](images.md#ninepatch) přes pozadí. |
| `color_fill_hover`, `color_fill_press`, `color_text_hover`, `color_text_press` | Barvy pod myší a při stisknutí. |
| `font`, `rotation` | Text a jeho natočení. |
| `theme` | Jiné téma než má okno. |
| `id_extra` | Rozliší widgety vytvořené na stejném místě v kódu. |
| `tab_index` | Pořadí pro Tab, nula widget přeskočí. |
| `tag` | Jméno, podle kterého widget najde `tag_get`. |
| `data_out` | Kam zkopírovat `Widget_Data`, například kvůli ID nebo poloze widgetu. |

Vlastní výchozí hodnoty spojí s nastavením od volajícího `options_override`. `options_strip` nechá jen barvy, font,
natočení a téma, což se hodí pro widgety uvnitř jiného.

## Layout

`box` umisťuje potomky podle jejich nastavení:

- S gravitací 0 ve směru boxu je skládá od začátku, s gravitací 1 od konce.
- S gravitací mezi 0 a 1 je umístí do celého boxu, takže se mohou překrývat s ostatními.
- Zbylé místo rozdělí mezi potomky roztažené ve směru boxu. S `equal_space` dostanou všichni stejně místa.

Velikost potomků je známá až na konci boxu, proto se místo dělí podle předchozího snímku. Když se velikosti změní,
widgety si samy vyžádají další snímek. Nový widget se proto může na správné místo dostat až ve druhém snímku.

Přímo v okně se widgety skládají pod sebe. Widget roztažený na výšku tam musí být poslední.

### Flexbox

```odin
if dvui.flexbox({justify_content = .Start}, {expand = .Horizontal}) {
	for tag, i in tags do if dvui.button(tag, opts = {id_extra = i}) do remove(tag)
}
```

- Potomci mají svou nejmenší velikost, jejich `expand` a gravitaci `flexbox` ignoruje.
- Všechny řádky dohromady jsou uprostřed. `.Start` je posune doleva.
- S `border_collapse` se potomci překrývají o zadanou vzdálenost, takže mohou mít společný okraj.
- Řádek a sloupec potomka zjistíš tak, že použiješ `flexbox_begin` a uvnitř potomka přečteš `row` a `col`.

### Grid layout

`grid_layout` zarovná potomky do sloupců a řádků, například ve formuláři:

```odin
if dvui.grid_layout({cols = 2}, {expand = .Horizontal}) {
	dvui.grid_layout_span()
	dvui.label("Contact", opts = {font = theme.font_heading})

	dvui.label("Name", opts = {gravity_y = 0.5})
	dvui.text_entry(&name, opts = {expand = .Horizontal})

	dvui.spacer() // Prázdná buňka.
	dvui.checkbox(&agree, "I agree")
}
```

- Každý potomek je jedna buňka. Po posledním sloupci začne další řádek. Víc widgetů v jedné buňce spoj pomocí `box`.
- Sloupce a řádky jsou velké jako jejich největší potomek. Menšího potomka v buňce umístí `expand` a gravitace.
- Sloupce, ve kterých má nějaký potomek `expand = .Horizontal`, si rozdělí zbývající šířku v poměru svých velikostí.
  Řádky totéž dělají s `.Vertical`.
- Když není dost místa, zmenší se nejdřív sloupce a řádky s `expand`. Potom se ve stejném poměru zúží všechny sloupce
  a sníží se poslední řádky. Pokud může být `grid_layout` vyšší než okno, vlož ho do `scroll_area`.
- `grid_layout_span(2)` před potomkem způsobí, že potomek zabere dva sloupce. Bez čísla zabere všechny do konce řádku.
  Když sloupce nestačí, potomek začne nový řádek. `expand` takového potomka jeho sloupce neroztáhne.
- Potomek s `rect` není buňka.

Pro tabulku se záhlavím, mnoha řádky nebo buňkami, které jdou vybrat, slouží [`grid`](grids.md).

### Expander

```odin
if dvui.expander("Details", opts = {expand = .Horizontal}) {
	dvui.label("Size: 10 kB")
}
```

`expander` je jen nadpis. Obsah patří do stejného rodiče jako nadpis a vytváří se, jen když je rozbalený. Jestli je
rozbalený, si pamatuje widget. Když to chce aplikace vědět nebo měnit, nastaví `expanded` na svou proměnnou.

### Paned

```odin
if dvui.paned({collapsed_size = 400, pane = &pane}, {expand = .Both}) {
	if dvui.paned_first() {
		if dvui.button("Settings") do pane = .Second
	}
	if dvui.paned_second() {
		if dvui.paned_collapsed() {
			if dvui.button("Back") do pane = .First
		}
		dvui.label("Settings")
	}
}
```

- První část je vlevo, s `vertical` nahoře. Potomci se v každé části skládají pod sebe.
- `paned` si nevyhradí místo pro obě části, proto ho roztáhni nebo nastav `min_size_content`.
- Uživatel tažením mění poměr mezi 0 a 1. Když ho chce aplikace vědět nebo měnit, nastaví `ratio` na svou proměnnou.
  Plynule ho změní `paned_animate_ratio`. Počáteční poměr je `default_ratio`.
- Když je `paned` menší než `collapsed_size`, zobrazí jen jednu část. Kterou, říká `pane`, bez něj je to ta větší. Poměr
  se nezmění, takže je po návratu dost velkého místa stejný jako předtím.
- S `autofit` má první část na začátku velikost svého obsahu. Kdykoliv později to zopakuje `paned_autofit`.
- Úchyt je vidět, jen když je nad ním myš. S `handle_show_distance` se objeví, už když je myš blízko.
- Když uživatel tažením jednu část skryje, mezera s úchytem zůstane u okraje. Zmizí, jen když je `paned` sbalené.
- Část, která není vidět, se nevytváří, takže widgety v ní zapomenou svůj stav.

`paned_collapsed`, `paned_animate_ratio` a `paned_autofit` se týkají nejbližšího `paned` kolem.

### Tabs

```odin
if dvui.tabs({}, {expand = .Horizontal}) {
	if dvui.tab(page == .Colors, "Colors") do page = .Colors
	if dvui.tab(page == .Fonts, "Fonts") do page = .Fonts
}
switch page {
case .Colors:
	color_settings()
case .Fonts:
	font_settings()
}
```

- Která karta je aktivní, si pamatuje aplikace. `tab` vrátí `true`, když ji uživatel vybral kliknutím nebo šipkou.
- Tab přejde na všechny karty najednou, a to na aktivní.
- S `vertical` jsou karty pod sebou. Patří pak do vodorovného boxu vlevo od obsahu.
- Karty, které se nevejdou, jde posouvat. Když se aktivní karta změní, sama se posune tak, aby byla vidět.

S `open` má karta křížek, který proměnnou nastaví na `false`. Totéž udělá prostřední tlačítko myši a klávesa Delete
na kartě s fokusem. Kartu odstraní aplikace, takže se předtím může zeptat na uložení:

```odin
closed := -1
if dvui.tabs({}, {expand = .Horizontal}) {
	for file, i in files {
		open := true
		if dvui.tab(active == i, file.name, {open = &open}, {id_extra = file.number}) do active = i
		if !open do closed = i
	}
}
if closed != -1 {
	ordered_remove(&files, closed)
	if active > closed || active == len(files) do active -= 1
}
```

`id_extra` má patřit souboru, ne pozici, aby si karty po zavření jedné z nich neprohodily stav. Když měla zavřená
karta fokus, dostane ho nová aktivní.

Kartu s jiným obsahem než textem vytvoří `tab_begin` a `tab_end`. Potomci jsou vedle sebe a mohou to být i tlačítka:

```odin
t := dvui.tab_begin(page == .Colors)
dvui.icon(palette, opts = t.content_options)
dvui.label("Colors", opts = t.content_options)
if dvui.tab_end(t) do page = .Colors
```

### Reorder

```odin
move: dvui.Reorder_Move
if dvui.reorder(&move) {
	for item in items {
		if dvui.reorder_item({dir = .Horizontal}, {id_extra = item.number, expand = .Horizontal, background = true}) {
			dvui.reorder_handle()
			dvui.label(item.name)
		}
	}
}
dvui.reorder_slice(items[:], move)
```

- Uživatel táhne položku za `reorder_handle`, který může být kdekoliv v ní. Jeho tři čáry nahradí `icon`.
- `move` je ve většině snímků nulové. Po puštění položky na jiném místě je ve `from` její původní pozice a v `to` nová.
  Pořadí změní aplikace až za blokem, například pomocí `reorder_slice`.
- `id_extra` má patřit položce, ne pozici, jinak si položky prohodí stav.
- Tažená položka je nad ostatními widgety, proto jí nastav pozadí.
- Položka puštěná úplně mimo `reorder` zůstane, kde byla.
- Tažení k okraji `scroll_area` ji posouvá. Může být kolem `reorder` i uvnitř.

Položky jsou pod sebou. Pro jiné rozložení je všechny vlož do jednoho `box` nebo `flexbox`:

```odin
if dvui.reorder(&move) {
	if dvui.flexbox({}, {expand = .Horizontal}) {
		for item in items do item_widgets(item)
	}
}
```

Mezi více seznamy jde položky přesouvat uvnitř `reorder_group`. Místo `reorder` je v něm `reorder_list`:

```odin
move: dvui.Reorder_Group_Move
if dvui.reorder_group(&move) {
	for column, i in columns {
		if dvui.reorder_list({id_extra = i, min_size_content = dvui.Size{150, 200}}) {
			for card in column.cards do card_widgets(card)
		}
	}
}
dvui.reorder_dynamic(&columns[move.from_list].cards, &columns[move.to_list].cards, move)
```

- Seznamy jsou číslované v pořadí, v jakém vznikly. Skupina nemění layout a seznamy mohou být i v různých plovoucích
  oknech.
- Seznamům nastav nejmenší velikost, jinak do prázdného nepůjde nic pustit.
- Položka dostane v novém seznamu nové ID, takže její widgety ztratí stav, který nedrží aplikace.
- Seznam, který je vždy prázdný, může sloužit třeba jako koš. Aplikace pak položku místo přesunutí smaže.

### Tree

```odin
if dvui.tree({}, {expand = .Horizontal}) {
	if dvui.tree_branch("Documents", {default_expanded = true}) {
		if dvui.tree_leaf("Notes") do open_notes()
		if dvui.tree_leaf("Letter") do open_letter()
	}
	if dvui.tree_leaf("Trash") do open_trash()
}
```

- Blok `tree_branch` se vytváří, jen když je větev rozbalená. `tree_leaf` vrátí `true`, když na něj uživatel klikl.
- Které větve jsou rozbalené, si pamatuje strom, i uvnitř sbalené větve. Zapomene to, když se strom nezobrazí. Když to
  chce aplikace vědět nebo měnit, nastaví `expanded` na svou proměnnou.
- Klávesa Tab přejde na celý strom najednou. Šipky nahoru a dolů přecházejí mezi řádky. Šipka doprava větev rozbalí
  nebo do ní vstoupí, šipka doleva ji sbalí nebo přejde na nadřazenou větev. Enter a mezerník fungují jako kliknutí.
- `content` v `Tree_Init` je nastavení boxů s potomky, například čára vlevo pomocí `border = dvui.Rect{x = 1}`. Levý
  `margin` je odsazení.
- `duration` je doba rozbalování. Sbalení trvá polovinu.
- S `buttons` vypadají řádky jako tlačítka a šipky mají vpravo, stejně jako v příkladech DVUI.

Řádky mohou mít vlevo [ikony](icons.md). Co je vybrané, si pamatuje aplikace:

```odin
init := dvui.Tree_Branch_Init {
	icon          = #load("folder.tvg"),
	icon_expanded = #load("folder_open.tvg"),
	icon_init     = {fill_color = dvui.Color{0xe0, 0xa0, 0x30, 0xff}},
}
if dvui.tree_branch("Documents", init) {
	if dvui.tree_leaf("Notes", {icon = #load("document.tvg"), selected = selected == .Notes}) do selected = .Notes
}
```

Libovolně hluboká data zobrazí procedura, která volá sama sebe:

```odin
folder_rows :: proc(folder: ^Folder) {
	for child in folder.folders {
		if dvui.tree_branch(child.name, opts = {id_extra = child.number}) do folder_rows(child)
	}
	for file in folder.files {
		if dvui.tree_leaf(file.name, opts = {id_extra = file.number}) do open(file)
	}
}
```

`tree_branch_begin` a `tree_leaf_begin` vytvoří řádek s jiným obsahem než textem. Potomci jsou vedle sebe a mohou to
být i tlačítka:

```odin
b := dvui.tree_branch_begin()
dvui.checkbox(&selected, "Documents", opts = b.row.content_options)
if dvui.tree_branch_content(b) {
	if dvui.tree_leaf("Notes") do open_notes()
}
dvui.tree_branch_end(b)
```

- `b.clicked` říká, zda uživatel na řádek klikl, například kvůli jeho vybrání. Je známé po `tree_branch_content`.
- Šipka a ikona jsou před obsahem. `no_arrow` šipku skryje, například u prázdné větve, a její místo zůstane.
- `tree_leaf_end` vrátí, zda uživatel na list klikl.

Řádky s `drag_value` může uživatel přesouvat. `tree_drop` se volá až za všemi řádky a výsledek vrátí jednou, když
uživatel něco pustí. Data pak změní aplikace:

```odin
entry_rows :: proc(outer: ^Entry) {
	for entry in outer.children {
		opts := dvui.Options{id_extra = entry.number}
		if entry.folder {
			init := dvui.Tree_Branch_Init{expanded = &entry.expanded, drag_value = entry}
			if dvui.tree_branch(entry.name, init, opts) do entry_rows(entry)
		} else {
			dvui.tree_leaf(entry.name, {drag_value = entry}, opts)
		}
	}
}

if dvui.tree() {
	entry_rows(root)
	if drop, ok := dvui.tree_drop(^Entry); ok do move_entry(drop.value, drop.target, drop.place)
}
```

- `value` je `drag_value` taženého řádku a `target` patří řádku, na který ho uživatel pustil. `place` říká, zda má být
  před ním (`.Before`), za ním (`.After`), nebo v něm (`.Into`).
- `target` je `nil`, když uživatel hodnotu pustil do samotného stromu. Stává se to v prázdném stromu a s `only_into`.
- Hodnota se zkopíruje na začátku tažení. Použij ukazatel nebo číslo, které řádek určuje. Všechny řádky musí mít stejný
  typ, víc druhů řádků může být v unionu.
- Okraje větve jsou místa před ní a za ní, střed je uvnitř ní. Pod řádkem rozbalené větve je místo před jejím prvním
  potomkem. Místo za rozbalenou větví je pod jejím posledním řádkem, když je myš víc vlevo než tento řádek.
- Podržení hodnoty nad sbalenou větví ji za půl sekundy rozbalí. Tažení k okraji `scroll_area` ji posouvá.
- Větev nejde přesunout do ní samotné. Když by řádek zůstal na stejném místě, `tree_drop` nic nevrátí.
- `only_into` v `tree_drop` je pro řádky, které jsou seřazené. Hodnota jde jen do větví. Nad listem jde do větve, ve
  které list je.
- Přesunutý řádek dostane v jiné větvi nové ID. Nastav `expanded`, jinak větev zapomene, že byla rozbalená.
- Do vypnuté větve nejde nic pustit. Řádky bez `drag_value` nejsou cílem.
- Prst musí řádek nejdřív podržet, protože jeho pohyb posouvá obsah.

Je to stejné přetahování jako [mezi widgety](input.md#přetahování-mezi-widgety). Řádky jde pustit i na `drop_target` nebo do jiného stromu
a do stromu hodnoty z `drag_source`. Vedle myši se zobrazí text a ikona řádku. Řádky s jiným obsahem mohou zobrazit
cokoliv:

```odin
if b.row.dragged {
	if dvui.drag_image() do dvui.label(entry.name)
}
```

Celá ukázka včetně přesunutí v datech je v [examples/containers](../../examples/containers/main.odin).

### Scale

```odin
if dvui.scale(1.5, {expand = .Both}) {
	dvui.label("Large")
}
```

Potomci se skládají pod sebe. Měřítko platí i pro menu a plovoucí okna vytvořená uvnitř. Poloha plovoucího okna je dál
v jednotkách okna operačního systému. Velikost celého GUI mění [`Window.zoom`](rendering.md#snímek).

## ID widgetů

Widget se pozná podle rodiče, místa v kódu a `id_extra`. V cyklu proto nastav `id_extra`:

```odin
for item, i in items do dvui.label(item.name, opts = {id_extra = i})
```

Když na něj zapomeneš, zapíše se chyba do logu a widgety se zvýrazní červeně. Každý má i tak vlastní ID a vlastní data.

ID widgetu, který v některém snímku chybí, zanikne a už se nepoužije. Po návratu dostane widget jiné.

Procedura, která obaluje jiné widgety, má předávat místo, odkud byla zavolána:

```odin
title :: proc(text: string, loc := #caller_location) {
	dvui.label(text, opts = {font = dvui.current_window().theme.font_title}, loc = loc)
}
```

Když taková procedura vytváří víc widgetů a volá se v cyklu, dá jim různá ID `virtual_parent`. Layout nemění:

```odin
for person, i in people {
	if dvui.virtual_parent({id_extra = i}) do person_widgets(person)
}
```

## Uložená data

Hodnoty se ukládají pod ID widgetu a jménem:

```odin
id := dvui.id_get()
count := dvui.data_get_ptr_default(id, "count", 0)
count^ += 1
```

- `data_get` a `data_set` hodnotu kopírují, `data_get_ptr` a `data_get_ptr_default` vrací ukazatel platný do konce snímku.
- `data_get_slice` a `data_set_slice` ukládají prvky pole.
- Hodnota, kterou nikdo celý snímek nepoužil, zanikne. Zabrání tomu `data_retain`, widget si pak nechá i své ID.
- Paměť, na kterou hodnota ukazuje, se neuvolňuje.
- Typ musí být při čtení stejný jako při uložení, jinak program skončí chybou.

## Téma

Barvy, fonty a rohy bere widget z `Window.theme`. Nové okno má `theme_adwaita_light` nebo `theme_adwaita_dark` podle
nastavení operačního systému. Jiné téma nastav mezi snímky:

```odin
window.theme = dvui.theme_dracula
```

- `builtin_themes` obsahuje všechna témata i s názvy, takže si z nich může vybrat uživatel. Ukazuje je
  [examples/themes](../../examples/themes/main.odin).
- `theme_windows_98` kreslí ovládací prvky pomocí [ninepatch](images.md#ninepatch). Vlastní téma je může mít v `styles`
  také.
- Aby okno sledovalo změny v operačním systému, nastav před každým snímkem `window.theme = dvui.theme_system(&window)`.

Téma jde upravit:

```odin
window.theme.corner = {.Round, 8, 8}
window.theme.styles[.Control] = {fill = dvui.Color{0xd0, 0xe0, 0xf0, 0xff}}
```

Nenastavené barvy pod myší a při stisknutí se odvodí z `fill`. Jsou tmavší, v tématu s `dark` světlejší.

## Vlastní widgety

Nejjednodušší je složit widget z existujících. Když blok pro `box` nestačí, použij `box_begin` a `box_end`:

```odin
panel :: proc(title: string, loc := #caller_location) -> ^dvui.Box_Widget {
	box := dvui.box_begin({}, {border = dvui.rect_all(1), background = true}, loc)
	dvui.label(title)
	return box
}

box := panel("Settings")
defer dvui.box_end(box)
```

Úplně nový widget používá `Widget_Data`:

```odin
color_swatch :: proc(color: dvui.Color, opts: dvui.Options = {}, loc := #caller_location) {
	defaults := dvui.Options{name = "Color swatch", min_size_content = dvui.Size{16, 16}}
	wd := dvui.widget_init(dvui.options_override(defaults, opts), loc = loc)
	dvui.widget_register(&wd)
	dvui.widget_draw_background(&wd)
	dvui.rect_fill(dvui.widget_rect_scale(&wd, .Content).r, {}, color)
	dvui.widget_finish(&wd)
}
```

Widget s potomky navíc potřebuje `Widget_Procs`, `parent_set` a `parent_reset`. Příkladem je [box.odin](../../dvui/box.odin).
