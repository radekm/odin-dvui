# Tabulky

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

## Řádky, které mění pořadí

Fokus a další stav widgetů v buňkách patří číslu řádku. Když se řádky řadí nebo filtrují, předej v každé buňce klíč,
který řádek určuje. Stav pak putuje s ním:

```odin
if dvui.grid_cell(0, row, {key = person.id}) do dvui.checkbox(&person.selected)
```

Klíč může být libovolné číslo, ale každý řádek musí mít jiné. Všechny buňky v řádku musí mít stejné.

Výšky patří pozicím, ne klíčům. Když mají řádky různou výšku, zavolej po změně pořadí `grid_auto_size(.Rows)`.
`grid_sort_button` to udělá sám.
