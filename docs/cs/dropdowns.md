# Rozbalovací seznamy a vyskakovací okna

Vše zde popsané ukazuje [examples/dropdowns](../../examples/dropdowns/main.odin).

## Rozbalovací seznam

`dropdown` zobrazuje vybraný text. Po kliknutí si uživatel z menu vybere jiný:

```odin
if dvui.dropdown(&size, {"Small", "Medium", "Large"}) do resize()
```

- Volba je index libovolného celočíselného typu. Výsledek říká, zda se změnila.
- Když je volba `Maybe`, `nil` znamená, že není vybráno nic. Uživatel se k tomu může vrátit první položkou, pokud není
  nastavené `no_clear`. Text pro tento stav je `placeholder`.
- Index mimo zadané texty se zobrazí, jako by nebylo vybráno nic.

`dropdown_enum` pracuje přímo s výčtem nebo s `Maybe` s ním:

```odin
dvui.dropdown_enum(&align)
dvui.dropdown_enum(&quality, {names = {"Nízká", "Vysoká"}})
```

Zobrazuje jména z výčtu s mezerami místo podtržítek. Jiná jména se předají v `names` v pořadí podle výčtu.

## Rozbalovací seznam s menu

Blok `dropdown_menu` je [menu](menus.md), takže položky mohou mít ikony nebo být vypnuté:

```odin
if dvui.dropdown_menu(tools[current].name) {
	for tool, i in tools {
		if dvui.menu_item(tool.name, {icon = tool.icon, selected = i == current}, {id_extra = i}) do current = i
	}
}
```

`selected` označuje současnou volbu. Menu se otevře tak, aby tato položka byla přes rozbalovací seznam.

Rozbalovací seznam s jiným obsahem než textem vytvoří `dropdown_begin`, `dropdown_open` a `dropdown_end`:

```odin
d := dvui.dropdown_begin()
color_sample(color)
dvui.label("Color", opts = d.content_options)
if dvui.dropdown_open(d) {
	if dvui.menu_item("Red") do color = dvui.RED
}
dvui.dropdown_end(d)
```

## Combo box

`combo_box` je [`text_entry`](text.md#psaní-textu) s tlačítkem, které zobrazí texty na výběr. Uživatel může napsat i
jakýkoliv jiný text:

```odin
if dvui.combo_box(&font_size, {"10", "12", "14"}) do update_font(strings.to_string(font_size))
```

- Výsledky jsou stejné jako u `text_entry`. Změnou textu je i výběr z menu.
- `entry` v `Combo_Box_Init` obsahuje nastavení textu, například `{entry = {placeholder = "Size"}}`.
- Do `chosen_out` se uloží index textu, který uživatel právě vybral.
- Psaní menu neotevře. Menu vždy obsahuje všechny zadané texty.

## Našeptávač

`suggestion` přidá k libovolnému `text_entry` menu, které pomáhá při psaní. Co v něm je, určuje aplikace:

```odin
entry: dvui.Widget_Data
dvui.text_entry(&city, opts = {data_out = &entry})
if dvui.suggestion(&entry) {
	for name, i in cities {
		if !strings.has_prefix(name, strings.to_string(city)) do continue
		if dvui.menu_item(name, opts = {id_extra = i}) do dvui.text_entry_set(&entry, &city, name)
	}
}
```

- Volej ho hned za polem a vždy, když je pole zobrazené.
- Otevře se, když pole dostane fokus a když uživatel změní text. Vypne to `no_open_on_focus` a `no_open_on_text`.
  V jednom řádku ho vždy otevřou i šipky nahoru a dolů.
- Fokus zůstává v poli, takže uživatel může psát dál.
- Zpočátku není zvýrazněná žádná položka a Enter patří poli. Když uživatel nějakou zvýrazní šipkou nebo myší, Enter ji
  vybere.
- Když blok nevytvoří žádný widget, nezobrazí se nic.
- `max_size_content` v nastavení omezí výšku menu.

`text_entry_set` nahradí celý text a přesune kurzor na jeho konec. Na rozdíl od přímé změny builderu to uživatel může
vrátit zpět. Platí i omezení pole, například `limit` a `allowed_characters`. Vrací, zda se text změnil.

## Vyskakovací okno

`popup` zobrazuje libovolné widgety, dokud uživatel neklikne jinam nebo nestiskne Escape:

```odin
button: dvui.Widget_Data
if dvui.button("Volume", opts = {data_out = &button}) do show_volume = true
if dvui.popup(&show_volume, {from = dvui.widget_rect_scale(&button, .Border).r}) {
	dvui.slider(&volume)
}
```

- Je pod místem ve `from`, nebo nad ním, když pod ním není dost místa. Bez `from` je uprostřed současného
  [podokna](subwindows.md).
- Kliknutí, které ho zavře, už nic dalšího neudělá.
- Dostane fokus. Po zavření se fokus vrátí widgetu, který ho měl předtím.
- Aplikace ho zavře nastavením své proměnné na `false`. Uvnitř udělá totéž `menu_close`.
- Výběr položky z menu uvnitř zavře jen toto menu.

## Myš a klávesnice

- Uživatel může na rozbalovacím seznamu stisknout tlačítko, přejet na položku a tam ho pustit. Když se menu nevejde do
  okna, posouvá se, dokud je myš nad ním nebo pod ním.
- Rozbalovací seznam otevře Enter, mezerník nebo šipka dolů. Klávesy pak fungují jako v ostatních
  [menu](menus.md#klávesnice).
