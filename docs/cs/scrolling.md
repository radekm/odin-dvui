# Posouvání obsahu

`scroll_area` zobrazuje část svého obsahu. Uživatel ho posouvá kolečkem myši, posuvníkem, prstem nebo klávesnicí:

```odin
if dvui.scroll_area({}, {expand = .Both}) {
	for item, i in items do dvui.label(item, opts = {id_extra = i})
}
```

- Potomci se skládají pod sebe. Roztažený na výšku může být jen poslední.
- Oblast chce být velká jako celý obsah. Omez ji pomocí `max_size_content`, nebo ji dej tam, kde víc místa nedostane.
- Vodorovné posouvání zapne `{horizontal = .Auto}`, svislé vypne `{vertical = .None}`.
- Když widget uvnitř dostane fokus, oblast se k němu posune. K libovolnému místu posune oblasti `scroll_to_rect`.
- Co oblast nevyužije, protože už je na konci, dostane oblast, ve které je vnořená. Platí to pro kolečko a prst.
- Rychlost kolečka určuje `Window.scroll_speed`. Se Shiftem posouvá vodorovně.

Vše je v [examples/scrolling](../../examples/scrolling/main.odin).

## Posuvníky

| `vertical_bar`, `horizontal_bar` | Význam |
|---|---|
| `.Auto` | Zobrazí se, jen když se obsah nevejde. |
| `.Auto_Overlay` | Také, ale kreslí se přes obsah a nezabírá mu místo. |
| `.Show` | Je vidět vždy. |
| `.Hide` | Není vidět nikdy, posouvat jde dál. |

Samostatný posuvník pro vlastní widget vytvoří `scroll_bar`. Je vodorovný, svislý bude s `{vertical = true}`.

## Poloha

Polohu si oblast pamatuje sama. Když ji aplikace potřebuje číst nebo měnit, předá vlastní `Scroll_Info`:

```odin
if dvui.button("To the end") do dvui.scroll_to(&state.scroll, max(f32))
if dvui.scroll_area({info = &state.scroll}, {expand = .Both}) {
	...
}
```

- `offset` je levý horní roh viditelné části, `viewport_size` její velikost a `virtual_size` velikost celého obsahu.
- Polohu mění `scroll_to`, `scroll_by`, `scroll_by_pages` a `scroll_to_fraction`. Bez dalšího parametru posouvají
  svisle.
- `virtual_size` se počítá na konci oblasti. K něčemu, co právě přibylo, proto posouvej až za ní.

Oblast, která na konci zůstává na konci, i když obsah přibývá:

```odin
at_end := info.offset.y >= dvui.scroll_max(info^)
if dvui.scroll_area({info = info}, {expand = .Both}) {
	...
}
if at_end && info.user_scroll.y >= 0 do dvui.scroll_to(info, max(f32))
```

Když se něco přidá nebo odebere před viditelnou částí, obsah by se posunul. V takovém snímku nastav `lock_visible`
a první viditelný potomek zůstane na místě.

## Mnoho řádků

S režimem `.Given` určuje velikost obsahu aplikace. Stačí pak vytvářet jen viditelné řádky:

```odin
ROW_HEIGHT :: 24
info.virtual_size.h = f32(len(rows)) * ROW_HEIGHT
if dvui.scroll_area({info = info, vertical = .Given}, {expand = .Both}) {
	first := max(int(info.offset.y / ROW_HEIGHT), 0)
	last := min(first + int(info.viewport_size.h / ROW_HEIGHT) + 2, len(rows))
	for i in first ..< last {
		r := dvui.Rect{0, f32(i) * ROW_HEIGHT, 0, ROW_HEIGHT}
		dvui.label(rows[i], opts = {id_extra = i, rect = r, expand = .Horizontal})
	}
}
```

Poloha je `f32`. Pro obsah vyšší než 2 miliony jednotek je přesná jen na čtvrtiny jednotky, s rostoucí výškou přesnost
dál klesá.

## Synchronizované oblasti

Záhlaví tabulky je další oblast, která se posouvá spolu s tabulkou. Aby se obě posunuly ve stejném snímku, předej jim
stejný `frame_offset` a za nimi zkopíruj `offset` z té, kterou uživatel posunul. Obě musí mít stejně velkou viditelnou
část, jinak nedojdou na stejný konec. Tloušťka posuvníku je `SCROLL_BAR_SIZE`.

## Tažení

Widget, ve kterém uživatel něco táhne, může během tažení volat v každém snímku `scroll_drag`. Když je myš mimo oblast,
oblast se posouvá. S parametrem `edge` se posouvá i tehdy, když je myš uvnitř blízko okraje. `text_layout`
a `text_entry` to už dělají. Z [podokna](subwindows.md) nad oblastí to nefunguje.
