# Vykreslování

## Okno a backend

`dvui.Window` drží stav vykreslování do jednoho okna operačního systému. S oknem ho spojuje `dvui.Backend`:

| Balíček | Použití |
|---|---|
| `dvui/sdl3` | Okno a renderer z SDL3. |
| `dvui/testing` | Testy bez okna. Místo kreslení si pamatuje, co se mělo vykreslit. |

```odin
backend: dvui_sdl3.Backend
if !dvui_sdl3.init_window(&backend, {title = "Example", size = {800, 600}}) do return
defer dvui_sdl3.destroy(&backend)

window: dvui.Window
dvui.window_init(&window, dvui_sdl3.backend(&backend))
defer dvui.window_destroy(&window)
```

SDL inicializuje a události čte aplikace. Celý program je v [examples/hello](../../examples/hello/main.odin).

- Okno, které už existuje, se připojí pomocí `dvui_sdl3.init`. Takové okno na začátku snímku nemaže a na konci
  nezobrazí Odin DVUI, ale aplikace. Viz [GUI nad cizím obsahem](overlay.md).
- Každé okno operačního systému má vlastní `dvui.Window` a vlastní backend. Snímky různých oken do sebe jde vnořit.
  [`os_window`](os-windows.md) vytvoří další okno s obojím sám.

## Snímek

Kreslit jde jen mezi `window_begin` a `window_end`. Procedury samy najdou okno, jehož snímek ve vlákně právě běží.

```odin
for {
	wait: Maybe(time.Duration)
	if dvui.window_begin(&window) {
		dvui.label("Hello!")
		wait = dvui.window_end(&window)
	}

	event: sdl.Event
	for ok := dvui_sdl3.wait_event(&event, wait); ok; ok = sdl.PollEvent(&event) {
		if event.type == .QUIT do return
		dvui_sdl3.add_event(&backend, &window, &event)
	}
}
```

- `window_end` vrací, jak dlouho čekat na další snímek, když nepřijde žádná událost. `nil` znamená čekat jen na událost.
  Čas potřebují [animace a časovače](animations.md).
