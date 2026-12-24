# Menu

Vše zde popsané ukazuje [examples/menus](../../examples/menus/main.odin).

## Lišta menu

```odin
if dvui.menu({dir = .Horizontal}, {expand = .Horizontal}) {
	if dvui.submenu("File") {
		if dvui.menu_item("Open", {shortcut = "Ctrl+O"}) do open_file()
		if dvui.submenu("Open recent", {disabled = len(names) == 0}) {
			for name, i in names do if dvui.menu_item(name, opts = {id_extra = i}) do open_recent(i)
		}
		dvui.separator({expand = .Horizontal})
		if dvui.menu_item("Quit") do quit = true
	}
}
```

- `menu` je vidět vždy. Bez `dir` je svislé a podmenu se otevírají vedle něj.
- `submenu` je položka, která otevře další menu. Blok se provede, jen když je toto menu otevřené.
- `menu_item` vrátí `true`, když ho uživatel vybere. Celé menu se pak zavře, s `keep_open` zůstane otevřené.
- `shortcut` je jen text. Klávesu musí zpracovat aplikace, viz
  [Události ve vlastních widgetech](input.md#události-ve-vlastních-widgetech).
- `icon` je [ikona](icons.md) ve formátu TinyVG před textem. Text může být prázdný.
- Položku s jiným obsahem vytvoří `menu_item_begin` a `menu_item_end`.
- V menu mohou být i jiné widgety, například `separator` nebo `checkbox`. Ty ho nezavřou. `menu_close` zavře všechna
  menu kolem místa, kde je zavolané.
- Menu, které se nevejde do okna operačního systému, jde posouvat.

## Kontextové menu

`context_menu` se otevře pravým tlačítkem myši nebo podržením prstu:

```odin
if dvui.box() {
	show_picture()
	if dvui.context_menu() {
		if dvui.menu_item("Copy") do copy_picture()
	}
}
```

- Funguje v celém rodiči. U widgetu bez potomků předej jeho místo v `rect`:

```odin
row: dvui.Widget_Data
dvui.label(name, opts = {id_extra = i, data_out = &row})
if dvui.context_menu({rect = row.rect_scale.r}, {id_extra = i}) {
	if dvui.menu_item("Remove") do remove(i)
}
```

- Když je jich na stejném místě víc, otevře se první v kódu. Menu celého rodiče proto dej na jeho konec.
- Nastavení (`Options`) patří otevřenému menu, například jeho barvy.
- `Window.hold_duration` určuje, jak dlouho musí uživatel prst držet. Podržení textu, který jde vybírat, místo toho
  [vybere slovo](text.md#výběr-prstem).

## Myš

- Podmenu se otevře kliknutím. Když je nějaké otevřené, další se otevírají najetím myši.
- Uživatel může také stisknout tlačítko na podmenu a pustit ho na položce nebo jiném widgetu, například na zaškrtávátku.
- Podmenu zůstane otevřené, když k němu myš jede přes jiné položky.
- Kliknutí jinam menu zavře. Kliknutí dostane i widget pod myší.

## Klávesnice

- Tab přejde na celé menu, jako by to byl jeden widget, a šipky se pohybují uvnitř. Enter nebo mezerník vybere položku.
- Šipka ve směru podmenu ho otevře a šipka doleva se z něj vrátí. V podmenu vodorovného menu přejdou šipky doleva
  a doprava na sousední podmenu.
- Escape zavře všechna menu.
- Po zavření se fokus vrátí widgetu, který ho měl předtím. Psaní do textového pole tak může hned pokračovat. Když
  aplikace po výběru položky zavolá `focus_set`, platí její volba.
