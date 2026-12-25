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
if dvui.button("To the end") do dvui.scroll_to(&state.scroll, max(f64))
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
if at_end && info.user_scroll.y >= 0 do dvui.scroll_to(info, max(f64))
```

Když se něco přidá nebo odebere před viditelnou částí, obsah by se posunul. V takovém snímku nastav `lock_visible`
a první viditelný potomek zůstane na místě.

## Mnoho řádků

S režimem `.Given` určuje velikost obsahu aplikace. Stačí pak vytvářet jen viditelné řádky:

```odin
ROW_HEIGHT :: 24
info.virtual_size.h = f64(len(rows)) * ROW_HEIGHT
if dvui.scroll_area({info = info, vertical = .Given}, {expand = .Both}) {
	first := max(int(info.offset.y / ROW_HEIGHT), 0)
	last := min(first + int(info.viewport_size.h / ROW_HEIGHT) + 2, len(rows))
	for i in first ..< last {
		r := dvui.Rect{0, f32(i) * ROW_HEIGHT, 0, ROW_HEIGHT}
		dvui.label(rows[i], opts = {id_extra = i, rect = r, expand = .Horizontal})
	}
}
```

Posunutí a velikost obsahu jsou `f64`, takže jsou přesné v jakkoliv velkém obsahu. `rect` widgetu je ale `f32`. Řádky dál
než 2 miliony jednotek od začátku proto mohou být umístěné jen s přesností na čtvrtiny jednotky, s rostoucí vzdáleností
přesnost dál klesá. [`grid`](grids.md) toto omezení nemá.

## Řádky s různou výškou

Když výšku řádků předem neznáš, obal každý řádek do `cache_size`. Pamatuje si velikost svého obsahu, takže se obsah
vytváří, jen když je vidět nebo když je od viditelné části blíž než 200 jednotek:

```odin
for message, i in messages {
	if dvui.cache_size({}, {id_extra = i, expand = .Horizontal}) {
		dvui.label(message.author)
		if dvui.text_layout({}, {expand = .Horizontal}) do dvui.text_add(message.text)
	}
}
```

- V prvních snímcích se vytvoří všechno, aby se zjistily velikosti. Potom jsou neviditelné řádky rychlé, 10 000 jich
  trvá asi 5 ms. To je zhruba stejně jako 10 000 krátkých `label`, takže když je v řádku jen jeden, nic to nepřinese.
- Když se změní šířka nebo měřítko řádku, jeho obsah se vytvoří znovu. Při změně velikosti okna se čeká, až se šířka
  přestane měnit.
- Když se obsah změní jinak, například se prodlouží zpráva nebo se změní téma, nastav v tom snímku `invalidate`. Jinak
  se velikost neviditelného řádku opraví, až když k němu uživatel dojede, a řádky pod ním se posunou.
- Widgety v neviditelných řádcích neexistují, takže zapomenou svůj stav, například co je rozbalené nebo historii změn
  v `text_entry`. Důležitý stav si drž v aplikaci. Řádek, který má fokus nebo ve kterém uživatel něco táhne, se vytváří
  vždy.
- Řádku, který chceš dočasně skrýt, můžeš dát `rect = dvui.Rect{-10_000, 0, 0, 0}`. Nezabírá místo a jeho velikost se
  dál pamatuje, takže se po návratu nemusí zjišťovat znovu.

Pro posunutí na určitý řádek zjisti jeho polohu pomocí `data_out` v `Options` a za oblastí zavolej
`scroll_to(info, wd.rect.y)`.

## Synchronizované oblasti

Pro tabulku se záhlavím použij [`grid`](grids.md). V jiných případech je záhlaví další oblast, která se posouvá spolu
s tabulkou. Aby se obě posunuly ve stejném snímku, předej jim stejný `frame_offset` a za nimi zkopíruj `offset` z té,
kterou uživatel posunul. Obě musí mít stejně velkou viditelnou část, jinak nedojdou na stejný konec. Tloušťka
posuvníku je `SCROLL_BAR_SIZE`.

## Tažení

Widget, ve kterém uživatel něco táhne, může během tažení volat v každém snímku `scroll_drag`. Když je myš mimo oblast,
oblast se posouvá. S parametrem `edge` se posouvá i tehdy, když je myš uvnitř blízko okraje. `text_layout`
a `text_entry` to už dělají. Z [podokna](subwindows.md) nad oblastí to nefunguje.
