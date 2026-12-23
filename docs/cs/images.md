# Obrázky

`image` zobrazí obrázek ze souboru v paměti, z pixelů nebo z textury:

```odin
PHOTO :: #load("photo.jpg")

dvui.image(PHOTO)
dvui.image(dvui.Image_Pixels{pixels, 64, 64}, {interpolation = .Nearest})
dvui.image(texture)
```

| `Image_Source` | Obsah |
|---|---|
| `[]byte` | Soubor PNG nebo JPEG. |
| `Image_Pixels` | Obyčejné barvy v řádcích shora. |
| `Image_Pixels_PMA` | Barvy vynásobené průhledností. Rychlejší, protože se nemusí převádět. |
| `Texture` | Hotová textura. Dál patří aplikaci. |

Soubory BMP, QOI, TGA a Netpbm fungují také, když program importuje jejich balíček z `core:image`, například `import _
"core:image/bmp"`. GIF podporovaný není.

Všechno z této stránky je v [examples/images](../../examples/images/main.odin).

## Velikost

- Jeden pixel obrázku je jedna logická jednotka, pokud není nastavené `min_size_content`.
- Když je v něm šířka nebo výška nula, dopočítá se z poměru stran obrázku: `min_size_content = dvui.Size{h = 96}`.
- `image_size` vrací velikost obrázku.
- `expand` obrázek zvětší, `.Ratio` přitom zachová poměr stran.
- `shrink` určuje, co dělat, když je místa méně, než je velikost obrázku. Výchozí hodnota je stejná jako `expand`.

| `shrink` | Obrázek, který se nevejde |
|---|---|
| `.None` | Ořízne se. |
| `.Horizontal` | Přizpůsobí se šířce, výška se ořízne. |
| `.Vertical` | Přizpůsobí se výšce, šířka se ořízne. |
| `.Both` | Přizpůsobí se obojímu, poměr stran se nezachová. |
| `.Ratio` | Přizpůsobí se obojímu, poměr stran se zachová. |
| `.Cover` | Vyplní celé místo, zachová poměr stran a zbytek se ořízne. |

`expand = .Both` spolu s `shrink = .Cover` vyplní místo vždy, stejně jako `object-fit: cover` v CSS. Kterou část
oříznutého obrázku je vidět, určuje gravitace. V `box` ale gravitace mezi 0 a 1 ve směru boxu umístí widget přes
ostatní, proto dej takovému obrázku vlastní box:

```odin
if dvui.box({}, {expand = .Both}) {
	dvui.image(PHOTO, {shrink = .Cover}, {expand = .Both, gravity_x = 0.5, gravity_y = 0.5})
}
```

## Vzhled

- `uv` je část obrázku, která se má zobrazit. Levá polovina je `dvui.Rect{0, 0, 0.5, 1}`, vodorovně převrácený obrázek
  `dvui.Rect{1, 0, -1, 1}`. Velikost widgetu se tím nemění.
- `corners` v nastavení zaoblí rohy celého obrázku. Když jsou oříznuté, nejsou vidět.
- `rotation` v nastavení otočí obrázek i jeho pozadí kolem středu. Okraj se pak nekreslí.
- `interpolation = .Nearest` zachová zvětšené pixely ostré.

## Ninepatch

`Ninepatch` je obrázek pro pozadí libovolné velikosti. Podle `edge` se rozřeže na 9 částí. Rohy mají stálou velikost,
okraje se roztahují v jednom směru a střed v obou.

```odin
frame := dvui.Ninepatch {
	source = #load("frame.png", []byte),
	edge   = {3, 3, 3, 3}, // vlevo, nahoře, vpravo a dole v pixelech obrázku
}

if dvui.box({}, {ninepatch_fill = &frame, padding = dvui.rect_all(8)}) {
	dvui.label("Framed text")
}
```

- Ninepatch může mít každý widget s pozadím. Kreslí se přes `color_fill` uvnitř okraje, a to i bez `background`.
- Tlačítka používají `ninepatch_hover` pod myší a `ninepatch_press` při stisknutí. Když nejsou nastavené, použije se
  `ninepatch_fill`.
- `&dvui.ninepatch_none` odstraní ninepatch, který pochází z tématu.
- Jeden pixel okraje je jedna logická jednotka. Na obrazovce se okraje zaokrouhlují na celé pixely.
- `render_ninepatch` nakreslí ninepatch bez widgetu.

V nastavení je ukazatel, ninepatch tedy musí existovat do konce widgetu. V tématu musí existovat po celou dobu, kdy se
téma používá. [Témata](widgets.md#téma) mají ninepatch pro každý styl.

## Změny obrázku

Okno si drží textury obrázků, které jsou vidět. Jak pozná, že se obrázek změnil, určuje `invalidation`:

| `invalidation` | Obrázek se načte znovu | Použití |
|---|---|---|
| `.Address` | Jen když se změní jeho adresa, délka, šířka nebo výška. | Data, která se nemění. Je to výchozí hodnota. |
| `.Content` | Když se změní kterýkoliv bajt. Bajty se porovnávají v každém snímku a okno drží jejich kopii. | Data, která se občas změní. |
| `.Always` | Při každém kreslení. | Video. |

U `.Address` zavolej po změně dat `image_invalidate(source)`. Pro dočasnou paměť `.Address` nepoužívej, protože stejnou
adresu může později dostat jiný obrázek.

Klíče v cache obsahují celou adresu a velikost, ne jejich hash, takže se různé obrázky nemohou zaměnit.

## Textury

- `image_texture` vrací texturu z cache, například pro `render_texture`. Získej ji v každém snímku znovu.
- `texture_from_image` vytvoří texturu, která patří aplikaci. Zdroj jde potom uvolnit. Texturu ruší `texture_destroy`.

## Rychlost

Změřeno s `-o:speed` a bez backendu:

| Snímek | Čas |
|---|---|
| 10 000 widgetů `image` s jedním souborem | 7 ms |
| 10 000 widgetů `image` s různými pixely 32x32 | 8 ms |
| Totéž s `.Content` | 19 ms |
| Jeden obrázek 3840x2160 s `.Content` | 2 až 3 ms |
| Jeden obrázek 3840x2160 s `.Always` | 44 ms z `Image_Pixels`, 2 ms z `Image_Pixels_PMA` |

- Soubor se dekóduje v prvním snímku, ve kterém je obrázek vidět. 2048x1536 pixelů trvá asi 34 ms v PNG a 13 ms v JPEG.
- Obrázky, které nejsou vidět, nemají texturu. Když se znovu objeví, dekódují se znovu. Zabrání tomu
  `texture_from_image`.

## Chyby

Poškozený nebo příliš velký obrázek se nenakreslí. Důvod se jednou zapíše do `context.logger` i s místem, kde se obrázek
použil. Zobrazovat soubory od uživatelů je tedy bezpečné. Limit je 67 milionů pixelů (8192x8192) a také největší
textura, kterou podporuje renderer.