- `refresh` si vyžádá další snímek hned. Kdo o něj žádá, ukáže [ladicí okno](debugging.md#log).
- `add_event` popisuje [vstup](input.md#předání-událostí-oknu).
- `window_rect_scale` převádí logické jednotky celého okna na pixely.
- `Window.zoom` všechno zvětší nebo zmenší, 1 je běžná velikost. Aby velikost zvolená uživatelem zůstala, ulož ji
  s nastavením aplikace.
- `frame_allocator` přiděluje paměť, která se na konci snímku sama uvolní.
- Když se kreslení nepovede, důvod se zapíše do `context.logger`.

## Trojúhelníky

`Triangles` jsou vrcholy s barvou a souřadnicemi v textuře. Každé tři indexy tvoří jeden trojúhelník.

```odin
vertices := []dvui.Vertex {
	{pos = {10, 10}, col = dvui.color_to_pma(dvui.RED)},
	{pos = {10, 90}, col = dvui.color_to_pma(dvui.LIME)},
	{pos = {90, 90}, col = dvui.color_to_pma(dvui.BLUE)},
}
dvui.render_triangles(dvui.triangles_make(vertices, {0, 1, 2}))
```

## Tvary

`Path` se skládá z úseček, oblouků a Bézierových křivek. Všechny pozice v ní jsou v pixelech.

```odin
path: dvui.Path
dvui.path_add_point(&path, {10, 50})
dvui.path_add_cubic(&path, {40, 50}, {60, 10}, {80, 90}, {100, 50})
dvui.path_stroke({path}, dvui.RED, 4, end_cap = .Round)
```

- `path_fill` vyplní libovolný tvar. Může být nekonvexní, mít díry a skládat se z několika cest.
- `path_fill_convex` vyplní konvexní tvar a je mnohem rychlejší. Jiné tvary vyplní špatně.
- `path_stroke` nakreslí čáry podél několika cest najednou. Spoje určuje `join`, konce `end_cap` a spojení konce se
  začátkem `closed`. Cesta s jediným bodem je kruh.
- `fade` je šířka přechodu do průhledna na okrajích v pixelech. Hodnota 1 dá hladké okraje, 0 ostré. Výchozí hodnota
  je 1 pro čáry a 0 pro výplně.
- U `path_fill` je `fade` nejvýše 1. Stíny a jiné široké přechody potřebují `path_fill_convex`.
- S `after` se čára nakreslí až na konci snímku přes všechno ostatní v [podokně](subwindows.md). Do `Texture_Target` se
  nakreslí, když kreslení do něj skončí.
- Cesta standardně platí do konce snímku. Pro delší použití nastav alokátor pole `segments`.

Cesty uvnitř jiných cest mohou být díry. Záleží na `rule`:

```odin
ring := []dvui.Path{outer, inner}
dvui.path_fill(ring, dvui.BLUE, .Even_Odd, fade = 1)
```

- `.Even_Odd` střídá vyplněné a prázdné části. Každá cesta uvnitř jiné je díra.
- `.Nonzero` je výchozí. Cesta je díra, jen když jde opačným směrem než cesta kolem ní. Cesty, které se jen překrývají,
  se spojí.

`path_fill_triangles`, `path_fill_convex_triangles` a `path_stroke_triangles` trojúhelníky vrátí, místo aby je
nakreslily. Nepotřebují okno. Když je složitý tvar v každém snímku stejný, vyplatí se jejich výsledek uschovat.

Obdélníky mají kratší procedury. `rs` je poloha obdélníku v pixelech spolu s jeho měřítkem:

```odin
corners := dvui.corner_rect_to_physical(dvui.corner_rect_all(5, .Round), rs.s)
dvui.render_box_shadow(rs, dvui.corner_rect_all(5, .Round), {fade = 8})
dvui.rect_fill(rs.r, corners, dvui.WHITE, fade = 1)
dvui.rect_stroke(rs.r, corners, dvui.GRAY, rs.s)
```

Všechny tvary jsou v [examples/shapes](../../examples/shapes/main.odin).

## Ořez a průhlednost

`clip` a `alpha` platí pro všechno, co se vykreslí po nich. Vrací předchozí hodnotu, kterou je potřeba nakonec obnovit:

```odin
previous := dvui.clip({10, 10, 100, 50})
defer dvui.clip_set(previous)
```

`render_triangles` průhlednost z `alpha` nepoužívá, protože barvy už jsou ve vrcholech.

## Textury

```odin
texture := dvui.texture_create(pixels, 64, 64)
dvui.render_triangles(triangles, texture)
```

`render_texture` nakreslí texturu do obdélníku. Umí jí také zaoblit rohy, otočit ji, změnit její barvu nebo nakreslit
jen její část:

```odin
dvui.render_texture(texture, rs, corners = dvui.corner_rect_all(5, .Round), fade = 1)
```

- Pixely jsou `Color_PMA`. Obyčejné barvy převede `colors_to_pma`.
- Textury ze souborů s obrázky popisují [obrázky](images.md#textury).
- `texture_update` vymění pixely textury nebo její části. [Podokna](subwindows.md) se kreslí až na konci snímku, takže
  nové pixely ukážou i tam, kde texturu použila před změnou.
- Texturu ruší `texture_destroy`. Kreslit s ní jde až do konce snímku.
- Textury patří oknu, ve kterém vznikly, a zaniknou společně s ním.

Do `Texture_Target` se kreslí místo na obrazovku. Výsledek jde použít jako textura nebo přečíst do paměti:

```odin
target := dvui.target_create(200, 100)
previous := dvui.render_target_set({texture = target})
dvui.render_triangles(triangles)
dvui.render_target_set(previous)

dvui.render_triangles(other_triangles, dvui.Texture(target))
```

`target_read` vrátí pixely textury. Je to pomalé, protože čeká na renderer.

`render_target_set` nemění ořez. Když má cíl jinou velikost nebo polohu než právě ořezaná část okna, nastav ořez
pomocí `clip_set`.

## Obrázky okna

Vše, co se nakreslí mezi `picture_begin` a `picture_end`, jde do textury a ta se pak nakreslí na obrazovku.
`picture_encode` z ní udělá soubor PNG nebo JPEG:

```odin
if dvui.box({}, {expand = .Horizontal}) {
	picture: dvui.Picture
	if saving do picture = dvui.picture_begin()
	my_plot()
	dvui.picture_end(picture)
	if saving {
		if file, ok := dvui.picture_encode(picture); ok {
			os.write_entire_file("plot.png", file)
			delete(file)
		}
	}
}
```

- Výchozí obdélník je obsah aktuálního rodiče, zde boxu. Jiný jde zadat v pixelech.
- Widgety jsou na obrázku celé, i když je jejich část odrolovaná nebo mimo okno.
- Co se nakreslilo před `picture_begin`, na obrázku není, například pozadí boxu. Kde se nic nenakreslí, je obrázek
  průhledný.
- Plovoucí okna, menu a tooltipy na obrázku nejsou. Obrázek plovoucího okna vznikne, když se `picture_begin` zavolá
  uvnitř něj.
- `picture_encode` je potřeba zavolat ve stejném snímku. Je pomalé, proto ho nevolej v každém snímku.
- `background` u `picture_encode` nahradí průhlednost. JPEG průhledný být nemůže, jeho výchozí pozadí je bílé.
- Velikost je v pixelech. V souboru je i rozlišení, takže se obrázek z displeje s vysokým DPI nezobrazí dvakrát větší.
- `target_read(picture.target)` vrátí pixely.
- Softwarový renderer v SDL poloprůhledné části ztmaví.

Graf jde uložit v [examples/plots](../../examples/plots/main.odin).
