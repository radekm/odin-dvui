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
  nezobrazí Odin DVUI, ale aplikace.
- Každé okno operačního systému má vlastní `dvui.Window` a vlastní backend. Snímky různých oken do sebe jde vnořit.

## Snímek

Kreslit jde jen mezi `window_begin` a `window_end`. Procedury samy najdou okno, jehož snímek ve vlákně právě běží.

```odin
if dvui.window_begin(&window) {
	dvui.render_triangles(triangles)
	dvui.window_end(&window)
}
```

- `window_rect_scale` převádí logické jednotky celého okna na pixely.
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

- Pixely jsou `Color_PMA`. Obyčejné barvy převede `colors_to_pma`.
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

`render_target_set` nemění ořez. Když má cíl jinou velikost nebo polohu než právě ořezaná část okna, nastav ořez
pomocí `clip_set`.
