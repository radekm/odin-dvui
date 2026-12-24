# Dialogy, výběr souborů a toasty

Dialogy a toasty ukazuje [examples/dialogs](../../examples/dialogs/main.odin), souborové dialogy
[examples/file_dialogs](../../examples/file_dialogs/main.odin).

| Procedura | Význam |
|---|---|
| `dialog` | Okno se zprávou a odpovědí uživatele, volá se v každém snímku. |
| `dialog_add` | Totéž, ale volá se jen jednou, i z jiného vlákna. |
| `toast` | Zpráva, která sama zmizí. |
| `file_dialog` | Dialog operačního systému pro výběr souborů nebo složek. |

## Dialog

`dialog` je zobrazený, dokud má jeho proměnná hodnotu `true`. Když ho uživatel zavře, změní ji na `false` a vrátí
odpověď:

```odin
if dvui.button("Delete") do confirm = true
if dvui.dialog(&confirm, "Delete", "Do you want to delete it?", {ok = "Delete", cancel = "Cancel"}) == .Ok {
	delete_file()
}
```

- Dokud uživatel dialog nezavře, odpověď je `.None`. Křížek v záhlaví a Escape znamenají `.Cancel`, i když má dialog jen
  jedno tlačítko.
- Fokus má tlačítko `Ok`, takže Enter dialog potvrdí. Změní to `default_button` v `Dialog_Init`, `.None` znamená žádné
  tlačítko.
- Tlačítka mají pořadí obvyklé v daném operačním systému. Mění ho `Window.button_order`.
- Dokud je dialog zobrazený, nejde používat nic jiného, pokud není nastavené `not_modal`.
- Řádky jsou dlouhé nejvýš 400 logických jednotek. Změní to `max_size_content` v nastavení (`Options`). Příliš vysokou
  zprávu jde posouvat.
- Pro jiný obsah použij [`floating_window`](subwindows.md#okno).

## Dialog odkudkoliv

`dialog_add` se volá jen jednou a aplikace si nemusí pamatovat, že je dialog zobrazený. Hodí se například pro chyby:

```odin
if !save() do dvui.dialog_add("Error", "The file cannot be saved.")
```

Odpověď dostane procedura `on_close`:

```odin
answered :: proc(response: dvui.Dialog_Response, user_data: rawptr) {
	state := (^State)(user_data)
	if response == .Ok do state.files = 0
}
dvui.dialog_add("Delete", "Really?", {cancel = "Cancel", on_close = answered, user_data = state})
```

- `on_close` se volá ve vlákně s GUI na konci snímku. Nesmí vytvářet widgety, ale může přidat další dialog nebo toast.
  `user_data` musí do té doby existovat.
- Když se přidá víc dialogů, zobrazí se všechny.
- Dialog je vystředěný na podokno, ze kterého byl přidaný.
- Dialogy, které jsou při `window_destroy` ještě zobrazené, zmizí bez zavolání `on_close`.

## Toast

```odin
if dvui.button("Save") {
	save()
	dvui.toast("Saved")
}
```

- Zmizí po 5 sekundách nebo po `duration`. S `until_click` sám nezmizí.
- Uživatel ho může zavřít kliknutím. Fokus si nevezme.
- Více toastů je pod sebou. Stejná zpráva se nezobrazí dvakrát, jen začne znovu odpočítávat čas.
- Je nad všemi ostatními widgety včetně dialogů.

S `area` se toast zobrazí ve `floating_window`:

```odin
window := dvui.floating_window_begin()
if dvui.button("Copy") do dvui.toast("Copied", {area = window.id})
dvui.floating_window_end(window)
```

V jiném widgetu zavolej `toasts_show` s jeho ID:

```odin
box := dvui.box_begin()
if dvui.button("Copy") do dvui.toast("Copied", {area = box.id})
dvui.toasts_show(box.id, dvui.widget_rect_scale(box, .Content).r)
dvui.box_end(box)
```

Když okno nebo widget zmizí, jeho toasty se přesunou do celého okna, takže se zprávy neztratí.

## Výběr souborů

`file_dialog` zobrazí dialog operačního systému. Volá se v každém snímku a používá se podobně jako `dialog`:

```odin
if dvui.button("Open") do opening = true
filters := []dvui.File_Filter{{"Images", "png;jpg"}, {"All files", "*"}}
paths, response := dvui.file_dialog(&opening, .Open, {filters = filters})
if response == .Ok do load(paths[0])
```

- Druhy jsou `.Open`, `.Save` a `.Folder`. S `multiple` jde vybrat víc souborů nebo složek.
- Cesty platí do konce snímku. Při odpovědi `.Ok` je vždy aspoň jedna.
- `path` je místo, kde uživatel začne. Složka musí končit lomítkem. Při ukládání to může být i navržený soubor.
- Před přepsáním existujícího souboru se zeptá operační systém.
- Dokud je dialog otevřený, GUI se dál kreslí. Zda jde okno používat, určuje operační systém: na macOS a Windows ne, na
  Linuxu podle správce oken.
- Aplikace dialog zavřít nemůže. Když přestane `file_dialog` volat nebo změní proměnnou na `false`, výsledek se zahodí.
  Volání proto nedávej dovnitř menu, které se po kliknutí zavře.
- Když dialog nejde zobrazit, důvod je v logu, uživatel uvidí chybu a odpověď je `.Cancel`.
- Okno musí běžet v hlavním vlákně.

Rozdíly mezi operačními systémy:

- Na Linuxu je potřeba XDG portál, který mívají desktopová prostředí, nebo program Zenity.
- Na Linuxu a Windows má uložený soubor přesně to jméno, které uživatel napsal, přípona tedy může chybět. Když ji
  aplikace doplní, musí sama zkontrolovat, zda soubor s novým jménem už neexistuje.
- Na macOS nejde mezi filtry vybírat, platí všechny najednou. S filtrem `*` jsou proto vidět všechny soubory.

## Jiná vlákna

`dialog_add` a `toast` jde volat z libovolného vlákna i mimo snímek. Pak potřebují `window`:

```odin
dvui.toast("The job is done", {window = &state.window})
```

- Další snímek začne sám, `window_wake` není potřeba.
- Texty se kopírují, takže je jde hned uvolnit.
- Okno nesmí zaniknout dřív, než vlákno skončí.
