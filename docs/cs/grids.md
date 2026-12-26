# Tabulky

K zarovnání widgetů ve formuláři slouží [`grid_layout`](widgets.md#grid-layout).

`grid` je tabulka se sloupci a řádky. Záhlaví zůstává nahoře a posouvá se jen vodorovně:

```odin
if dvui.grid({cols = 2, rows = len(people)}, {expand = .Both}) {
	if dvui.grid_header(0) do dvui.label("Name")
	if dvui.grid_header(1) do dvui.label("City")
	first, last := dvui.grid_rows()
	for row in first ..< last {
		if dvui.grid_cell(0, row) do dvui.label(people[row].name)
		if dvui.grid_cell(1, row) do dvui.label(people[row].city)
	}
}
```

- `grid_rows` vrací řádky, které je potřeba vytvořit. Volej ho až za záhlavím. Počet řádků pak rychlost neovlivňuje,
  ani když jich je milion.
- Když je mnoho sloupců, stejně funguje `grid_cols`. Jde použít i pro záhlaví.
- Buňky můžeš vytvářet v libovolném pořadí a některé vynechat. Záhlaví musí být před nimi, ale nemusí být žádné.
- Přímo v `grid` mohou být jen buňky a záhlaví. V buňce může být cokoliv, potomci se skládají pod sebe.
- Buňka nemá okraj ani pozadí, nastav je v `Options`. `gravity_x`, `gravity_y` a `rect` u ní nic nedělají a `expand`
  platí pro celý sloupec.
- `cols` nebo `rows` můžeš v malé tabulce vynechat, spočítají se podle vytvořených buněk. `grid_cols` a `grid_rows` je
  ale potřebují.
- Stejně jako [`scroll_area`](scrolling.md) chce být tabulka velká jako celý obsah. Polohu můžeš číst a měnit přes
  `info`.
- Tab přejde na všechna záhlaví najednou. Mezi widgety v nich se fokus přesouvá šipkami vlevo a vpravo.

Vše je v [examples/grids](../../examples/grids/main.odin).

## Velikosti

- Sloupec je široký jako nejširší buňka v době, kdy se poprvé objeví. Potom se jeho šířka sama nemění, aby sloupce při
  posouvání neskákaly.
- Řádek se zvětší, když to jeho buňky potřebují. Sám se zmenší, jen když se změní šířka sloupců.
- Neviditelné řádky mají nejčastější výšku. Když se po zobrazení ukáže, že jsou vyšší, viditelný obsah zůstane na
  místě.
- `grid_auto_size` velikosti zjistí znovu z buněk, které jsou právě vytvořené. Volej ho uvnitř `grid`, když si to
  uživatel přeje, nebo když se změní obsah, font nebo okraje. Podle parametru platí pro vše, jen pro sloupce
  (`.Cols`), nebo jen pro řádky (`.Rows`). Zapomene i šířky, které nastavil uživatel.
- Šířku buňky omezíš pomocí `max_size_content`. `text_layout` v ní pak zalomí řádky:

```odin
if dvui.grid_cell(2, row, opts = {max_size_content = dvui.Size{220, dvui.UNLIMITED}}) {
	if dvui.text_layout({}, {expand = .Horizontal, background = false}) do dvui.text_add(person.note)
}
```

## Šířka sloupců

Uživatel mění šířku sloupce tažením za pravý okraj záhlaví. S `fixed` v `Grid_Header_Init` to nejde:

```odin
if dvui.grid_header(0, {fixed = true}) do dvui.checkbox(&all)
```

Sloupce, ve kterých má nějaká buňka nebo záhlaví `expand = .Horizontal`, si rozdělí zbývající místo v poměru svých
šířek:

```odin
if dvui.grid_header(3, opts = {expand = .Horizontal}) do dvui.label("Description")
```

Sloupce, které se nevejdou, jde posouvat. Se `shrink` v `Grid_Init` se místo toho zmenší, kromě těch s `fixed`. Nejdřív
přijdou o místo sloupce, které uživatel rozšířil víc, než potřebuje jejich obsah. Až když to nestačí, zmenší se všechny
ve stejném poměru. Když je pak místa víc, původní šířky se vrátí. Pokud ale uživatel mezitím táhl za okraj, zůstanou
šířky, které přitom viděl.

Sloupce před taženým okrajem svou šířku nemění. Když sloupce vyplňují celou šířku tabulky, místo si vymění tažený
sloupec a ty za ním: nejdřív rozšířené, potom nejbližší. Okraj posledního sloupce proto v takové tabulce táhnout nejde.

## Řazení

`grid_sort_button` je tlačítko do záhlaví se šipkou, která ukazuje pořadí. Pořadí drží aplikace a data také řadí
aplikace, když tlačítko vrátí `true`:

```odin
sort: dvui.Grid_Sort // Musí existovat i v dalších snímcích.

if dvui.grid_header(0) {
	if dvui.grid_sort_button("Name", &sort) do sort_people(people, sort)
}
```

První kliknutí řadí od nejmenší hodnoty, další pořadí obrátí. Dokud je `sort.col` `nil`, řádky seřazené nejsou.

## Kurzor

Uživatel se v tabulce pohybuje kurzorem. Je vidět, když má tabulka fokus:

| Klávesa | Akce |
|---|---|
| Šipky | Přesunou kurzor na sousední buňku. |
| Page Up, Page Down | Přesunou ho o výšku viditelné části. |
| Home, End | Přesunou ho na začátek nebo konec řádku, s Ctrl na první nebo poslední buňku tabulky. |
| Tab, Shift+Tab | Přesunou ho na další nebo předchozí buňku. Za poslední buňkou fokus tabulku opustí. |
| Ctrl+Tab, Ctrl+Shift+Tab | Fokus opustí tabulku odkudkoliv. |

Na macOS je místo Home, End Cmd+šipka vlevo, vpravo a místo Ctrl+Home, Ctrl+End Cmd+šipka nahoru, dolů.

Když je v buňce s kurzorem widget, dostane fokus rovnou on, takže například mezerník změní `checkbox`. Tab projde
nejdřív všechny widgety v buňce. Widget s `tab_index` nula fokus takto nedostane. Naopak když uživatel klikne na widget
v buňce, kurzor se tam přesune.

`cursor_mode` v `Grid_Init` chování změní:

- `Cell` je výchozí.
- `Row` zvýrazní celý řádek. Fokus zůstává tabulce. Tab projde widgety v řádku a potom tabulku opustí. Home a End jdou
  na první a poslední řádek, šipky vlevo a vpravo posouvají obsah.
- `None` kurzor vypne. Šipky posouvají obsah a Tab prochází všechny widgety v tabulce.

`grid_activated` vrátí buňku, na kterou uživatel klikl nebo na které stiskl Enter či mezerník. Volej ho až za buňkami.
`grid_hovered` vrátí buňku pod myší, volej ho za záhlavím:

```odin
cursor: dvui.Grid_Pos // Musí existovat i v dalších snímcích.

if dvui.grid({cols = 2, rows = len(files), cursor = &cursor, cursor_mode = .Row}, {expand = .Both}) {
	first, last := dvui.grid_rows()
	hovered, is_hovered := dvui.grid_hovered()
	for row in first ..< last {
		o := dvui.Options{background = is_hovered && row == hovered.row, style = .Control}
		if dvui.grid_cell(0, row, opts = o) do dvui.label(files[row].name)
		if dvui.grid_cell(1, row, opts = o) do dvui.labelf("%v", files[row].size)
	}
	if cell, ok := dvui.grid_activated(); ok do open_file(files[cell.row])
}
```

- `cursor` předej, jen když ho aplikace chce znát nebo měnit. Po změně se tabulka posune, aby byl vidět. Když řádky
  ubydou, tabulka ho posune na poslední.
- Kliknutí a klávesy, které použije widget v buňce, `grid_activated` nehlásí. Patří k nim i výběr textu
  v `text_layout`, vypne ho [`no_events`](text.md#delší-texty).
- Posouvání obsahu kurzorem nehýbe. Další klávesa se k němu vrátí.
- Fokus tabulce dá `focus_set(dvui.tag_get("files").id)`, když má v `Options` `tag = "files"`.

## Výběr řádků

Se `select_rows` v `Grid_Init` může uživatel vybírat řádky. Které jsou vybrané, si pamatuje aplikace, takže výběr putuje
s daty i při řazení. `grid_selection_changed` vrátí, co uživatel udělal, a `grid_selection_apply` spočítá, zda je potom
řádek vybraný. Buňky vybraného řádku zvýrazní `selected` v `Grid_Cell_Init`:

```odin
if dvui.grid({cols = 2, rows = len(files), cursor_mode = .Row, select_rows = true}, {expand = .Both}) {
	first, last := dvui.grid_rows()
	for row in first ..< last {
		file := files[row]
		if dvui.grid_cell(0, row, {selected = file.selected}) do dvui.label(file.name)
		if dvui.grid_cell(1, row, {selected = file.selected}) do dvui.labelf("%v", file.size)
	}
	if changes, ok := dvui.grid_selection_changed(); ok {
		for &file, row in files do file.selected = dvui.grid_selection_apply(changes, row, file.selected)
	}
	if cell, ok := dvui.grid_activated(); ok do open_file(files[cell.row])
}
```

| Vstup | Akce |
|---|---|
| Kliknutí | Vybere jen tento řádek. Kliknutí na prázdné místo vedle buněk výběr zruší. |
| Ctrl+kliknutí | Přidá řádek k výběru, nebo ho odebere. |
| Shift+kliknutí | Vybere řádky od posledního, který uživatel vybral bez klávesy Shift. S Ctrl je přidá k výběru. |
| Šipky nahoru a dolů, Page Up, Page Down a další, které mění řádek | Vyberou řádek, na který se kurzor přesune. Se Shift výběr rozšíří. |
| Ctrl+šipka nahoru nebo dolů | Přesune kurzor a výběr nezmění. S klávesou Shift přidá řádky k výběru. |
| Mezerník | Přidá řádek s kurzorem k výběru, nebo ho odebere. Se Shift vybere řádky až k němu. |
| Ctrl+A | Vybere vše. |

Na macOS je místo Ctrl Cmd, kromě Ctrl+šipky. Tu může používat samotný systém.

- Kurzor je rámeček, protože vybrané řádky mají jeho obvyklou barvu. Bez fokusu tabulky je barva výběru světlejší.
- `grid_activated` hlásí jen dvojklik a Enter.
- Tab a pohyb v rámci řádku výběr nemění. Nemění ho ani kliknutí a klávesy, které použije widget v buňce. `checkbox`
  v buňce může měnit přímo `file.selected`.
- Prst vybere řádek ťuknutím. Více řádků jím vybrat nejde, k tomu slouží `checkbox`.
- `grid_selection_changed` volej v každém snímku až za buňkami. Změny platí pro pořadí řádků v tomto snímku.
- Když se data ukládají jinak, například jako rozsahy, použij přímo `kind`, `first` a `last` z `Grid_Selection_Change`.
- S `cursor_mode = .None` řádky vybírat nejde.

## Úprava textu v buňkách

`grid_editable` zobrazí v buňce text, který může uživatel změnit. Nový text vrátí, když ho uživatel potvrdí:

```odin
if dvui.grid_cell(0, row, {key = person.id}) {
	if name, ok := dvui.grid_editable(person.name); ok {
		delete(person.name)
		person.name = strings.clone(name) // Výsledek platí jen do konce snímku.
	}
}
if dvui.grid_cell(1, row, {key = person.id}) {
	age, ok := dvui.grid_editable(fmt.tprint(person.age), {limit = 3, allowed_characters = "0123456789"})
	if ok do person.age = strconv.parse_int(age, 10) or_else person.age
}
```

| Vstup | Akce |
|---|---|
| Kliknutí | Začne text upravovat. Se `select_rows` musí být dvojí. |
| Enter, F2 | Začnou upravovat text v buňce s kurzorem. |
| Psaní | Nahradí text novým. |
| Delete, Backspace | Smažou text, úprava nezačne. |

Během úpravy:

| Vstup | Akce |
|---|---|
| Enter, Shift+Enter | Potvrdí text a přesune kurzor na další nebo předchozí řádek. |
| Tab, Shift+Tab | Potvrdí ho a přejde na další nebo předchozí widget či buňku. |
| Šipky nahoru a dolů, Page Up, Page Down | Potvrdí ho a přesunou kurzor. Ve víceřádkovém textu se šipky pohybují v textu. |
| Escape | Vrátí původní text. |
| Ctrl+Enter (na macOS Cmd) | S `multiline` napíše nový řádek. |

- Text se potvrdí i tím, že uživatel klikne jinam nebo buňku odroluje.
- Když aplikace výsledek neuloží, vrátí se původní text. Tak jde odmítnout chybnou hodnotu.
- Text, který je stejný jako předtím, se nevrací.
- `multiline` v `Grid_Edit_Init` láme dlouhé řádky a řádek tabulky se podle potřeby zvýší. Šířku omez pomocí
  `max_size_content` buňky.
- S `cursor_mode = .Row` vybírá klávesnice celé řádky. Úpravu začne jen F2, a to ve sloupci, kam uživatel naposledy
  klikl, případně v prvním, který jde upravit. Enter dál aktivuje řádek a po úpravě kurzor nepřesune.
- S `cursor_mode = .None` text upravit nejde.
- Kliknutí a klávesy, které text upravují, `grid_activated` nehlásí.
- V buňce mohou být i jiné widgety. Když mohou dostat fokus, mají přednost, takže úpravu začne jen kliknutí nebo F2.

## Řádky, které mění pořadí

Fokus a další stav widgetů v buňkách patří číslu řádku. Když se řádky řadí nebo filtrují, předej v každé buňce klíč,
který řádek určuje. Stav pak putuje s ním:

```odin
if dvui.grid_cell(0, row, {key = person.id}) do dvui.checkbox(&person.selected)
```

Klíč může být libovolné číslo, ale každý řádek musí mít jiné. Všechny buňky v řádku musí mít stejné.

Výšky patří pozicím, ne klíčům, stejně jako začátek výběru pro Shift. Když mají řádky různou výšku nebo jdou vybírat,
zavolej po změně pořadí `grid_auto_size(.Rows)`. `grid_sort_button` to udělá sám.
