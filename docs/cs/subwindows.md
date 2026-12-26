# Podokna

Podokna jsou části okna operačního systému, které jsou nad ostatními widgety. Vše zde popsané ukazují
[examples/subwindows](../../examples/subwindows/main.odin) a [examples/windows](../../examples/windows/main.odin).

Okna, která jsou samostatná i pro operační systém, popisuje [os-windows](os-windows.md). Je tam i `pop_window`, které
uživatel může změnit z jednoho druhu na druhý.

## Plovoucí widget

`floating_widget` zobrazí své potomky nad ostatními widgety. Kdy, to rozhoduje aplikace:

```odin
if loading {
	if dvui.floating_widget({from = pos, from_gravity = dvui.Gravity{0.5, 0}}, {background = true, style = .Highlight}) {
		dvui.label("Loading")
	}
}
```

- V kódu může být kdekoliv. Rodič nepočítá s jeho velikostí a neořezává ho.
- `from` je bod v pixelech. `from_gravity` určuje polohu widgetu vůči němu: 0 je vlevo nebo nad ním, 1 vpravo nebo
  pod ním. Když se tam widget nevejde, posune se do okna.
- Bez `from` určuje polohu `rect` v nastavení. Je v logických jednotkách celého okna. Nulová šířka nebo výška se
  převezme od potomků. Takový widget může být i mimo okno.
- Když velikost určují potomci, v prvním snímku se nezobrazí nic, protože velikost ještě není známá.
- S `ignore_mouse` reagují na myš widgety pod ním. Hodí se pro něco, co se pohybuje s myší.
- Je vždy hned nad podoknem, ve kterém vznikl. S `raisable` začne nad všemi ostatními a `subwindow_raise` ho tam může
  přesunout znovu.

```odin
card := dvui.floating_widget_begin({raisable = true}, {rect = dvui.Rect{20, 70, 200, 0}, background = true})
if dvui.button("Move to the front") do dvui.subwindow_raise(card.id)
dvui.floating_widget_end(card)
```

## Okno

`floating_window` je okno uvnitř okna operačního systému. Uživatel ho může posouvat, měnit jeho velikost a kliknutím ho
přenést dopředu:

```odin
if show_settings {
	if dvui.floating_window() {
		dvui.window_header("Settings", &show_settings)
		dvui.checkbox(&dark, "Dark theme")
	}
}
```

- Potomci se skládají jako ve svislém `box`. S `gravity_y = 1` jsou dole.
- `window_header` zobrazí titulek a křížek, který nastaví proměnnou na `false`. Okno se pak posouvá jen za záhlaví. Bez
  něj jde posouvat za každé prázdné místo. Jinou oblast určí `drag_area` ve `Floating_Window`.
- Křížek je na Windows vpravo, jinde vlevo. Mění to `Window.button_order`.
- `rect` v nastavení je počáteční poloha a velikost v logických jednotkách celého okna operačního systému. Nulová šířka
  nebo výška se převezme od potomků. Když je nulové `x` i `y`, okno se vystředí na podokno, ve kterém vzniklo, nebo na
  `center_on`.
- Poloha a velikost se po zavření okna zapomenou. Aby zůstaly, předej ukazatel na ně v `rect` ve
  `Floating_Window_Init`. Aplikace je tak může i uložit nebo změnit.
- S `modal` okno ztmaví vše pod ním a nic jiného nejde použít.
- S `above_parent` zůstává hned nad podoknem, ve kterém vzniklo, a přenese se dopředu s ním.
- Když se objeví, dostane fokus.

Velikost okna se nemění, když se změní jeho obsah. `floating_window_auto_size` ji přizpůsobí obsahu
a `floating_window_center` okno vystředí:

```odin
window := dvui.floating_window_begin()
if dvui.button("Fit") do dvui.floating_window_auto_size(window)
dvui.floating_window_end(window)
```

## Fokus

Každé podokno si pamatuje, který jeho widget měl fokus. Fokus má jen jedno podokno a to dostává události klávesnice.

- Tab a šipky zůstávají v podokně s fokusem.
- `focus_set`, a tedy i kliknutí na widget, který chce fokus, přesune fokus do podokna tohoto widgetu.
- `subwindow_focus` vrátí fokus widgetu, který ho měl v daném podokně naposledy.
- Když podokno s fokusem zmizí, dostane ho to, které ho mělo předtím.
- Nové podokno si fokus nevezme, pokud není modální nebo to není `floating_window` nebo [menu](menus.md).
  Nevezme si ho ani [našeptávač](dropdowns.md#našeptávač), [tooltip](tooltips.md) nebo [toast](dialogs.md#toast).

## Poloha vedle jiného widgetu

`place_on_screen` posune obdélník do okna. S `avoid` nezakryje widget, ke kterému patří. Například seznam pod tlačítkem
se přesune nad něj, když je tam víc místa:

```odin
window := dvui.current_window()
button_rect := dvui.rect_from_physical(window.rect_scale, button.rect_scale.r)
wanted := dvui.Rect{button_rect.x, button_rect.y, size.w, size.h}
r := dvui.place_on_screen(window.rect, button_rect, wanted, .Vertical)
```

## Vlastní widgety

Widget vytvoří vlastní podokno, když místo `widget_register` zavolá `subwindow_begin`:

```odin
modal.wd = dvui.widget_init({rect = dvui.current_window().rect}, &modal_procs, loc)
modal.previous = dvui.subwindow_begin(modal, {modal = true, raisable = true})
dvui.widget_draw_background(modal)
dvui.parent_set(modal)
// Potomci
dvui.widget_finish(modal)
dvui.parent_reset(modal)
dvui.subwindow_end(modal.previous)
```

- `rect` v nastavení je povinný. Jeho poloha je vůči oknu, ale v logických jednotkách rodiče.
- Dokud je zobrazené podokno s `modal`, widgety pod ním nedostávají události myši, ani mimo jeho obdélník. Přestane je
  dostávat i widget, který uživatel právě táhl. Podokno dostane fokus, když se objeví.
- `focus_set` může i tak dát fokus widgetu pod modálním podoknem.

## Vykreslování a události

- Podokna se vykreslí na konci snímku. Textura, která je v nich použitá, se do té doby nesmí změnit.
- Ořez zvenku pro podokno neplatí, průhlednost z `alpha` ano.
- Kreslení do `Texture_Target` proběhne hned i uvnitř podokna. Podokno vytvořené během kreslení do textury se zobrazí
  na obrazovce.
- Události myši patří nejvyššímu podoknu, které pod ní bylo v minulém snímku. Jeho ID je v `Event.subwindow`.
- Widgety v podokně neposouvají oblasti s posuvníkem mimo něj.
