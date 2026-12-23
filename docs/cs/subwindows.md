# Podokna

Podokna jsou části okna operačního systému, které jsou nad ostatními widgety. Vše zde popsané ukazuje
[examples/subwindows](../../examples/subwindows/main.odin).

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

## Fokus

Každé podokno si pamatuje, který jeho widget měl fokus. Fokus má jen jedno podokno a to dostává události klávesnice.

- Tab a šipky zůstávají v podokně s fokusem.
- `focus_set`, a tedy i kliknutí na widget, který chce fokus, přesune fokus do podokna tohoto widgetu.
- `subwindow_focus` vrátí fokus widgetu, který ho měl v daném podokně naposledy.
- Když podokno s fokusem zmizí, dostane ho to, které ho mělo předtím.
- Nové podokno si fokus nevezme, pokud není modální.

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
