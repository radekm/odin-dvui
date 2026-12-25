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
- Buňka nemá okraj ani pozadí, nastav je v `Options`. `expand`, `gravity_x`, `gravity_y` a `rect` u ní nic nedělají.
- `cols` nebo `rows` můžeš v malé tabulce vynechat, spočítají se podle vytvořených buněk. `grid_cols` a `grid_rows` je
  ale potřebují.
- Stejně jako [`scroll_area`](scrolling.md) chce být tabulka velká jako celý obsah. Polohu můžeš číst a měnit přes
  `info`.

Vše je v [examples/grids](../../examples/grids/main.odin).

## Velikosti

- Sloupec je široký jako nejširší buňka v době, kdy se poprvé objeví. Potom se jeho šířka sama nemění, aby sloupce při
  posouvání neskákaly.
- Řádek se zvětší, když to jeho buňky potřebují. Sám se nezmenší.
- Neviditelné řádky mají nejčastější výšku. Když se po zobrazení ukáže, že jsou vyšší, viditelný obsah zůstane na
  místě.
- `grid_auto_size` velikosti zjistí znovu z buněk, které jsou právě vytvořené. Volej ho uvnitř `grid`, když si to
  uživatel přeje, nebo když se změní obsah, font nebo okraje. Podle parametru platí pro vše, jen pro sloupce
  (`.Cols`), nebo jen pro řádky (`.Rows`).
- Šířku buňky omezíš pomocí `max_size_content`. `text_layout` v ní pak zalomí řádky:

```odin
if dvui.grid_cell(2, row, opts = {max_size_content = dvui.Size{220, dvui.UNLIMITED}}) {
	if dvui.text_layout({}, {expand = .Horizontal, background = false}) do dvui.text_add(person.note)
}
```

## Řádky, které mění pořadí

Fokus a další stav widgetů v buňkách patří číslu řádku. Když se řádky řadí nebo filtrují, předej v každé buňce klíč,
který řádek určuje. Stav pak putuje s ním:

```odin
if dvui.grid_cell(0, row, {key = person.id}) do dvui.checkbox(&person.selected)
```

Klíč může být libovolné číslo, ale každý řádek musí mít jiné. Všechny buňky v řádku musí mít stejné.

Výšky patří pozicím, ne klíčům. Když mají řádky různou výšku, zavolej po seřazení `grid_auto_size(.Rows)`.
