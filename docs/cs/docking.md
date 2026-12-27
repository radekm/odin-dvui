# Docking

`dock` rozdělí své místo mezi panely. Uživatel může měnit velikosti skupin, vybírat panely pomocí karet, zavírat je
a přesouvat myší:

```odin
layout: dvui.Dock_Layout
dvui.dock_add(&layout, "editor")
dvui.dock_add(&layout, "files", .Left, size = 0.2)
dvui.dock_add(&layout, "console", .Bottom, "editor", 0.3)
```

```odin
if dvui.dock(&layout, opts = {expand = .Both}) {
	for panel in dvui.dock_panels() {
		switch panel {
		case "files":
			file_list()
		case "editor":
			editor()
		case "console":
			console()
		}
	}
}
```

- Panel je určený jménem, kterým může být libovolný text, například cesta k souboru.
- `dock_panels` prochází zobrazené panely, z každé skupiny jeden. Widgety v cyklu patří do panelu.
- Velikost `dock` nezávisí na panelech, proto ho roztáhni nebo mu nastav velikost.
- Když se panel přesune jinam v rozložení, widgety v něm si nechají stav i fokus. Když se vybere jiná karta, widgety ve
  skrytém panelu svůj stav zapomenou, stejně jako u [`tabs`](widgets.md#tabs).

Vše je v [examples/docking](../../examples/docking/main.odin).

## Přesouvání panelů

Uživatel panel přesune tažením za kartu. Prst musí na kartě nejdřív chvíli podržet. Místo, kde by panel byl, se zvýrazní:

- U kraje skupiny dostane panel její polovinu.
- Uprostřed skupiny se z něj stane její poslední karta, v řádku s kartami půjde na zvolenou pozici.
- U kraje celého `dock` dostane polovinu všeho.
- Uprostřed své vlastní skupiny nebo mimo `dock` se z něj stane plovoucí panel.

Plovoucí skupina je [plovoucí okno](subwindows.md) s kartami:

- Uživatel ji přesouvá za prázdné místo v řádku s kartami. Když má jen jednu kartu, přesouvá se i za ni a jde znovu
  zadokovat.
- Může v ní být víc panelů, ale nejde rozdělit na části.
- Plovoucí okna zůstávají uvnitř okna operačního systému. Zobrazují se jen společně s `dock`.

## Rozložení

`Dock_Layout` patří aplikaci a ta ho může kdykoliv změnit. Když to udělá v cyklu přes panely, zbytek snímku použije
původní rozložení.

| Procedura | Co dělá |
|---|---|
| `dock_add` | Přidá panel vedle jiného (`Left`, `Right`, `Top`, `Bottom`) nebo do jeho skupiny (`Tab` jako poslední, `Tab_Before` těsně před ten druhý). Panel, který už v rozložení je, přesune |
| `dock_float` | Zobrazí panel ve vlastním plovoucím okně. Bez obdélníku bude okno vystředěné. Panel, který už v rozložení je, přesune |
| `dock_remove` | Odebere panel. Místo prázdné skupiny dostane její soused |
| `dock_show` | Vybere kartu panelu a jeho plovoucí okno přenese nad ostatní. Vrátí `false`, když panel v rozložení není |
| `dock_contains` | Zda je panel v rozložení |
| `dock_repair` | Opraví poškozené rozložení |
| `dock_destroy` | Uvolní paměť, rozložení je pak prázdné |

Skupina je buď v `nodes`, nebo ve `floating`. Rozložení je prázdné, když je prázdné obojí.

Bez `next_to`, nebo když tam takový panel není, dá `dock_add` panel vedle všech ostatních. Zobrazení panelu, který mohl
uživatel zavřít, tedy vypadá takto:

```odin
if !dvui.dock_show(&layout, "console") do dvui.dock_add(&layout, "console", .Bottom, "editor", 0.3)
```

## Nastavení

`panels` v `Dock_Init` popisuje panely, které aplikace má. Ty, které tam nejsou, se z rozložení odeberou. Bez `panels`
je povolené libovolné jméno.

```odin
panels := [?]dvui.Dock_Panel {
	{name = "files", title = "Files", icon = FOLDER_ICON},
	{name = "editor", title = "Editor", no_close = true},
	{name = "notes.txt", open = &notes_open},
}
changed: bool
init := dvui.Dock_Init {
	panels  = panels[:],
	changed = &changed,
	group   = {border = dvui.rect_all(1)},
}
```

- Karta má křížek, pokud nemá `no_close`. Zavře ji i prostřední tlačítko myši a klávesa Delete na kartě s fokusem.
- Zavření odebere panel z rozložení. Když má panel `open`, zavření ho jen nastaví na `false`. Aplikace se pak může
  zeptat na uložení a `dock_remove` zavolat později.
- `changed` se nastaví na `true`, když uživatel rozložení změní. Při tažení úchytu nebo plovoucího okna se nastaví
  v každém snímku, ve kterém se něco změnilo.
- `group` je nastavení boxu kolem karet a obsahu, `tab` je nastavení každé karty.
- `handle_size` a `handle_margin` mění mezeru mezi skupinami. Úchyt je vidět, když je nad ním myš.

`dock_header` přidá widgety na konec řádku s kartami. Patří zobrazenému panelu:

```odin
for panel in dvui.dock_panels() {
	if panel == "console" {
		if dvui.dock_header() {
			if dvui.button("Clear") do clear_console()
		}
	}
	...
}
```

## Uložení

`Dock_Layout` obsahuje jen obyčejné hodnoty, takže ho umí uložit `core:encoding/json`, i jako součást jiných nastavení:

```odin
data, err := json.marshal(layout)
```

```odin
err := json.unmarshal(data, &layout)
dvui.dock_repair(&layout, panels[:])
if len(layout.nodes) == 0 && len(layout.floating) == 0 do default_layout(&layout)
```

`dock` rozložení opraví v každém snímku. Volat `dock_repair` je potřeba, jen když chce aplikace zjistit, zda se nějaký
panel načetl. Odebere neznámé a opakované panely, prázdné skupiny a uzly, které nepatří do stromu. Část rozložení se
může načíst i z poškozeného souboru. Před načtením do existujícího rozložení zavolej `dock_destroy`.

### Nedůvěryhodné soubory

Knihovna sama žádné soubory nečte ani nezapisuje. Když může soubor s rozložením změnit někdo cizí, udělej před
zobrazením dvě věci, aby soubor nemohl aplikaci zpomalit nebo jí vyčerpat paměť:

- Omez velikost souboru ještě před `json.unmarshal`. Běžné rozložení má pár kilobajtů, takže 1 MB bohatě stačí.
- Nastav `panels` v `Dock_Init`. Zobrazí se pak jen panely, které aplikace zná, každý nejvýš jednou. Bez toho `dock`
  vytvoří každý panel ze souboru, i kdyby jich bylo sto tisíc.

Špatná čísla nevadí: `ratio` se omezí na rozsah 0 až 1 a `active` na existující panely. S `ratio` 0 nebo 1 může mít
skupina nulovou velikost. Uživatel ji zvětší úchytem, který zůstává u okraje. Část plovoucího okna, za kterou jde
přesunout, zůstává vždy vidět a okno není nikdy větší než okno operačního systému. Obdélník s hodnotami, které nejsou
konečné, se nahradí výchozím.

[examples/docking](../../examples/docking/main.odin) dělá obojí.
