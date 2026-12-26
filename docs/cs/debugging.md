# Ladění

Ladicí okno ukáže, který widget je pod myší, kde v kódu vznikl a proč má svou velikost. Zapíná ho aplikace, například:

```odin
dvui.checkbox(&window.debug.open, "Debug window")
```

`window` je hlavní `Window`. Ladicí okno prohlíží i widgety v oknech z [`os_window`](os-windows.md), jen ne samo sebe.
Tlačítkem v záhlaví se změní na okno operačního systému, takže pak nezakrývá aplikaci. Zaškrtávátko pro něj mají
příklady [controls](../../examples/controls/main.odin) a [os_windows](../../examples/os_windows/main.odin).

## Výběr widgetu

Vybraný widget má červený rámeček. Jde ho vybrat více způsoby:

- „Pick until click“ sleduje myš, dokud uživatel neklikne. Aplikace toto kliknutí nedostane.
- „Pick until Escape“ sleduje myš až do stisknutí klávesy Escape. Kliknutí fungují, takže jde vybrat třeba i položku
  menu.
- „Follow focus“ vybírá widget s fokusem klávesnice.
- „Widget ID“ jde napsat, například podle logu. Platí pro okno, ze kterého je vybraný widget.
- „Parent“ vybere rodiče.

Dole je seznam widgetů, které byly pod myší naposledy, od vnějších k vnitřním. Kliknutí na řádek widget vybere.

O vybraném widgetu je vidět jméno, ID, soubor a řádek, nejmenší velikost, `expand`, `gravity`, okraje a poloha. Text
jde vybrat a zkopírovat, `margin`, `border` a `padding` jsou zapsané jako v kódu. Údaje zůstanou, i když widget
zmizí.

## Log

Zapisuje se do `context.logger` s úrovní `Debug`. Funguje i se zavřeným oknem, když aplikace nastaví `log_events` nebo
`log_refresh` v `Window.debug`.

- „Log events“ zapíše každou událost a widget, který ji zpracoval. Vynechává `Position`, která přijde v každém snímku.
  Napsaný text se nezapisuje, jen jeho délka, protože to může být heslo.
- „Log refresh“ zapíše, odkud přišla žádost o další snímek, a poslední widget, který do té doby vznikl. Pomůže zjistit,
  proč se aplikace překresluje, i když se nic neděje.

Události ladicího okna se nezapisují. Z jeho žádostí o snímek se může objevit například změna fokusu.

## Další nástroje

- „Simulate touch“ mění `Window.mouse_is_finger`: levé tlačítko myši funguje jako prst.
- „Reduce motion“ mění `Window.reduce_motion`: animace skončí v dalším snímku.
- „Frame times“ otevře graf doby posledních 400 snímků. Měří se od `window_begin` do `window_end`, bez kreslení podoken
  a bez ladicího okna. Graf jde zobrazit i samostatně pomocí `Window.debug.show_frame_times`.
