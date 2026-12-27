# Vstup a ovládací prvky

## Ovládací prvky

```odin
if dvui.button("Save") do save()
dvui.checkbox(&wrap_lines, "Wrap lines")
if dvui.radio_group() {
	if dvui.radio(size == .Small, "Small") do size = .Small
	if dvui.radio(size == .Large, "Large") do size = .Large
}
dvui.slider(&volume, opts = {expand = .Horizontal})
dvui.progress(0.3, opts = {expand = .Horizontal})
if dvui.label_click("More") do show_details()
dvui.link("https://odin-lang.org", "Odin")
```

| Widget | Výsledek |
|---|---|
| `button` | Zda na něj uživatel klikl. |
| `checkbox` | Zda se hodnota změnila. Mění ji i kliknutí na text. |
| `radio` | Zda ho uživatel vybral. Hodnotu mění aplikace. |
| `label_click` | Zda uživatel na text klikl. Vypadá jako každý jiný text. |
| `link` | Nic, kliknutí na text otevře URL ve webovém prohlížeči. |
| `slider` | Zda se číslo mezi 0 a 1 změnilo. |
| `slider_entry` | Zda se [číslo](#posuvník-s-číslem) změnilo. |
| `color_picker` | Zda se [barva](#výběr-barvy) změnila. |
| `progress` | Nic, jen zobrazuje číslo mezi 0 a 1. |

- `radio_group` patří kolem voleb, které k sobě patří. Uživatel pak vybírá i [šipkami](#skupiny-pro-tab-a-šipky).
- `slider` a `progress` jsou svislé s `{vertical = true}`.
- `grayed` v `Button_Init` mění jen vzhled tlačítka. Kliknout na něj stále jde, takže aplikace může vysvětlit, proč ho
  nejde použít.
- S `disabled` widget zešedne a události ignoruje. Mají ho tlačítka, `checkbox`, `radio`, `slider`, `slider_entry`,
  `color_picker`, `label_click`, `link`, `tab`, rozbalovací seznamy a všechna pole pro psaní.
- `link` a `url_open` otevírají jen URL s http a https. `link` reaguje i na prostřední tlačítko myši.
- Tlačítko s jiným obsahem než textem vytvoří `button_begin` a `button_end`.
- `alignment_begin`, `alignment_spacer` a `alignment_end` zarovnají posuvníky za různě dlouhými popisky.

Vše je v [examples/controls](../../examples/controls/main.odin).

## Posuvník s číslem

`slider_entry` zobrazuje číslo libovolného celočíselného nebo desetinného typu. Uživatel ho může měnit tažením nebo
napsat:

```odin
dvui.slider_entry(&zoom, "Zoom %.2f", {min = 0.1, max = 2, interval = 0.01})
dvui.slider_entry(&size, "Size %d px", {min = 8})
```

- Formát je stejný jako v `core:fmt`. `label` ve `Slider_Entry_Init` zobrazí místo čísla jiný text.
- Psaní začne stiskem Enter, kliknutím s Ctrl (na macOS s Cmd) nebo ťuknutím prstem. Enter nebo opuštění widgetu číslo
  potvrdí a omezí ho podle `min` a `max`. Escape ho zruší.
- `interval` platí pro tažení a pro šipky vlevo a vpravo. Napsat jde libovolné číslo.
- Bez `min` nebo `max` se číslo mění tím rychleji, čím dál ho uživatel táhne.

Více čísel vedle sebe vytvoří cyklus:

```odin
for &value, i in position {
	dvui.slider_entry(&value, "%.2f", opts = {id_extra = i, expand = .Horizontal})
}
```

Příklad je v [examples/numbers](../../examples/numbers/main.odin). Jen pro psaní čísel slouží
[`text_entry_number`](text.md#psaní-čísel-a-barev).

## Výběr barvy

`color_picker` pracuje přímo s `Color`:

```odin
if dvui.color_picker(&background) do save_settings()
dvui.color_picker(&highlight, {sliders = .HSV, alpha = true})
```

- Ve čtverci roste sytost doprava a jas nahoru. Pruh mění odstín. Vše jde ovládat myší i šipkami.
- `sliders` jsou `RGB`, `HSV` nebo `None`. `no_hex` skryje pole pro zápis barvy.
- S `vertical` je vše pod čtvercem, jinak vedle něj.
- Bez `alpha` uživatel průhlednost barvy nevidí ani nemění.
- Když je barva šedá nebo černá, widget si pamatuje její odstín. Použije ho, až uživatel sytost zase zvýší.

Příklad je v [examples/colors](../../examples/colors/main.odin). Jen pro zápis barvy slouží
[`text_entry_color`](text.md#psaní-čísel-a-barev).

## Předání událostí oknu

Aplikace čte události z SDL a mezi snímky je předává backendu:

```odin
event: sdl.Event
for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
	if event.type == .QUIT do return
	dvui_sdl3.add_event(&backend, &window, &event)
}
```

`add_event` předá události i oknům, která vytvořil [`os_window`](os-windows.md), a ignoruje události jiných oken. Jiný
backend může použít `window_add_key`, `window_add_mouse_motion`,
`window_add_mouse_button`, `window_add_mouse_wheel`, `window_add_mouse_leave`, `window_add_text`
a `window_add_composition`. Prsty na dotykové obrazovce jsou tlačítka `Touch_0` až `Touch_9`.
Všechny kromě `window_add_mouse_leave` vracejí, zda událost patří GUI. Význam to má jen pro
[GUI nad cizím obsahem](overlay.md).

Když okno vytvoří aplikace sama bez `init_window`, má před tím zavolat
`sdl.SetHint(sdl.HINT_IME_IMPLEMENTED_UI, "composition")`, aby se skládané znaky zobrazovaly přímo v textu.

Když se něco změní v jiném vlákně, zavolej z něj `window_wake`. Další snímek pak začne bez čekání na událost.
[Dialogy a toasty](dialogs.md#jiná-vlákna) jde z jiných vláken přidávat přímo.

## Klávesnice

| Klávesa | Akce |
|---|---|
| Tab, Shift+Tab | Přesune fokus na další nebo předchozí widget. |
| Šipky | Přesunou fokus na nejbližší widget v daném směru. Posuvníku s fokusem mění hodnotu. |
| Šipky, Page Up, Page Down, Home, End | Přesunou [kurzor tabulky](grids.md#kurzor), když má fokus. |
| Shift+šipky, Ctrl+šipky, mezerník, Ctrl+A | Změní [výběr řádků](grids.md#výběr-řádků) v tabulce, která ho má zapnutý. |
| Enter, F2, psaní, Delete | Mění [text v tabulce](grids.md#úprava-textu-v-buňkách), pokud ho jde upravit. |
| Šipky, Page Up, Page Down | [Posouvají obsah](scrolling.md), když je fokus v oblasti s posuvníkem. |
| Enter, mezerník | Kliknou na widget s fokusem. |
| Delete | Zavře [kartu](widgets.md#tabs) s fokusem, pokud má křížek. |
| Ctrl+plus, Ctrl+minus | Změní [`Window.zoom`](rendering.md#snímek), tedy vše zvětší nebo zmenší. |
| Ctrl+C, Ctrl+A | Zkopíruje vybraný text nebo vybere vše v [textu s fokusem](text.md#delší-texty). |
| Shift+šipky | Rozšíří výběr o znak nebo řádek. S Ctrl o slovo. |
| Shift+Home, Shift+End | Rozšíří výběr na začátek nebo konec řádku. S Ctrl celého textu. |
| Prostřední tlačítko myši | Na Linuxu vloží do [pole](text.md#psaní-textu) naposledy vybraný text. |

V poli pro psaní textu s fokusem navíc fungují:

| Klávesa | Akce |
|---|---|
| Šipky, Home, End | Posunou kurzor. V jednom řádku šipky nahoru a dolů přesunou fokus. |
| Ctrl+X, Ctrl+V | Vyjme vybraný text nebo vloží text ze schránky. Totéž dělá Shift+Delete a Shift+Insert. |
| Ctrl+Z, Ctrl+Y | Vrátí poslední změnu textu nebo ji provede znovu. Druhé umí i Ctrl+Shift+Z, na macOS jen Cmd+Shift+Z. |
| Backspace, Delete | Smaže výběr nebo znak před kurzorem nebo za ním. S Ctrl slovo, s Ctrl+Shift část řádku. |

Ostatní klávesy pole označí jako zpracované, aby psaní nespouštělo zkratky, které se zpracují až za ním. Nechá Escape,
Page Up, Page Down, F1 až F24 a klávesy s Ctrl nebo Cmd, například Ctrl+S.

Na macOS je místo Ctrl s písmenem, plus a minus Cmd. Backspace a Delete tam mažou slovo s Option a část řádku s Cmd.
Šipky posunou kurzor nebo rozšíří výběr o slovo s Option a na konec řádku nebo textu s Cmd.

- `Options.tab_index` mění pořadí widgetů pro Tab. Widgety s nulou Tab přeskočí.
- Tab, šipky, Enter a mezerník fungují mimo texty jen bez Ctrl, Alt a Cmd, takže Alt+Enter nebo Alt+šipku vlevo může
  použít aplikace. Totéž platí pro posouvání obsahu pomocí Page Up a Page Down.
- Klávesy jde změnit ve `Window.keybinds`, například `window.keybinds[.Activate] = {{key = .Enter}, {}}`. Akci vypne
  `window.keybinds[.Zoom_In] = {}`.
- `focus_set` dá widgetu fokus a `focused_id` vrátí, který widget ho má.
- Když uživatel přejde do jiného okna operačního systému, widget má fokus dál, ale neukazuje ho. Vlastní widgety, které
  nepoužívají `widget_draw_focus`, to zjistí pomocí `focus_is_shown`.
- Každé [podokno](subwindows.md#fokus) má vlastní fokus. Tab a šipky v něm zůstávají.
- Když widget s fokusem zmizí nebo je vypnutý, Tab pokračuje od jeho místa.
- `focus_next` a `focus_prev` přesunou fokus jako Tab a Shift+Tab.

### Skupiny pro Tab a šipky

Přes `focus_group` přejde Tab najednou, jako by to byl jeden widget. Uvnitř se fokus přesouvá šipkami:

```odin
if dvui.focus_group({dir = .Horizontal}) {
	for tool, i in tools do if dvui.button(tool.name, opts = {id_extra = i}) do use(tool)
}
```

- Tab se vrátí na widget, který měl ve skupině fokus naposledy.
- S `dir` procházejí šipky v tomto směru widgety podle `tab_index` a s `wrap` pokračují za posledním prvním. Ostatní
  šipky skupina nechá. Bez `dir` přesunou šipky fokus na nejbližší widget ve skupině.
- `radio_group` je totéž pro `radio`. Šipka volbu rovnou vybere, takže `radio` vrátí `true`. Tab přejde na
  vybranou volbu.
- `scroll_area` patří kolem skupiny, ne do ní. Uvnitř by šipky místo přesunu fokusu posouvaly obsah.
- Skupina uvnitř jiné skupiny nic nedělá.

`tab_index_group` dá widgety v pořadí pro Tab vedle sebe. Jejich `tab_index` pak platí jen uvnitř a parametr určí pořadí
celé skupiny. S nulou Tab přeskočí všechny:

```odin
if dvui.tab_index_group(1) {
	dvui.button("Second", opts = {tab_index = 2})
	dvui.button("First", opts = {tab_index = 1})
}
```

Žádná z těchto skupin nemění layout.

### Hledání widgetu

Widget jde najít podle jména v `Options.tag`. Například aby dostal fokus:

```odin
if dvui.button("Find") do dvui.focus_set(dvui.tag_get("search").id)
```

## Přetahování mezi widgety

`drag_source` umožní uživateli táhnout předchozí widget ve stejném rodiči a `drop_target` na předchozí widget něco
pustit. Přenáší se hodnota a cíl ji přijme podle jejího typu:

```odin
for file, i in files {
	dvui.label(file.name, opts = {id_extra = i})
	if dvui.drag_source(file) {
		if dvui.drag_image() do dvui.label(file.name)
	}
}
if dvui.box({}, {background = true}) do dvui.label("Trash")
if file, ok := dvui.drop_target(File); ok do delete_file(file)
```

- Hodnota se zkopíruje na začátku tažení. Paměť, na kterou ukazuje, musí existovat až do jeho konce. Zdroj mezitím
  zmizet může.
- Táhnout jde i tlačítko, tažením se na něj neklikne. Widgety uvnitř zdroje fungují normálně a táhnout za ně nejde.
- Prst musí widget nejdřív podržet, protože jeho pohyb posouvá obsah.
- `drag_source` vrací, zda uživatel táhne právě tento widget. Obsah `drag_image` se zobrazí vedle myši nebo nad prstem.
- Cíl pod myší se zvýrazní sám. Když jsou cíle v sobě, přednost má vnitřní. Pro více typů zavolej `drop_target`
  víckrát.
- Tažení k okraji `scroll_area`, ve které je cíl pod myší, ji posouvá.
- `dragged` vrátí právě taženou hodnotu. Hodí se pro označení všech možných cílů. Cíl, který hodnotu nechce, má mít
  `disabled`. Jakmile hodnotu vrátí `drop_target`, `dragged` už ji nevrací, takže ji aplikace může hned uvolnit:

```odin
file, is_dragged := dvui.dragged(File)
accepts := is_dragged && file.folder != folder
if dvui.box({}, {background = true, style = .Highlight if accepts else .Content}) do folder_widgets(folder)
if file, ok := dvui.drop_target(File, disabled = !accepts); ok do move_file(file, folder)
```

Příklad je v [examples/containers](../../examples/containers/main.odin). Pro změnu pořadí položek je
[`reorder`](widgets.md#reorder). Řádky stromu přesouvá
[`tree_drop`](widgets.md#tree).

## Události ve vlastních widgetech

Widgetu, na který se jen kliká, stačí `widget_clicked`. Vrací také, zda je nad widgetem myš:

```odin
color_button :: proc(color: dvui.Color, opts: dvui.Options = {}, loc := #caller_location) -> bool {
	defaults := dvui.Options{name = "Color button", min_size_content = dvui.Size{16, 16}}
	wd := dvui.widget_init(dvui.options_override(defaults, opts), loc = loc)
	dvui.widget_register(&wd)
	defer dvui.widget_finish(&wd)

	dvui.tab_index_set(&wd)
	clicked, hovered := dvui.widget_clicked(&wd)
	color := dvui.color_lighten(color, 10) if hovered else color
	dvui.rect_fill(dvui.widget_rect_scale(&wd, .Border).r, {}, color)
	dvui.widget_draw_focus(&wd)
	return clicked
}
```

Ostatní widgety prochází `events` samy. `event_match` řekne, které události widgetu patří:

```odin
for &e in dvui.events() {
	if !dvui.event_match(&e, &wd) do continue
	#partial switch ev in e.kind {
	case dvui.Mouse_Event:
		if ev.action == .Press && ev.button == .Right {
			e.handled = true
			show_details()
		}
	}
}
```

- Polohy jsou v pixelech. Na logické jednotky je převede `point_from_physical`.
- Událost označená jako `handled` se ostatním widgetům skryje.
- Po `mouse_capture` dostává widget pohyb myši a puštění tlačítka, i když je myš mimo něj. Ukončí to `mouse_release`.
  Když puštění tlačítka nikdo nezpracuje, ukončí to samo okno.
- `mouse_dragged` při zachycené myši odliší tažení od kliknutí, při kterém se ruka trochu pohnula.
- `Focus` přijde před stisknutím levého tlačítka. Widget, který chce fokus, zavolá `focus_set(wd.id, &e)`. Klávesy
  stisknuté později ve stejném snímku pak dostane on.
- `Wheel_Event` přijde po otočení kolečka. Patří widgetu pod myší, i když má myš zachycenou jiný widget.
- `Text_Event` je text napsaný uživatelem. Widget s fokusem ho dostává, jen když v každém snímku volá
  `text_input_request`. Události kláves přicházejí také, ale psát podle nich nejde.
- `Position` je poslední událost snímku. Hodí se pro zvýraznění pod myší a pro `cursor_set`. Po zvednutí prstu je mimo
  okno.
- `keybind_match` porovná klávesu s akcí z `Window.keybinds` nebo s `Keybind`:

```odin
save_bind := dvui.Keybind{key = .S, control = true}
if ev.action == .Down && dvui.keybind_match(ev, save_bind) do save()
```

`mouse_captured` vrátí, zda má widget zachycenou myš, obvykle aby vypadal stisknutý. `clipboard_set` a `clipboard_get`
pracují s textem ve schránce operačního systému.

Klávesové zkratky pro celou aplikaci jde zpracovat na začátku snímku bez `event_match`.
