# Rozdíly oproti DVUI

Porovnáno s DVUI `f5e47b2`. Funkce, které ještě nejsou přenesené, tu uvedené nejsou.

## Chování

| Oblast | DVUI | Odin DVUI |
|---|---|---|
| Krátký zápis barvy | `fff` je `f0f0f0` | `fff` je `ffffff` jako v CSS |
| Neplatný zápis barvy | `fromHex` zapíše chybu do logu a vrátí purpurovou, `tryFromHex` vrátí chybu | `color_from_hex` vrátí `MAGENTA` a `false`, do logu se nic nezapíše |
| HSV se záporným odstínem | Odstín mezi -60 a 0 dá špatnou barvu | Každý odstín mimo rozsah dá `MAGENTA` |
| Poloprůhledné čáry, které kříží samy sebe | Barva se použije jednou | V místě překryvu se barva použije dvakrát |
| Tvary dál než 32768 pixelů od počátku | Nenakreslí se | Nakreslí se |
| Bézierovy křivky v čárách | Víc úseček tam, kde se křivka víc ohýbá | Úsečky jsou rozložené rovnoměrně |

## API

| Oblast | DVUI | Odin DVUI |
|---|---|---|
| Body a barvy | Struktury s metodami | Pole s operátory a `core:math/linalg` |
| Výchozí barva | `Color{}` je neprůhledná bílá | `Color{}` je průhledná |
| Jednotky rohů | Logické, přirozené a fyzické | Logické a fyzické |
| Posun obdélníku | `offset`, `offsetNeg`, `offsetPoint`, `offsetNegPoint` | `rect_offset` s bodem |
| Stejné rohy | `CornerRect.all`, `round`, `chamfer` | `corner_rect_all` se stylem |
| Backend | Vybírá se při překladu | Struktura `Backend` s procedurami |
| Indexy vrcholů | `u16` nebo `u32` podle nastavení překladu | `u32` |
| Aktuální okno | Jedno pro celý program | Zvlášť pro každé vlákno |
| Formáty textur | RGBA, YUV a další | Jen RGBA |
| Zrušení textury | Hned, nebo pomocí `destroyLater` | `texture_destroy` vždy počká na konec snímku |
| Nastavení kreslicích procedur | Struktury | Parametry s výchozími hodnotami |
