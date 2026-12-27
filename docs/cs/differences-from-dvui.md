# Rozdíly oproti DVUI

Porovnáno s DVUI `f5e47b2`. Funkce, které ještě nejsou přenesené, tu uvedené nejsou.

## Chování

| Oblast | DVUI | Odin DVUI |
|---|---|---|
| Krátký zápis barvy | `fff` je `f0f0f0` | `fff` je `ffffff` jako v CSS |
| Neplatný zápis barvy | `fromHex` zapíše chybu do logu a vrátí purpurovou, `tryFromHex` vrátí chybu | `color_from_hex` vrátí `MAGENTA` a `false`, do logu se nic nezapíše |
| HSV se záporným odstínem | Odstín mezi -60 a 0 dá špatnou barvu | Každý odstín mimo rozsah dá `MAGENTA` |
| Příliš složitý tvar | Nenakreslí se | Výplň se nenakreslí, poloprůhledné čáry se nakreslí s překryvy |
| Tvary dál než 32768 pixelů od počátku | Nenakreslí se | Nakreslí se |
| Široký `fade` u nekonvexních tvarů | Kreslí se jiným algoritmem | Největší `fade` je 1 |
| Výchozí font | Bitstream Vera | Roboto, které má víc znaků |
| Přechod v `label` s více řádky | Začíná v každém řádku znovu | Pokrývá celý text |
| Přechod, jehož `anchor` je menší než tvar | Mezi vrcholy může mít špatné barvy | Pokračuje první a poslední barvou |
| Fonty témat | Dracula, Gruvbox, Jungle, Tech a Windows 98 mají vlastní | Všechna témata používají Roboto a Roboto Mono ve stejných velikostech |
| Téma Open Dyslexic | Existuje | Neexistuje, jeho smyslem byl jen font |
| Tvary znaků | FreeType je přizpůsobí celým pixelům | Nepřizpůsobují se, malý text je trochu měkčí |
| Chybějící rodina fontů | Vera s napodobeným tučným řezem | Roboto ve stejném řezu |
| Mezery mezi písmeny | Měření je vynechá za jedním znakem blízko konce | Za každým znakem |
| Šířka `\r` | Při měření jiná než při kreslení | Vždy polovina mezery |
| Výška řádku textu | Nemusí být v celých pixelech, písmena jako y mohou text zvýšit | Zaokrouhlí se nahoru na celé pixely |
| Znak přesahující vlevo před text | Text se posune, jen když je takový znak první | Text se vždy posune tak, aby se vešel |
| Kolize ID widgetů | ID je hash, dva různé widgety mohou dostat stejné | ID se přiděluje z čítače, kolize nenastane |
| Zapomenuté `id_extra` | Widgety sdílí ID i data, chyba se loguje v každém snímku | Každý widget má vlastní ID a data, chyba se zaloguje jednou |
| Návrat widgetu, který v některém snímku chyběl | Dostane stejné ID | Dostane nové ID, pokud nemá data uchovaná pomocí `data_retain`, takže ztratí i fokus |
| Typ uložených dat | Kontroluje se jen v ladicím sestavení | Kontroluje se vždy |
| Řádky po příliš dlouhém řádku v `label` | Také skončí třemi tečkami | Tečky má jen řádek, který se nevejde |
| Písmena vyšší než řádek v `label`, například Ů | Vršek se ořízne | Nakreslí se celá, když je `label` pro svůj text dost vysoký |
| Barva `separator` | Z tématu okna | Z `Options.theme`, když je nastavené |
| `labelClick` a `link` | Reagují na všechna tlačítka myši | `label_click` jen na levé, `link` i na prostřední |
| Úzký obsah v `groupBox` | Nadpis se zkrátí | Box je široký aspoň jako nadpis |
| Různě široké strany okraje v `groupBox` | Zapíše se chyba do logu | Použije se největší |
| Zvýraznění po zvednutí prstu | Widget zůstane zvýrazněný | Skončí |
| Více prstů na jednom widgetu | Kterýkoli může stisk dokončit nebo posunout posuvník | Každý prst dokončí jen svůj stisk |
| Widget, který během stisku přestane zpracovávat události | Myš si nechá, ostatní widgety nedostávají kliknutí | Po puštění tlačítka o myš přijde |
| Rámeček fokusu a textový kurzor, když je aktivní jiné okno operačního systému | Zůstanou vidět | Skryjí se, fokus zůstane |
| Tab po zmizení widgetu s fokusem | Začne od prvního widgetu | Pokračuje od místa widgetu |
| Tab po kliknutí mimo widgety | Může začít od místa staršího kliknutí | Začne od posledního kliknutí, které zrušilo fokus |
| Šipky v `radioGroup` | Jen přesunou fokus | Volbu i vyberou |
| Tab do `radioGroup` | Na volbu, která měla fokus naposledy | Na vybranou volbu |
| Tab do `focusGroup` | Fokus dostane skupina a widget v ní až v dalším snímku | Widget ho dostane hned |
| Puštění tlačítka v GUI nad cizím obsahem | Patří tomu, nad čím je myš | Patří tomu, nad čím bylo tlačítko stisknuté |
| Puštění klávesy v GUI nad cizím obsahem | Patří tomu, co má fokus | Patří tomu, co dostalo stisknutí |
| Podokno vytvořené uvnitř `tabIndexGroup` | Tab v něm nezačne, dokud v něm nemá fokus žádný widget | Na skupině nezáleží |
| Šipky ve stejném snímku s jinými událostmi | Zpracují se až po nich | Zpracují se v pořadí |
| Přesun fokusu, kliknutí, posouvání obsahu a změna posuvníků klávesami s Ctrl, Alt nebo Cmd | Funguje jako bez nich | Nic neudělá |
| Klávesy, které v `textEntry` nic neznamenají | Nikdy se nezpracují | Zpracují se kromě F1 až F24 a kláves s Ctrl nebo Cmd |
| Easing elastic a back | Vlastní vzorce | Vzorce z `core:math/ease`, mírně se liší |
| Animace s nulovou délkou | V některých případech nikdy neskončí | Skončí v dalším snímku |
| Opakovaná animace s omezeným pohybem | Zmizí | Zůstane na začátku, `spinner` se kreslí bez pohybu |
| Běžící animace widgetu, který se vrátí | Najde se podle stejného ID | Najde se také, běžící animace ID drží |
| Změna směru `animate` uprostřed | Začne od začátku | Pokračuje z aktuálního stavu |
| Opakovaný požadavek na skrytí nebo zobrazení pomocí `animate`, které už běží | Začne od začátku, takže při požadavku v každém snímku nikdy neskončí | Nemá vliv |
| Hodnota `slider` mimo rozsah 0 až 1 | V ladicím sestavení program skončí | Zobrazí se jako nejbližší mez a zůstane, dokud ji uživatel nezmění |
| Výsledek `slider` | `true` při každém stisku nebo pohybu | `true`, jen když se hodnota změnila |
| Barvy ikon | `color_text` násobí barvy ze souboru | `color_text` platí, jen když ikona nemá barvy ze souboru ani vlastní |
| Ikona, která nejde přečíst | V logu je její jméno | V logu je místo, kde se ikona použila |
| Ikona, která nemá dost místa | Stlačí se v jednom směru, otočená vypadá zkoseně | Zmenší se a poměr stran zůstane |
| Změna ikony na stejné adrese | Kreslí se původní | Kreslí se nová |
| Cache obrázků | Klíče jsou hashe, různé obrázky mohou dostat stejný | Klíče obsahují celé hodnoty |
| Dva obrázky se stejnou adresou a různou délkou | Soubor se hledá jen podle adresy | Jsou to různé obrázky |
| Změna obrázku během snímku | Může se změnit i tam, kde už je nakreslený | Změní se až od daného místa |
| Dva widgety se stejným `tag` nebo neukončený widget | Chyba se loguje v každém snímku | Chyba se zaloguje jednou |
| Poškozený obrázek | Chyba se loguje v každém snímku | Chyba se zaloguje jednou |
| Nulová šířka nebo výška v `min_size_content` obrázku | Použije se tak, jak je | Dopočítá se z poměru stran obrázku |
| Otočený obrázek, který je vidět jen díky otočení | Nenakreslí se | Nakreslí se |
| Ninepatch z obrázku s různou šířkou a výškou | Nakreslí se špatně | Nakreslí se správně |
| Ninepatch v měřítku, které není celé číslo | Každá část se zaokrouhluje zvlášť, mohou vzniknout mezery nebo překryvy | Zaokrouhluje se celý ninepatch a jeho okraje, části na sebe vždy navazují |
| Styl `.Highlight` v tématu Windows 98 | Šedý jako ostatní styly, takže vyplněná část `progress` a `slider` není vidět | Tmavě modrý s bílým textem |
| Klávesy po odstranění widgetu s fokusem | Oblast s posuvníkem je ignoruje hned | Ještě jeden snímek je může použít |
| Posun k widgetu s fokusem ve vnořených oblastech | Vnější se posune, jen když byl widget celý uvnitř vnitřní | Posunou se všechny |
| Svislý tah prstem ve vodorovné oblasti uvnitř svislé | Neposune nic | Posune vnější |
| Page Up a Page Down v oblasti, kde je vše vidět | Zpracují se, ale nic neudělají | Dostane je vnější oblast |
| `lock_visible` a vodorovný posun | Posune se na začátek | Zůstane |
| `lock_visible` blízko konce obsahu | Obsah může poskočit | Drží se na místě |
| `lock_visible`, když v minulém snímku nic nebylo vidět | Nenakreslí se nic | Nemá vliv |
| `lock_visible`, když první viditelný widget zmizel | Prázdná oblast může zůstat do další události | Prázdný je jen jeden snímek |
| `user_scroll` | Bez posuvníku | I s posuvníkem |
| Tažení posuvníku | Začne po 3 pixelech | Začne hned |
| Tabulátor | Kreslí se jako chybějící znak | Je široký jako 4 mezery |
| Dvojklik v textu | Bez časového omezení | Do půl sekundy |
| Shift s kliknutím v textu | Začne nový výběr | Rozšíří výběr |
| Pohyb nahoru a dolů v textu | Kratší řádek změní vodorovnou polohu | Vodorovná poloha se pamatuje |
| Výběr celého textu | Kurzor je na začátku | Kurzor je na konci |
| Kopírování bez výběru | Vymaže schránku | Nic neudělá |
| Slovo, které se nevejde za text s jiným fontem | Může se rozdělit | Začne na dalším řádku |
| Texty s různými fonty na jednom řádku | Na stejném účaří až od druhého snímku | Na stejném účaří hned |
| Šířka `textLayout` s widgetem v levém rohu | Widget nezahrnuje | Widget zahrnuje |
| Přechod v `textLayout` | Začíná v každé části textu znovu | Pokrývá celý widget |
| Ctrl+Alt+C | Kopíruje | Nekopíruje, protože na některých klávesnicích píše symbol |
| Vybraný text na Linuxu | Do primárního výběru se nezapisuje | Zapíše se, vloží ho prostřední tlačítko myši |
| Vložení prostředním tlačítkem | Na místo kurzoru | Na místo pod myší |
| Skládané znaky (IME, mrtvé klávesy) | Nezobrazují se v poli | Zobrazí se podtržené na místě kurzoru |
| Kopírování a vyjmutí hesla | Funguje | Nic neudělá |
| Události ve stejném snímku v `textEntry` | Pohyb kurzoru na řádcích se provede až po úpravách textu | Zpracují se v pořadí |
| Šířka `textEntry` | Závisí na textu, když ji neomezuje `max_size_content` | Na textu nezávisí |
| Slova při mazání v `textEntry` | Končí jen mezerou nebo novým řádkem | Stejná jako při pohybu kurzoru |
| Smazání části řádku v `textEntry` | Po znak nového řádku | Po konec zobrazeného řádku, i zalomeného |
| Pohyb o slovo, když je něco vybrané | Jen zruší výběr | Zruší výběr a posune kurzor |
| Enter na numerické klávesnici v `textEntry` | Nic neudělá | Funguje jako Enter |
| Vrácení změn v `textEntry` | Není | Ctrl+Z a Ctrl+Y, na macOS Cmd+Z a Cmd+Shift+Z |
| Výběr textu prstem | Ťuknutí vybere slovo nebo výběr ukončí | Slovo vybere podržení, ťuknutí jen přesune kurzor |
| Pohyb prstu po vybrání slova | Posouvá obsah | Vybírá další slova |
| Úchyt textu bez výběru | U kurzoru jsou oba úchyty | Jeden úchyt posouvá kurzor |
| Tažení úchytu textu přes druhý | Zastaví se u něj | Výběr pokračuje na druhé straně |
| Úchyty textu u okraje okna | Mohou být mimo okno | Jsou vždy uvnitř |
| Dotyková nabídka textu | V pravém horním rohu widgetu, vždy se všemi tlačítky | U výběru, jen s tlačítky, která jde použít |
| Znaky, které nepatří do celého čísla v `textEntryNumber` | Vynechají se, z `1.5` vznikne `15` | Čárka, tečka a znaménko zůstanou a text je neplatný |
| Čárka v desetinném čísle | Vynechá se, z `1,5` vznikne `15` | Zůstane a text je neplatný |
| Číslo, které se nevejde do svého typu | `Invalid` | `Too_Big` nebo `Too_Small` |
| Opuštění prázdného `textEntryNumber` | Zůstane prázdné | Zobrazí znovu hodnotu jako `textEntryColor` |
| Napsání nepovoleného znaku | Smaže výběr | Nic neudělá |
| Výsledek `sliderEntry` | `true` při každém stisku nebo pohybu | `true`, jen když se hodnota změnila |
| Text pro psaní v `sliderEntry` | 3 desetinná místa, použijí se, i když je uživatel nezmění | Všechny číslice, bez změny textu hodnota zůstane |
| Úzký `sliderEntry` s dlouhým popiskem během psaní | Zmenší se | Velikost se nemění |
| Šipky v `sliderEntry` bez intervalu | Mění hodnotu o 5 %, nula se nemění | S oběma mezemi ji mění o 5 % rozsahu, nula se mění také |
| Interval v `sliderEntry` | Zaokrouhlení může překročit meze | Hodnota je vždy v mezích |
| Fokus ve `FloatingWidget` | Jeho widgety ho nikdy nedostanou, takže do nich nejde psát | Widget ho dostane kliknutím nebo pomocí `focus_set` |
| Zmizí podokno s fokusem | Fokus dostane nejvyšší z těch, která se nedrží nad jiným | Dostane ho to, které ho mělo předtím |
| Objeví se modální podokno | Fokus si vezme, jen když to udělá jeho widget | Fokus dostane vždy |
| Nové podokno nad jiným | Může se dostat mezi starší podokno a podokna nad ním | Zařadí se až za ně |
| První snímek `FloatingWidget` | Může se zobrazit na špatném místě | Nezobrazí se, dokud není známá velikost |
| Vnější okraj `FloatingWidget` | Zachytává myš | Patří podoknům pod ním |
| Zvýraznění pod myší, když podokno zmizí | Změní se až s další událostí | Změní se hned |
| `placeOnScreen` v neobvyklých případech, například když `spawner` zakrývá celou obrazovku | Obdélník může skončit mimo obrazovku nebo mít zápornou velikost | Obdélník vždy zůstane na obrazovce |
| `placeOnScreen`, když je před `spawner` méně než 24 jednotek místa | Obdélník může být tak malý, že není vidět | Má aspoň 24 jednotek, ale může `spawner` zakrýt |
| `scrollTo` a `scrollDrag` ve `FloatingWidget` | Posouvají oblast pod ním | Oblasti mimo podokno se neposouvají |
| Podokno vytvořené během kreslení do textury | Nakreslí se do textury | Vždy se nakreslí na obrazovku |
| Kreslení do textury v podokně | Odloží se, dokud se cíl nevrátí zpět | Proběhne hned |
| Přenesení `floatingWindow` dopředu | Kliknutím na `windowHeader` | Kliknutím kamkoliv do okna |
| Kliknutí do okna, které se drží nad jiným | Pořadí se nezmění | Dopředu se přenese i okno pod ním |
| Změna velikosti `floatingWindow` tažením | Okraj skočí pod myš | Okraj zůstane stejně daleko od myši |
| Tažení horního okraje `floatingWindow` nad okno operačního systému | Posune i dolní okraj | Horní okraj se zastaví |
| Tažení `floatingWindow` za hranici a zpět | Okno se posune vůči myši | Okno zůstane na stejném místě pod myší |
| Dva prsty na okrajích `floatingWindow` | Přetahují se o okno | Druhý prst se ignoruje |
| `floatingWindow`, které má zadanou jen šířku nebo výšku | Druhý rozměr je nulový | Druhý rozměr se převezme od potomků |
| Nové `floatingWindow` přesně přes jiné | Odsune se jen od okna, na které se vystředí, zbytek určuje `window_avoid` | Vždy se odsune od všech |
| Titulek ve `windowHeader` | V úzkém okně se překrývá s tlačítkem a textem | Zkrátí se |
| Zavření hlavního okna, když je otevřené `osWindow` | Jen změní `open_flag` hlavního okna | Navíc pošle událost `QUIT` |
| Zavření `osWindow` | Aplikace se ho dozví až v dalším snímku | `open` se změní před vytvořením potomků, takže aplikace může okno nechat otevřené |
| Dvě `osWindow` se stejným ID | Obě kreslí do jednoho okna | Zobrazí se jen první, chyba se zaloguje jednou |
| `osWindow`, které nejde vytvořit | Zkouší se znovu v každém snímku | Zkusí se jednou, potom se `open` změní na `false` |
| Nastavení `osWindow` | Téma a pořadí tlačítek se zkopírují při vytvoření | Všechna nastavení i fonty se kopírují v každém snímku |
| VSync s více okny | Na obnovení displeje čeká každé okno | Čeká jen hlavní okno |
| Počet `osWindow` | Ve výchozím stavu nejvýš 5 | Bez omezení |
| Tlačítko, které vrátí `popWindow` zpět | Zakrývá obsah v rohu, existuje jen s `pop_flag` | Je v záhlaví nad obsahem, existuje vždy |
| Velikost `popWindow` v operačním systému | Počáteční velikost hlavního okna | Stejná jako u plovoucího okna |
| Poloha `popWindow` po návratu | Zapomene se | Je stejná jako předtím |
| Zavření `popWindow` bez `open_flag` v operačním systému | Neudělá nic | Vrátí ho mezi plovoucí |
| Výběr položky menu | Menu musí zavřít aplikace | Menu se zavře samo, pokud není nastavené `keep_open` |
| Fokus po zavření menu | Zůstane v liště menu, po kontextovém menu ho nemá žádný widget | Vrátí se widgetu, který ho měl předtím |
| Šipky doleva a doprava v podmenu vodorovného menu | Doleva zavře podmenu, doprava nedělá nic | Otevřou sousední podmenu |
| Podmenu otevřené myší z plovoucího menu | Dostane fokus hned | Dostane ho, až na něj najede myš, nebo šipkou doprava |
| Pohyb myši k podmenu přes jiné položky | Jiné položky reagují podle úhlu ke středu podmenu, i ve vodorovném menu | Nereagují, když myš míří k okraji podmenu, pokud se nezastaví. Jen ve svislém menu |
| Kliknutí na otevřené podmenu v liště menu | Zavře ho při puštění tlačítka | Zavře ho při stisknutí tlačítka |
| Položka s podmenu | Vypadá jako ostatní | Má ve svislém menu šipku |
| Více kontextových menu na stejném místě, otevření prstem | Reagují všechna | Otevře se první |
| Stisknutí tlačítka na podmenu a puštění na zaškrtávátku v menu | Nedělá nic | Změní zaškrtávátko |
| Výsledek `dropdown` | `true` i po výběru stejné položky | `true`, jen když se volba změnila |
| Index mimo položky `dropdown` | V ladicím sestavení program skončí | Zobrazí se, jako by nebylo vybráno nic |
| Jména v `dropdownEnum` | Stejná jako v kódu | S mezerami místo podtržítek, jde nastavit jiná |
| Prst na `dropdown` | Otevře ho hned, i když chce uživatel posouvat | Otevře ho až po ťuknutí |
| Šipka v `DropdownWidget` s vlastním obsahem | Musí ji přidat aplikace | Zobrazí se vždy |
| Zvýrazněná položka po otevření `suggestion` a `comboBox` | První, takže Enter vždy něco vybere | Žádná, takže Enter potvrdí napsaný text |
| Šipka dolů na poslední položce `suggestion` | Zůstane na ní | Není zvýrazněná žádná, další šipka zvýrazní první |
| `suggestion` bez položek | Zobrazí prázdné menu | Nezobrazí nic |
| Escape v textovém poli se zavřeným `suggestion` | Zpracuje se | Zůstane pro ostatní widgety |
| `tooltip` bez `delay` | Objeví se hned vpravo od widgetu | Objeví se po půl sekundě pod widgetem |
| Přejíždění myší mezi widgety s tooltipem | Každý čeká na svůj `delay` | Další se objeví hned |
| Stisknutí tlačítka myši nad widgetem s tooltipem | Tooltip zůstane | Tooltip zmizí |
| Prst na widgetu s tooltipem | Zobrazí tooltip hned | Zobrazí ho po podržení, nad widgetem |
| Myš nad tooltipem, který není interaktivní | Widgety pod ním nereagují | Widgety pod ním reagují |
| Dlouhý text v `tooltip` | Šířka není omezená | Široký nejvýš 400 logických jednotek |
| První snímky tooltipu | Může se zobrazit ve špatné velikosti | Nezobrazí se, dokud není známá velikost |
| Escape v dialogu | Nedělá nic | Zavře dialog jako `Cancel` |
| Dlouhá zpráva v dialogu bez `max_size` | Dialog je široký jako okno operačního systému | Řádky jsou dlouhé nejvýš 400 logických jednotek |
| Více dialogů přidaných ze stejného místa v kódu | Poslední nahradí předchozí bez zavolání `callafterFn` | Zobrazí se všechny |
| Více toastů přidaných ze stejného místa v kódu | Poslední nahradí předchozí | Zobrazí se všechny, jen stejná zpráva se neopakuje |
| Kliknutí na toast | Nedělá nic | Zavře toast |
| Dlouhý text v `toast` | Jeden řádek | Široký nejvýš 400 logických jednotek |
| Toast v okně, které není zobrazené | Čeká na okno | Zobrazí se v celém okně operačního systému |
| Otevřený souborový dialog | Program stojí, dokud ho uživatel nezavře | GUI se dál kreslí |
| Přenesení `floatingWindow` dopředu | Zakryje toasty celého okna | Toasty zůstanou nahoře |
| Potomek širší než `flexbox` | Ořízne se jeho konec, při vystředění i začátek | Zmenší se |
| Vystředění ve `flexbox` po změně jeho šířky | Může být špatně až do další události | Opraví ho další snímek |
| `expand` společně s `rect` uvnitř `scale` | Velikost nepočítá s měřítkem | Potomek vyplní obsah |
| Sbalení `paned` | Změní `split_ratio` na 0 nebo 1, později na polovinu nebo `uncollapse_ratio` | Poměr zůstane stejný |
| `paned`, které je sbalené už v prvním snímku a má vlastní `split_ratio` | Zobrazí kousky obou částí | Zobrazí jednu část |
| Změna velikosti `paned` v jeho prvních snímcích | Může se sbalit nebo rozbalit animací | Hned má správný stav |
| Tažení úchytu `paned` | Po pár pixelech skočí pod myš | Zůstane stejně daleko od myši |
| Úchyt `paned` přetažený až k okraji | Zakrývá obsah, například posuvník | Má vlastní místo |
| Stisknutí úchytu `paned` | Vezme fokus ostatním widgetům | Fokus zůstane |
| Šipky v `tabs` | Jen přesunou fokus | Kartu i vyberou |
| Tab do `tabs` | Na kartu, která měla fokus naposledy | Na aktivní kartu |
| Aplikace změní aktivní kartu, která není vidět | Karty se neposunou | Karta se posune tak, aby byla vidět |
| Zavření karty | Aplikace přidá vlastní tlačítko | Křížek, prostřední tlačítko myši a Delete, když je nastavené `open` |
| Fokus po odstranění karty, která ho měla | Nemá ho žádný widget | Dostane ho aktivní karta |
| Kam `reorder` přesune položku | Před položku pod myší, jinak na konec | Na pozici, která je tažené položce nejblíž |
| Volné místo při tažení v `reorder` | Velké jako položka pod myší | Velké jako tažená položka, seznam tedy nemění velikost |
| Tažení mimo `reorder` | Volné místo je na konci | Volné místo je tam, kde položka byla |
| Řádky v `TreeWidget` | Vypadají jako tlačítka | Pozadí mají, jen když jsou vybrané nebo pod myší, vzhled z DVUI vrátí `buttons` |
| Šipka a ikona v `TreeWidget` | Vytvoří je aplikace, v příkladech je šipka vpravo | Vytvoří je strom, obojí je vlevo |
| Šířka řádků v `TreeWidget` | Podle obsahu | Jsou roztažené |
| Vnořené větve sbalené větve v `TreeWidget` | Zapomenou, že byly rozbalené | Zůstanou rozbalené, dokud je strom zobrazený |
| Větev v `TreeWidget` rozbalená už v prvním snímku | Objeví se animací | Je rozbalená hned |
| Kliknutí na větev v `TreeWidget`, která se sbaluje | Sbaluje se od začátku | Rozbalí se ze své aktuální velikosti |
| Puštění řádku `TreeWidget` | Jen před jiný řádek | Před něj, za něj, nebo do větve |
| Tažená větev v `TreeWidget` | Zmizí ze stromu a pluje u myši | Zůstane ve stromu, u myši je její text |
| Widget s fokusem ve větvi, kterou sbalí aplikace | Ztratí fokus | Fokus dostane větev |
| Cíl pod myší při přetahování mezi widgety | Zvýrazní ho aplikace | Zvýrazní se sám |
| Přetahování mezi widgety prstem | Začne hned | Začne po podržení, jinak prst posouvá obsah |
| Souběžné přetahování více prsty | Jde | Přetahovat jde jen jedna hodnota |
| Obsah `cacheSize` | Vytváří se, jen když je vidět, takže může mít v prvním snímku špatné rozložení | Vytváří se už blízko viditelné části |
| Klávesa Tab v řádcích s `cacheSize` | Dojde jen na viditelné řádky | Dojde i na řádky vzdálené méně než 200 logických jednotek, takže obvykle projde všechny |
| Změna šířky `cacheSize` | Neviditelný obsah má dál starou velikost | Velikost se opraví, když se šířka přestane měnit |
| Fokus nebo tažení v `cacheSize`, které není vidět | Skončí | Pokračuje |
| `cacheSize`, které je zpočátku prázdné | Nikdy nezobrazí, co se do něj přidá později | Zobrazí to |
| Šedá nebo černá v `colorPicker` vybraná posuvníky RGB nebo zápisem | Odstín se změní na červený | Odstín zůstane |
| Šipky na pruhu odstínu v `colorPicker` | Odstín mění všechny čtyři | Jen ty ve směru pruhu, ostatní přesunou fokus |
| Průhledná barva v `colorPicker` bez `alpha` | Její text je označený jako chyba | Text je bez průhlednosti, která se nemění |
| Nové řádky v `grid`, které potřebují víc místa | Oříznou se, dokud aplikace nezavolá `autoSize` | Zvětší se |
| Změna velikostí v `grid` | Viditelný obsah se posune | První viditelná buňka zůstane na místě |
| Sloupec `grid`, který při zjišťování velikostí není vidět | Bude široký 10 jednotek | Šířku dostane, až se objeví |
| Velikosti sloupců a řádků v `grid` | Mohou být ve zlomcích pixelu | Zaokrouhlí se nahoru na celé pixely |
| `grid`, který je zpočátku prázdný | Šířky sloupců se určí podle záhlaví a zůstanou | Určí se, až když má nějaké řádky |
| Miliony řádků v `grid` | Polohy jsou `f32`, takže řádky přesně nenavazují, a každý snímek sčítá výšky od začátku | Řádky navazují přesně a jejich počet rychlost neovlivňuje |
| Stav widgetů v buňkách `grid` po seřazení | Zůstane na stejné pozici | S `key` putuje s řádkem |
| Tažení okraje sloupce v `grid` | Mění i sloupce před ním, takže okraj nemusí zůstat pod myší | Sloupce před ním zůstanou stejné |
| Zúžení sloupce v `grid` pod nejmenší šířku | Zužují se další sloupce vlevo | Dál se nezužuje |
| Zmenšení sloupců `grid`, které se nevejdou | Všechny ve stejném poměru | Nejdřív ty, které jsou širší než jejich obsah |
| Výška řádků `grid` po změně šířky sloupců | Zmenší se jen po `autoSize` | Zjistí se znovu |
| Šířky sloupců `grid` nastavené uživatelem po změně zvětšení | Zůstanou jako všechny ostatní | Zůstanou, ostatní se zjistí znovu |
| Widget v buňce `grid` s kurzorem | Fokus dostane, jen když aplikace zavolá `focusOnWidget` | Fokus dostane sám |
| Buňka `grid` s více widgety | Tab je přeskočí, jde rovnou na další buňku | Tab je projde |
| Buňka s kurzorem v `grid`, jejíž widget má fokus | Není zvýrazněná | Je zvýrazněná |
| Vynechané buňky v `grid` | Kurzor je přeskočí | Chovají se jako prázdné |
| Posouvání `grid` myší | Kurzor se přesune na nejbližší vytvořenou buňku | Kurzor zůstane |
| Page Up a Page Down v `grid` | Posouvají obsah | Přesunou kurzor |
| Ctrl+Tab v `grid` | Jako Tab | Opustí tabulku |
| První kliknutí do `grid` bez fokusu | Jen dá fokus | Buňku i aktivuje |
| Výběr řádků v `grid` | Není | Zapne ho `select_rows` |
| Upravovaný text v `grid`, který uživatel odroluje | Nový text se ztratí | Nový text se potvrdí |
| Šipky nahoru a dolů při úpravě textu v `grid` | Pohybují se v textu | Jednořádkový text potvrdí a přesunou kurzor |
| F2 v `grid` | Nic | Začne upravovat text |
| Klávesy stisknuté ve stejném snímku jako ta, která začne nebo ukončí úpravu v `grid` | Ztratí se, nebo je dostane stará buňka | Dostane je správná buňka |
| Roztažené řádky a widgety přes víc sloupců s `layout_only` u `grid` | Nejsou | `grid_layout` je umí |
| Málo místa pro `grid` s `layout_only` | Obsah se posouvá | Nejdřív se zmenší sloupce a řádky s `expand` |
| Rozsah osy `plot` zadané aplikací bez `min` nebo `max` | V prvním snímku se zapíše do osy a pak se nemění | Vždy odpovídá aktuálním datům |
| `plot` po změně dat | Rozsah je z minulého snímku | Rozsah je ze stejného snímku |
| Osa `plot` beze jména | Nemá značky | Má značky, skryje je `no_ticks` |
| Čísla u značek v `plot` | Vždy 2 desetinná místa, na logaritmické ose 4 | Tolik, kolik je potřeba, překrývající se čísla se vynechají |
| Značka přesně na konci lineární osy v `plot` | Chybí | Je tam |
| Menší značky lineární osy v `plot` | Dělí vzdálenost na 4 části | Na 4 nebo 5, aby byly u kulatých čísel |
| Logaritmická osa `plot` s méně než dvěma mocninami | Má nejvýš jednu značku | Má značky u kulatých čísel |
| Velikost značek a mřížky v `plot` | Pixely | Logické jednotky |
| Čára v `plot` na kraji rozsahu | Polovina tloušťky se ořízne | Je celá |
| NaN a nekonečno v `plot` | Graf rozbijí | Přeruší čáru |
| Hodnota pod myší v `plot` | Poslední bod do 3 jednotek od myši, bez formátování | Nejbližší bod do 10 jednotek, formátovaný jako značky a zvýrazněný |
| Výchozí barvy v `plot` | Jedna barva pro vše | Každá čára a skupina sloupců má vlastní |
| Legenda v `plot` | Není | `legend` |
| Odrolované části `Picture` | Chybí | Jsou tam |
| `Picture` v poloprůhledném rodiči | Průhlednost se použije dvakrát | Použije se jednou, soubor poloprůhledný není |
| Průhledné části `Picture` v JPEG | Černé nebo se špatnými barvami | `background`, ve výchozím stavu bílé |
| Ladicí okno a modální podokna | Modální podokno ho může zakrýt a vypnout | Je vždy nad modálními podokny |
| Kliknutí do ladicího okna při výběru widgetu | Výběr ukončí | Funguje, výběr pokračuje |
| Údaje o widgetu, který zmizel | Zmizí z ladicího okna | Zůstanou |
| Font, velikost nebo `padding` změněné v ladicím okně | Některé widgety je nepoužijí nebo jen částečně | Stejné jako v kódu |
| Panel dockingu přesunutý do jiného rozdělení | Widgety v něm ztratí stav | Widgety si nechají stav i fokus |
| Jména panelů v dockingu | Hashují se, dva panely by mohly dostat stejné ID | Porovnávají se celá |
| Změna rozložení dockingu během jeho zobrazení | Není povolená, aplikace musí počkat na konec | Je povolená, použije se v dalším snímku |
| Poškozené rozložení dockingu | Musí to být platný `Snapshot` | Opraví se, neznámé a opakované panely se odeberou |
| Skupina dockingu s nulovou velikostí | Nevytvoří se, widgety ztratí stav | Vytvoří se |
| Stisknutí úchytu v dockingu | Vezme fokus ostatním widgetům a úchyt pak skočí pod myš | Fokus zůstane a úchyt je stejně daleko od myši |
| Místo pro tažený panel dockingu | Zvýrazní se oblast pod myší | Zvýrazní se místo, které panel dostane |
| Kraje celého dockingu | Jen tam, kde pod myší není žádná skupina, obvykle jen na úchytech | 12 jednotek podél všech krajů, nahoře 6 |
| Panel dockingu puštěný na karty | Bude vždy poslední kartou | Půjde na pozici pod myší |
| Panel dockingu puštěný doprostřed vlastní skupiny | Bude poslední kartou | Stane se plovoucím |
| Panel dockingu puštěný zpět na stejné místo | Může změnit velikosti skupin | Nic se nezmění |
| Puštění panelu ke kraji plovoucí skupiny dockingu | Rozdělí plovoucí okno, které pak nefunguje | Plovoucí skupiny rozdělit nejde |
| Tažení za jedinou kartu plovoucí skupiny | Okno zůstane na místě až do puštění | Okno se pohybuje s myší |
| Pořadí plovoucích skupin dockingu | Neukládá se | Uloží se v rozložení |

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
| Barva nebo přechod | `ColorOrGradient` s přechodem uvnitř | `Paint` s ukazatelem na přechod |
| Barva z nastavení | `Options.color` vrací i přechody | `options_paint` vrací i přechody, `options_color` jen barvy |
| Úhly v přechodech | Stupně, nula jde zleva doprava | Radiány, nula jde shora dolů |
| Průhlednost přechodu | Položka `alpha` | Průhlednost jeho barev nebo `alpha` pro vše |
| Velikost kruhového přechodu | Také poloměr v logických jednotkách | Jen podle tvaru nebo pomocí `anchor` |
| Nastavení kreslicích procedur | Struktury | Parametry s výchozími hodnotami |
| Vytvoření fontu | `Font.find` a metody `with*` | `font_make` a změna položek |
| Přidání fontu | `addFont` jen pro obyčejný řez | `font_add` pro libovolný řez, i mimo snímek |
| Tmavé barvy podle operačního systému | Zjistí se jen při vytvoření okna | `theme_system` jde zavolat kdykoliv |
| Výsledky `textSizeEx` | Ukazatele v nastavení | Výsledky `font_text_size_line` |
| `kern_in`, `kern_out` | Zrychlují opakované měření | Nejsou, kerning se pamatuje pro každou dvojici znaků |
| Textury se znaky | Jedna pro každý font a velikost | Jedna pro celé okno |
| Nenastavené možnosti | `?T` | `Maybe(T)` |
| Místo v kódu | `@src()` v každém volání | Doplní se samo, předává se jen z procedur, které widget obalují |
| Konec widgetu s potomky | `defer box.deinit()` | Konec bloku `if dvui.box() { ... }`, nebo `box_begin` a `box_end` |
| Text widgetu `label` | `label` formátuje, `labelNoFmt` ne | `labelf` formátuje, `label` ne |
| Rozhraní pro potomky | `Widget` s ukazatelem a tabulkou funkcí | `Widget_Data` s ukazatelem na `Widget_Procs` |
| Výsledek `spacer` a `separator` | `WidgetData` | Nic, `Widget_Data` jde získat přes `Options.data_out` |
| Zvětšení celého GUI | `Window.content_scale` bez mezí | `Window.zoom` od 0,3 do 5, `Window.content_scale` se dopočítá |
| Čas do dalšího snímku | `end` vrací mikrosekundy | `window_end` vrací `time.Duration` |
| Přidání událostí | Před `begin` i po něm | Jen mezi snímky |
| Kurzor v GUI nad cizím obsahem | Nastavuje ho aplikace podle `cursorRequestedFloating` | Nastaví ho GUI a potom vrátí kurzor aplikace |
| Odkaz na událost | `event_num` | Ukazatel na událost |
| Zpracovaná událost | `e.handle(@src(), wd)` | `e.handled = true` |
| Zachycení myši | `captureMouse`, s `null` ho ukončí | `mouse_capture` a `mouse_release` |
| Klávesové zkratky | Pojmenované řetězci, libovolně mnoho variant | Pole indexované pomocí `Keybind_Name`, dvě varianty |
| Čtvrté a páté tlačítko myši | `four`, `five` | `Back`, `Forward` |
| Vyžádání snímku z jiného vlákna | `refresh` s oknem | `window_wake` |
| Tlačítko s vlastním obsahem | `ButtonWidget` a jeho metody | `button_begin` a `button_end`, `disabled` místo vynechání `processEvents` |
| Widgety, které nejde použít | Jen `grayed` u tlačítka, na které jde stále kliknout | `disabled` v nastavení všech ovládacích prvků |
| `buttonIcon` | Oddělená nastavení tlačítka a ikony | Obojí je v `Button_Icon_Init` |
| Otevření URL | `openURL` s `new_window`, které SDL ignoruje | `url_open` bez něj |
| Hodnota `slider` | Položka nastavení | První parametr |
| Svislý `slider`, `progress` a posuvník obsahu | `dir` nebo `direction` | `vertical` |
| Zarovnání widgetů | `Alignment` s metodami | `alignment_begin`, `alignment_spacer` a `alignment_end` |
| Čas v animacích | Mikrosekundy vůči aktuálnímu snímku | `time.Duration`, začátek a konec ve stejném čase jako `Window.frame_time` |
| Easing | Libovolná funkce | `ease.Ease` z `core:math/ease` |
| `reduce_motion`, `hover_fade_secs` | Globální proměnné | Položky `reduce_motion` a `fade_duration` ve `Window` |
| Nastavení `animate` | `kind` a `duration` jsou povinné | Výchozí je `.Alpha` a 300 ms |
| `AnimateWidget.start`, `startEnd`, `end` | Metody | `animate_show`, `animate_hide` a položka `hidden` |
| Čas snímku | Předává se do `begin` | Vrací ho `Backend.now` |
| Barvy stylů v tématu | Položky `control`, `window` a další | Pole `styles` indexované pomocí `Style` |
| Ikony | Jméno a data | Jen data |
| Barvy ikon ze souboru | `null` v `IconRenderOptions` | `original_colors` v `Icon_Init` |
| Sada ikon | Entypo | Žádná, aplikace si nosí vlastní ikony |
| `buttonLabelAndIcon` | Text je ve struktuře | Text a ikona jsou parametry |
| Soubor s obrázkem | `imageFile` s daty, jménem, interpolací a hlídáním změn | `[]byte`, zbytek je v `Image_Init` |
| Formáty obrázků | Formáty ze stb_image | PNG a JPEG, další z `core:image` po importu |
| Zneplatnění obrázku | `textureInvalidateCache` s hashem | `image_invalidate` se zdrojem |
| Výsledek `image` | `WidgetData` | Nic, `Widget_Data` jde získat přes `Options.data_out` |
| Vlastní textury v cache | `textureAddToCache`, `textureRetain` | Nejsou, použij `texture_from_image` nebo `texture_create` |
| Zdroj ninepatch | Jen soubor s obrázkem | Libovolný `Image_Source` |
| Ninepatch v tématu | Hodnoty ve stylech, pro `content` přímo v tématu | Ukazatele ve `styles`, i pro `.Content` |
| Žádný ninepatch | `Ninepatch.none` | `ninepatch_none` |
| Kolečko myši | Akce `wheel_x` a `wheel_y` myši, kladné hodnoty posouvají nahoru nebo doleva | `Wheel_Event`, kladné hodnoty posouvají dolů nebo doprava |
| `scroll_speed` | Globální proměnná | Položka `Window` |
| `ScrollInfo` | Obsahuje i režimy posouvání, poloha a velikost jsou ve `viewport` | `Scroll_Info` má `offset` jako `f64` a `viewport_size`, režimy jsou jen ve `Scroll_Area_Init` |
| `user_scroll` | Ukazatel v nastavení | Položka `Scroll_Info` |
| `offsetFromMax`, `scrollPageUp`, `scrollPageDown` | Metody | Rozdíl `scroll_max` a `offset`, `scroll_by_pages` |
| `ScrollContainerWidget` | Jde použít samostatně | Je součástí `scroll_area` |
| `scrollTo` | Struktura s obdélníkem | `scroll_to_rect` |
| `scrollDrag` | Volá se při každém pohybu myši | `scroll_drag` se během tažení volá v každém snímku |
| `addText`, `format`, `addTextClick`, `addTextHover`, `addLink` | Metody `TextLayoutWidget` | `text_add`, `text_addf`, `text_click`, `text_hover`, `text_link` v bloku `text_layout` |
| `addTextDone` | Jde zavolat před koncem widgetu | Neexistuje |
| `Selection` | `cursor`, `start` a `end` | `anchor` a `cursor`, viz `text_selection_range` |
| Zkratky, které rozšiřují výběr | Samostatné, například `char_left_select` | Stejné jako pro pohyb, se Shiftem |
| `break_lines` | Výchozí je `true` | `no_break_lines` |
| `process_events_in_deinit` u `TextLayoutWidget` | Vypne události | Opačné `no_events` |
| `cache_layout` | Zrychlí dlouhé texty, ale aplikace nesmí text měnit, nebo musí změnu ohlásit pomocí `textChanged` | Neexistuje, pozice se pamatují vždy a změny se poznají porovnáním |
| Text v `textEntry` | `InitOptions.text` s více druhy úložiště, výchozí je paměť widgetu | První parametr `^strings.Builder` |
| Délka textu v `textEntry` | Bez vlastního pole nejvýš 10 000 bajtů | Bez omezení, dokud není nastavený `limit` |
| `text_initial`, `textSet`, `textGet` | Nastavení a metody | Aplikace pracuje přímo s builderem, změnu s možností vrácení udělá `text_entry_set` |
| `text_changed`, `enter_pressed` | Položky `TextEntryWidget` | Výsledky `text_entry` |
| `password_char` | Řetězec | `rune` |
| `scroll_vertical`, `scroll_horizontal` a režimy posuvníků | Jdou nastavit | Určí se podle `multiline` a `break_lines` |
| `filterIn`, `filterOut` | Metody `TextEntryWidget` | `allowed_characters` v `Text_Entry_Init` |
| `wantTextInput` | Obdélník | `text_input_request` s `Text_Input` |
| Výsledky `textEntryNumber` a `textEntryColor` | Struktura s `value`, `changed` a `enter_pressed` | `changed, enter`, důvod chyby je ve `status_out` |
| Hodnota `textEntryNumber` a `textEntryColor` | Nepovinný ukazatel v nastavení | První parametr, vždy povinný |
| `text` a `text_limit` v `textEntryNumber` | Jdou nastavit | Neexistují |
| Průhlednost v `textEntryColor` | `allow_alpha`, vlastní chyba | `no_alpha`, chyba je `Invalid` |
| Hodnota `sliderEntry` | `f32` v nastavení | První parametr, libovolný celočíselný nebo desetinný typ |
| `sliderVector` | Existuje | Neexistuje, stačí cyklus |
| Vlastní podokno | Každý widget volá `subwindowCurrentSet`, `subwindowAdd`, `captureMouseMaintain`, `clipSet` a `RenderFrontToBack` | `subwindow_begin` a `subwindow_end` |
| `mouse_events`, `stay_above_parent` | Výchozí je `true` | `ignore_mouse` a `raisable`, mají opačný význam |
| `focusWidget` v jiném podokně | Potřebuje i ID podokna | `focus_set` si podokno najde sám |
| `nav_key_dir` ve `focusGroup` | Položka nastavení | `dir` ve `Focus_Group_Init` |
| `focusNext`, `focusPrev` | Metody `FocusGroupWidget` | Neexistují |
| `tabIndexGroup` | `id_extra` a `tab_index` ve struktuře | `tab_index` je parametr, `id_extra` není potřeba |
| Poloha podoken | `Rect.Natural`, zahrnuje škálování obsahu | `Rect` v logických jednotkách celého okna. `Rect_Natural` škálování obsahu nezahrnuje |
| `floatingWindow` a `windowHeader` | Výsledek `windowHeader` se předává do `dragAreaSet` | `window_header` nastaví oblast pro posouvání sám |
| `osWindow` | Nastavení okna a `Window`, obsah je bez pozadí | `Os_Window_Init` a `Options` boxu, který vyplňuje okno |
| `pop_flag`, `open_flag`, `rect_or_size`, `right_str` v `popWindow` | Položky nastavení, `rect_or_size` nic nedělá | `popped`, `open`, `rect`, `text` |
| `icon`, `fullscreen`, `hidden` v `osWindow` | Existují | Neexistují, aplikace použije okno z SDL |
| `open_flag` a `close` ve `floatingWindow` | Existují | Neexistují, aplikace nastaví svou proměnnou |
| `autoSize`, `autoPosition` | Metody | `floating_window_auto_size`, `floating_window_center` |
| `resize`, `stay_above_parent_window` | Položky nastavení | `no_resize`, `above_parent` |
| `rect` ve `FloatingWindowWidget.InitOptions` | `Options.rect` má při otevření přednost | Má přednost před `Options.rect`, pokud není nulový |
| `dragPreStart`, `dragStart`, `dragging` | Tažení si pamatuje okno | `mouse_dragged` řekne, zda uživatel táhne, polohu si pamatuje widget |
| `dragName`, `drag_name` v `eventMatch` | Tažení má jen jméno, hodnotu si pamatuje aplikace | `drag_source` a `drop_target` přenášejí hodnotu, cíl ji přijme podle typu |
| Podmenu | `menuItemLabel` se `submenu` vrátí obdélník, který se předá do `floatingMenu` | Blok `submenu` |
| `context` | `activePoint` vrátí bod, který se předá do `floatingMenu` | Blok `context_menu` |
| `menuItemLabel`, `menuItemIcon` | Dvě funkce, vrací nepovinný obdélník | `menu_item` s textem a `icon`, výsledek je `bool` |
| Roztažení položek menu | Každá položka potřebuje `expand` | Položky svislého menu jsou roztažené |
| `highlight_only`, `focus_as_outline` | Existují | Neexistují |
| `close` ve `floatingMenu` | Metoda | `menu_close` |
| `hold_menu_duration_ns` | Nanosekundy | `hold_duration` ve `Window` je `time.Duration` |
| `dropdown` a `dropdownEnum` | Volba je union `DropdownChoice` | Volba je ukazatel na hodnotu nebo na `Maybe` |
| `null_selectable` | Výchozí je `true` | `no_clear` s opačným významem |
| `DropdownWidget` | `dropped`, `addChoice`, `addChoiceLabel` | Blok `dropdown_menu` s `menu_item`, nebo `dropdown_begin`, `dropdown_open` a `dropdown_end` |
| `selected_index` v `DropdownWidget` | Nastavení celého widgetu | `selected` v `Menu_Item_Init` |
| `suggestion` | Volá se, než `TextEntryWidget` zpracuje události, položky přidává `addChoice` | Blok za `text_entry` s `menu_item` |
| `open_on_focus`, `open_on_text_change` | Výchozí je `true` | `no_open_on_focus`, `no_open_on_text` |
| `button` v `suggestion` | Existuje | Má ho jen `combo_box` |
| `comboBox` | Vrátí strukturu, texty se předají až do `entries` | Jedna procedura, texty jsou parametr a vybraný index je v `chosen_out` |
| `from` v `popup` | Bod | Obdélník v pixelech, okno je pod ním nebo nad ním |
| `tooltip` | Formátuje text, `active_rect` je povinný | Neformátuje ho, místo určuje předchozí widget nebo `rect` |
| `FloatingTooltipWidget` | `shown` a `deinit` | Blok `floating_tooltip` |
| `position` tooltipu | `horizontal`, `vertical`, `sticky`, `absolute` | `Right`, `Below`, `Mouse`, `rect` v `Options` |
| `delay` tooltipu | Mikrosekundy, zahrnuje i postupné zobrazení | `time.Duration` bez postupného zobrazení |
| `scale` tooltipu | Existuje | Neexistuje |
| `addTextTooltip` | Metoda `TextLayoutWidget` | `text_tooltip` v bloku `text_layout` |
| Odpověď z dialogu | Jen `callafterFn` | Výsledek `dialog`, nebo `on_close` v `dialog_add` |
| Data pro odpověď | Položky struktury se zkopírují do dat dialogu | `user_data` je ukazatel, který vlastní aplikace |
| `modal` a `default` dialogu | Výchozí je `true` a `.ok`, `null` znamená žádné tlačítko s fokusem | `not_modal` a `default_button`, `.None` znamená žádné tlačítko s fokusem |
| `dialogAdd`, `toastAdd`, `displayFn` | Zobrazí libovolný obsah | Neexistují, aplikace použije `floating_window` nebo `floating_widget` |
| `dialogRemove`, `toastRemove` | Existují | Neexistují, aplikace změní `open` u `dialog` |
| `timeout` toastu | Mikrosekundy, `null` znamená navždy | `duration` je `time.Duration`, navždy je `until_click` |
| `subwindow_id` toastu | Nepovinné ID | `area`, nula znamená celé okno |
| Souborové dialogy | `dialogNativeFileOpen`, `dialogNativeFileOpenMultiple`, `dialogNativeFileSave` a `dialogNativeFolderSelect` z knihovny tinyfiledialogs | `file_dialog` z SDL3 volaný v každém snímku |
| Filtry souborů | Seznam vzorů jako `*.png` s jedním popisem | Více `File_Filter` s příponami jako `png;jpg` |
| `toastsShow` | Bere `Rect.Natural`, přes toasty prochází `toastsFor` | `toasts_show` bere obdélník v pixelech, iterátor není |
| `scale` | Nepovinný ukazatel v nastavení | První parametr je číslo, vždy povinné |
| `virtualParent` | Pamatuje si obdélník kolem svých potomků | Jeho obdélník je obsah rodiče |
| `showFirst`, `showSecond` u `paned` | Metody, potomci patří do `paned` | Bloky `paned_first` a `paned_second`, části jsou widgety s vlastním nastavením |
| `direction`, `collapsed_size` u `paned` | Povinné | `vertical`, bez nastavení se nikdy nesbalí |
| Část zobrazená ve sbaleném `paned` | Vybere ji `animateSplit` na 0 nebo 1 | Proměnná aplikace v `pane` |
| `animateSplit`, `autoFit` | Metody | `paned_animate_ratio`, `paned_autofit` |
| `uncollapse_ratio`, `draw_in_deinit` | Existují | Neexistují |
| `addTab`, `addTabLabel` | Metody `TabsWidget` | `tab` nebo `tab_begin` a `tab_end` v bloku `tabs` |
| `dir`, `draw_focus` u `tabs` | Existují | `vertical`, `no_focus_border` |
| `id_extra` karet | Výchozí je pořadí karty | V cyklu ho nastaví aplikace |
| Tlačítko v kartě | Potřebuje `process_events = false` a volání `processEvents` | Funguje samo, kliknutí na kartu vrací až `tab_end` |
| Výsledek `reorder` | `removed` a `insertBefore` u každé položky a `finalSlot` | `Reorder_Move` za blokem |
| `draggable` v `ReorderWidget` | Potřebuje `reorderable` | `reorder_handle` si svou položku najde sám |
| `reorderSlice` | Druhý index je položka, před kterou se prvek vloží | `to` je pozice po přesunutí |
| `drag_name` u `reorder` | Propojí seznamy se stejným jménem, výsledek skládá aplikace | `reorder_group` kolem seznamů, výsledek je `Reorder_Group_Move` |
| `reorder_id`, `draw_target`, `reinstall` u `reorder` | Existují | Neexistují |
| `TreeWidget.branch` | Metoda, větev bez `expander` je list | `tree_branch` a `tree_leaf` v bloku `tree` |
| `expander` u větve | Ukončí řádek a začne potomky | `tree_branch` je jeden blok, pro vlastní řádek je `tree_branch_content` |
| `indent` u větve | Nastavení `expander` | `margin` v `content` v `Tree_Init` |
| `animation_duration`, `animation_easing` u větve | Nastavení každé větve | `duration` v `Tree_Init`, easing nejde změnit |
| Tlačítko v řádku `TreeWidget` | Kliknutí na něj převezme řádek | Funguje samo |
| Přesouvání větví v `TreeWidget` | `removed` a `insertBefore` u každé větve, vypne ho `enable_reordering` | `drag_value` u řádků a `tree_drop` za nimi |
| `drag_name`, `branch_id` v `TreeWidget` | Propojují stromy a pojmenují větve | Neexistují, stačí `drag_value` |
| `uncached` u `cacheSize` | Metoda, kterou musí aplikace zkontrolovat | Výsledek bloku `cache_size` |
| Hodnota `colorPicker` | `HSV` v nastavení | První parametr je `Color`, `HSV` si pamatuje widget |
| `dir`, `hex_text_entry` u `colorPicker` | Existují | `vertical`, `no_hex` |
| `ColorPickerWidget` | Čtverec a pruh bez posuvníků | `color_picker` se `sliders = .None` a `no_hex` |
| `valueSaturationBox`, `hueSlider` | Jdou použít samostatně | Jsou součástí `color_picker` |
| `colHeader`, `cell` u `grid` | Metody, číslo sloupce a řádku je v nastavení | Bloky `grid_header(col)` a `grid_cell(col, row)` |
| `rowsVisible`, `colsVisible`, `autoSize` u `grid` | Metody | `grid_rows`, `grid_cols`, `grid_auto_size` |
| `scroll_opts` u `grid` | Všechna nastavení `scrollArea` | `info`, `vertical_bar` a `horizontal_bar`, zmenšení sloupců místo vodorovného posouvání zapne `shrink` |
| `resizable` u sloupce `grid` | V záhlaví i v buňce | Opačné `fixed`, jen v záhlaví |
| `headerSortable` u `grid` | Metoda buňky, pořadí drží widget | `grid_sort_button`, pořadí drží aplikace v `Grid_Sort` |
| `moveCursor`, `ensureFocus` u `grid` | Metody | `cursor` v `Grid_Init`, `focus_set` s ID tabulky |
| `cellActivated`, `cellHovered` u `grid` | Metody, druhá při ovládání klávesnicí vrací kurzor | `grid_activated` až za buňkami, `grid_hovered` jen pro myš |
| `editable` u buňky `grid` | Metoda, vždy víceřádková | `grid_editable`, více řádků zapne `multiline` |
| `row` ve `focusOnWidget` a `draw_focus` u buňky | Pohyb po řádcích sestaví aplikace | `cursor_mode = .Row` |
| `layout_only` u `grid` | Nastavení, každá buňka má číslo sloupce a řádku | Widget `grid_layout`, každý potomek je další buňka |
| `line` a `bar` u `plot` | Metody, čáru je nutné ukončit pomocí `stroke` a `deinit` | `plot_line`, `plot_point`, `plot_points`, `plot_bars` a `plot_bar` v bloku `plot` |
| `plotXY` | Graf s jednou čárou a bez os | `plot` s `no_ticks` a `plot_points` |
| Osy `plot` | Ukazatele | Struktury v nastavení |
| `side` u značek v `plot` | `left_or_top`, které je na ose x dole, a `right_or_bottom` | `Near` a `Far`, blízko čísel a daleko od nich |
| `gridline_color` u `plot` | Zapne mřížku | Mřížku zapne `gridlines`, barva je nepovinná |
| `tick_num_max`, přesnost čísel v `plot` | Jsou | Nejsou, `format` může vytvořit jakýkoliv text |
| `Picture` | `start`, `stop`, `deinit`, `png` a `jpg` | `picture_begin`, `picture_end` a `picture_encode` |
| Ladicí okno | `toggleDebugWindow`, společné pro celý program | `Window.debug.open` v hlavním okně |
| Tlačítko „Panic“ a `max_fps` v ladicím okně | Existují | Neexistují |
| Změny nastavení v ladicím okně | Kopie celého nastavení | Jen změněné položky, i ve zkopírovaném kódu |
| Výpis stromu widgetů do JSON | `captureFrame`, `dumpFrame` a další | Neexistuje |
| `dockspace` | `while (dock.panel())` a `end` u každého panelu | `for panel in dvui.dock_panels()` v bloku `dock` |
| `DockLayout` | Uzly s čísly, `splitLeaf`, `insertTab`, `movePanel` a další | `dock_add` vedle panelu se zadaným jménem |
| `Snapshot` rozložení | Zapisuje a čte ho aplikace | Uložit jde přímo `Dock_Layout` |
| `panelInfo` u dockingu | Callback | `panels` v `Dock_Init` |
| Zavření panelu v dockingu | Vždy ho odebere | S `open` rozhoduje aplikace |
| `drawHeaderExtra` u dockingu | Callback | Blok `dock_header` |
| `panel_background`, `tab_options` u dockingu | Nepovinné | `group` a `tab` |
| `onTabContextMenu`, `tab_options_selected`, `close_button_visibility` u dockingu | Existují | Neexistují |
| `floatPanel` u dockingu | Vždy potřebuje obdélník | `dock_float`, bez obdélníku se okno vystředí |
