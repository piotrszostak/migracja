# Decyzje

**Uwaga:** oryginalnego pliku `docs/decyzje.md` nie było na tym komputerze. Ten plik odtworzono 2026-12-17 z sekcji „Zmiany po przeglądzie” w planie (`docs/plan.md`). Decyzje sprzed pierwszego przeglądu znamy tylko z treści planu, bez powodów i odrzuconych wariantów. *Założenia agenta* są oznaczone kursywą.

## 2026-12-17 — założenie projektu
- **Repozytorium i pliki startowe założył agent.** Powód: skryptu `zaloz-projekt` nie ma na tym komputerze (decyzja użytkownika: „Załóż git i pliki sam”).
- **Testy: bats-core i shellcheck** (decyzja użytkownika). Powód: czytelne testy i wyłapywanie typowych błędów basha. Koszt: shellcheck z zależnościami Haskella zajmuje ponad 100 MB. Odrzucone: tylko bats, własny skrypt testowy. Instaluje użytkownik: `sudo pacman -S bats shellcheck`.

## Zmiany po przeglądzie (2026-12-16)
- **Własne programy poza zakresem** (decyzja użytkownika): narzędzie zajmuje się tylko programami z paczek i Flatpaka. Odrzucone: wypisywanie własnych programów w raportach (dawny pkt 12).
- **Skróty: D-Bus, zapasowo TTY** (decyzja użytkownika): sposób rozstrzyga próba w kroku 6. Powód: API kglobalaccel przyjmuje liczby Qt i może nie obsłużyć `[services]` ani niezarejestrowanych akcji. *(Uchylone w czwartym przeglądzie: skróty nie są importowane.)*
- **„Bez śladów użycia” = zero używania i brak widocznego `.desktop`.** Powód: stara reguła („brak pliku w `/usr/bin`”) odznaczała narzędzia wołane przez skrypty.
- **`pacman -Syu` przed instalacją, instalacja jako `repo/paczka`.** Powód: w Archu częściowe aktualizacje są zakazane, a źródło na liście ma być tym zainstalowanym.
- **Baza KDE w trybie WAL:** czytać na miejscu albo kopiować trzy pliki. Powód: większość świeżych zdarzeń jest w `-wal`.
- **D-Bus przez `busctl`/`gdbus`, nie `qdbus6`.** Powód: na świeżym KDE może nie być `qt6-tools`.
- **Otwarte, do decyzji po testach z kroku 5:** czy tryb `--odpowiedzi` ma być zwykłą opcją dla użytkownika, czy tylko do testów.
- *Założenia agenta (do potwierdzenia przy okazji):* normalizacja przez maksimum źródła; `cachedScore` bez zdarzeń = 1 zdarzenie; lista wyboru zawiera wszystkie używane, a raport top 10; kategoria paczki z kilkoma `.desktop` wg najczęściej używanego pliku; zależności z użyciem w rankingu; ostrzeżenie o `~/.var/app` przy zamianie Flatpaka; AUR przez API i `curl`; tryb `--odpowiedzi` do testów; Flatpak w kontenerze tylko na atrapie.

## Zmiany po drugim przeglądzie (2026-12-16)
Wszystkie zaakceptował użytkownik („zastosuj poprawki”).
- **Autostart i skróty `[services]` = na pewno używany.** Powód: KDE nie notuje programów startowanych w ten sposób. Alacritty (główny terminal, `Meta+Return`) ma 0 zdarzeń, a Syncthing startuje z autostartu. Bez tej reguły oba trafiłyby do nieużywanych.
- **Próg w terminalu bezwzględny (co najmniej 2 różne linie), w KDE względny (5% lidera).** Powód: jedno narzędzie z setkami linii (np. `git`) spychało pod 5% programy używane kilka razy.
- **Data ostatniego użycia przy pozycjach.** Powód: łatwiej zdecydować o programach używanych rzadko, ale potrzebnych.
- **Pomijanie zainstalowanych (`--needed`).** Powód: na nowym systemie większość KDE już jest, a import ma się dać powtórzyć po przerwaniu.
- **Najpierw sprawdzenie dostępności i kolizji, potem jedna transakcja, przy błędzie paczka po paczce; `--noconfirm` tylko w `--odpowiedzi`.** Powód: jedna kolizja albo pytanie o dostawcę przerywało całą instalację lub zawieszało test.
- **Sprawdzenie repozytoriów przed propozycją źródeł, z zatrzymaniem.** Powód: przy wyłączonym `multilib` (domyślnie na świeżym Archu) albo brakującym dodatkowym repo import proponowałby fałszywe źródła z Flatpaka lub AUR. Eksport zapisuje więc repo pochodzenia każdej paczki.
- **Skróty: próba w kroku 6 zaczyna się od TTY.** *(Uchylone w czwartym przeglądzie: skróty nie są importowane.)*
- **Warunek pierwszego logowania do Plasmy przed importem skrótów.** *(Uchylone w czwartym przeglądzie.)*
- **Sprawdzenie w próbie, czym załadować Krohnkite w działającym KWin.** *(Uchylone w trzecim przeglądzie: Krohnkite włącza użytkownik.)*
- **Paczki „brak źródła” z pamięci podręcznej pacmana → `pacman -U`.** Powód: inaczej paczki zbudowane lokalnie lub z usuniętych repo przepadają.
- **Tryb `--na-sucho` dla importu.** Powód: pozwala bezpiecznie sprawdzić import na tym systemie i ułatwia testy.
- *Założenia agenta (do potwierdzenia przy okazji):* tylko `~/.config/autostart`, bez `/etc/xdg/autostart`; przy brakującym repo do wyboru jest też „kontynuuj bez nich”; paczki z pliku tylko w zainstalowanej wersji; `--na-sucho` pomija `-Syu`.

## Zmiany po trzecim przeglądzie (2026-12-16)
Wszystkie zaakceptował użytkownik („1–6 ok”, pkt 7 osobno).
- **Otwarte pliki liczą się do używania programu (`initiatingAgent`).** Powód: na starym systemie tylko 70 z 426 zdarzeń to uruchomienia; 356 to pliki otwarte programem (Gwenview 161, Dolphin 144). Programy otwierane kliknięciem w plik (Gwenview, Haruna, LibreOffice) wychodziły jako nieużywane.
- **Eksport zapisuje wszystkie repo, które mają paczkę, a nie jedno „repo pochodzenia”.** Powód: pacman nie zapisuje źródła instalacji, a `pacman -Sl` oznacza paczkę jako zainstalowaną w każdym repo z tą nazwą. Import zgłasza „brak repo” dopiero, gdy nie ma żadnego z nich.
- **Surowe listy paczek i Flatpaków zawsze w eksporcie.** Powód: zabezpieczenie na wypadek błędu w rankingu lub wyborze; kilka linii kodu.
- **`--na-sucho` ze świeżą bazą w katalogu tymczasowym przez `fakeroot`, jak `checkupdates`.** Powód: bez tego próba pracuje na nieaktualnej bazie, a `pacman -Sy` wymaga roota także z własnym `--dbpath`. Odrzucone: doinstalowanie `pacman-contrib` (próba ma niczego nie zmieniać).
- **Historia terminala: pomijanie przedrostków (`env`, `time`, `nohup` itd.), funkcje fisha jako „nieznane”, deduplikacja basha.** Powód: przedrostki zabierały zasługę właściwemu programowi, a powtórzenia w bashu zawyżały liczbę różnych linii.
- **Testy w kontenerze jako zwykły użytkownik z `sudo` bez hasła; zbiorcze zapytania do API AUR.** Powód: skrypt i `makepkg` odmawiają pracy jako root; jedno zapytanie na paczkę jest wolne i obciąża AUR.
- **Krohnkite instaluje i włącza użytkownik; narzędzie przenosi jego ustawienia** (decyzja użytkownika). Powód: instalacja to chwila ręcznej pracy. Odpadają: kopia Krohnkite w eksporcie, `kpackagetool6`, szukanie sposobu na załadowanie skryptu w działającym KWin. Brak Krohnkite przy imporcie: komunikat, ponowne uruchomienie dopisze resztę.
- *Założenia agenta (do potwierdzenia przy okazji):* ustawienia Krohnkite (7 kluczy) też są przenoszone; dopasowanie `initiatingAgent` → `.desktop` w kolejności `<nazwa>`, `org.kde.<nazwa>`, `Exec=`; bez `fakeroot` `--na-sucho` wraca do systemowej bazy z ostrzeżeniem; bez sesji Plasmy ustawienia Krohnkite wczytuje następne logowanie.

## Zmiany po czwartym przeglądzie (2026-12-17)
- **Skróty nie są importowane; import i eksport dają listę zmienionych skrótów z instrukcją ręcznego ustawienia** (decyzja użytkownika). Powód: import skrótów był najtrudniejszą częścią planu (KWin nadpisuje plik w trakcie sesji, D-Bus wymaga liczb Qt, potrzebne pierwsze logowanie i wykrywanie kolizji), a ręczne ustawienie kilkunastu skrótów zajmuje kilka minut. Odrzucone: import przez D-Bus, import przez TTY. Odpadają: tabela liczb Qt, próba w kroku 6, warunek pierwszego logowania, kopia `kglobalshortcutsrc`.
- **Lista skrótów jako plik tekstowy z polami `[ ]` do odhaczania** (decyzja użytkownika: „do druku albo do otwarcia obok Ustawień”).
- *Założenia agenta (do potwierdzenia przy okazji):*
  - lista nie oznacza kolizji, bo KDE samo pyta o zajęty klawisz;
  - ustawienia Krohnkite dalej są importowane automatycznie;
  - w `[services]` klawisze są porównywane jako zbiory, a lista podaje osobno klawisze do dodania i do usunięcia;
  - pusty wpis `[services]` przy pliku bez klawisza domyślnego to pozostałość i nie trafia na listę;
  - skrót do programu, którego nie ma już na starym systemie, trafia tylko do raportu;
  - lista w pliku jest zwykłym tekstem (bez HTML/PDF).

## 2026-12-17 — krok 1 (parsery)
- *Założenie agenta:* klawisze w jednym polu rozdziela znak `\x1f`, a nie `|`. Powód: w prawdziwym pliku skrótów jest klawisz `Meta+|`, więc `|` dawałby niejednoznaczny podział.
- *Założenie agenta:* „repo dystrybucji” rozpoznawane po nazwie (`endeavouros`, `cachyos`, `cachyos-*`); inne repo spoza core/extra/multilib to „dodatkowe” (pkt 11). Pkt 8 planu mówi szerzej („każde repo poza core/extra/multilib”) – kolejność rozstrzygnięta niżej (krok 4).
- *Założenie agenta:* historia terminala dzielona po spacjach, bez obsługi cudzysłowów; ścieżki z tabulatorem lub nową linią nieobsługiwane.

## 2026-12-17 — krok 2 (ranking i raport)
- *Założenie agenta:* kategoria paczki bez używanego i bez widocznego `.desktop`, ale z ukrytym (np. tylko `NoDisplay=true`), pochodzi z pierwszego ukrytego pliku, a nie „Terminal”.
- *Założenie agenta:* wpis autostartu, którego nazwy nie ma wśród plików `.desktop` paczek (np. własny `syncthing.desktop`), przypisywany jest do paczki po pierwszym słowie `Exec=`. Powód: Syncthing na tym systemie nie ma systemowego pliku `.desktop` o tej nazwie.
- *Założenie agenta:* zależności systemowe (np. `linux-firmware`) nie trafiają do listy „paczki systemowe”, tylko jawne.
- *Założenie agenta:* polecenia wbudowane basha (`cd`) i ścieżki z historii (`./skrypt`, katalogi w fish) nie trafiają do „komend bez programu”.
- *Założenie agenta:* układ raportu: kategorie w kolejności z pkt 5 planu, potem Inne i Terminal; w linii wynik, liczby KDE/terminal, data i powód „na pewno”. Lista „bez śladów” i systemowe po przecinku, łamane do 78 znaków.
- **Paczka bez widocznego `.desktop` poniżej progu używania trafia na listę „bez śladów użycia” (zaznaczoną), a nie do nieużywanych** (decyzja użytkownika, 2026-12-17). Powód: inaczej narzędzie z jedną linią w historii (`rsync`, `networkmanager`) wypadało gorzej niż takie bez żadnego śladu. „Nieużywane” to odtąd tylko programy okienkowe. Odrzucone: zostawić narzędzia z jedną linią jako nieużywane.
  - *Założenie agenta:* zależność poniżej progu bez widocznego `.desktop` wypada z wyniku tak jak zależność bez użycia.

## 2026-12-17 — krok 3 (wybór i katalog eksportu)
- *Założenie agenta:* format katalogu eksportu w wersji 1 opisany w `README.md`: pliki `.tsv` z nagłówkiem `#`, wybór jako `wybor.txt` (jedno id w linii) – ten sam format czyta `--odpowiedzi`. Kandydaci (używane, nieużywane, bez śladów) w jednym `programy.tsv` z kolumną `status`, zamiast osobnego pliku „bez śladów”.
- *Założenie agenta:* paczki systemowe nie trafiają do `programy.tsv` ani na listy wyboru (są w raporcie i w surowych listach).
- *Założenie agenta:* „brak źródła” sprawdzany tylko dla wybranych paczek spoza repo. Gdy AUR jest nieosiągalny, status `nieznane` i plik paczki kopiowany na zapas.
- *Założenie agenta:* anulowanie okna whiptail przerywa eksport (zostaje tylko raport). Katalog docelowy musi być pusty albo zawierać wcześniejszy eksport; plik `wersja` powstaje na końcu, więc przerwany zapis nie udaje gotowego eksportu.
- *Założenie agenta:* w liście kategorii najpierw używane (zaznaczone), potem nieużywane; okno ma rozmiar dopasowany do terminala.

## 2026-12-17 — krok 4 (import paczek)
- **Repo dodatkowe (np. `chaotic-aur`) nie mają pierwszeństwa przed repo Archa** (decyzja użytkownika). Kolejność: repo dystrybucji > core/extra/multilib > repo dodatkowe > AUR = Flatpak. Odrzucone: repo dodatkowe przed `extra`.
- *Założenie agenta:* „brak repo” tylko wtedy, gdy paczki nie ma w żadnym włączonym repo nowego systemu i żadne z zapisanych repo nie jest włączone. Paczka dostępna w innym repo nowego systemu (np. `brave-bin` zapisany z `endeavouros`, a na nowym w `chaotic-aur`) instaluje się z niego. Gdy zapisane repo jest włączone, ale paczki w nim już nie ma, import sprawdza AUR.
- *Założenie agenta:* paczka bez repo: najpierw AUR (sprawdzany przy imporcie, nie z eksportu), potem plik z `paczki/`. Bez sieci: plik, jeśli jest, inaczej „brak źródła” z uwagą „AUR nieosiągalny”. Nazwa pliku z `/` jest odrzucana.
- *Założenie agenta:* id z `wybor.txt` nieobecne w `programy.tsv` trafia do „brak źródła” z uwagą, zamiast przerywać import.
- *Założenie agenta:* bez komendy `flatpak` żaden Flatpak nie jest uznany za zainstalowany.
- *Założenie agenta:* świeża baza w `--na-sucho` przez `fakeroot -- pacman -Sy --disable-sandbox` (bez tej opcji pacman 7.1 pada na `failed to chown temporary download directory`, sprawdzone na tym systemie). Baza lokalna zawsze z `/var/lib/pacman/local` (bez czytania `DBPath`). Nieudane odświeżenie (np. brak sieci) = ostrzeżenie i systemowa baza, jak przy braku `fakeroot`.
- *Założenie agenta:* zamiennik szukany tylko dla programów, które wyszły z AUR albo Flatpaka (nie dla „brak repo” ani pliku). Gdy odpowiednik już jest zainstalowany albo wybrany, oryginał i tak jest „zamieniony”, bez drugiego wiersza. Do czasu checkboxów (kolejny plaster) `--na-sucho` pokazuje zamiennik jako wybrany, a oryginał w sekcji „Zamienniki”.
- *Założenie agenta:* ostrzeżenie o danych Flatpaka w próbie pokazywane przy każdej zamianie Flatpaka na paczkę; sprawdzenie, czy `~/.var/app/<id>` istnieje na nowym systemie, dojdzie z listą końcową po instalacji.
- *Założenie agenta:* `import` bez `--na-sucho` na razie odmawia (instalowanie powstaje w kolejnych plastrach kroku 4).

## 2026-12-17 — części pulpitu Plasma i import na inny pulpit
- **Części pulpitu Plasma (grupa paczek `plasma`) nie trafiają do wyboru ani do `programy.tsv`; raport wypisuje je osobno** (decyzja użytkownika). Powód: na nowym systemie z Plasmą już są, a w wyborze były szumem (okno „Ustawienia” tylko z `systemsettings`, `plasma-desktop` w „Narzędziach”). Grupa z pacmana zamiast ręcznej listy nazw. Programy KDE spoza grupy (`kdeconnect`, `kdenlive`) zostają.
  - *Założenie agenta:* `spectacle` i `plasma-systemmonitor` należą do grupy, więc też wypadają z wyboru, choć `spectacle` był używany; raport pokazuje datę jego użycia.
  - *Założenie agenta:* zależność z grupy trafia do raportu tylko ze śladami użycia (jak inne zależności), np. `systemsettings`.
- **Import na starcie rozpoznaje pulpit nowego systemu i poleca, co zrobić; na menedżerze okien pomija Krohnkite, a listę skrótów zapisuje jako ściągę** (decyzja użytkownika, budowa w kroku 7 planu, pkt 18). Powód: użytkownik może przejść z Plasmy na menedżer okien; komunikat „zainstaluj Krohnkite” byłby wtedy mylący. Otwarte: czy eksport ma zapisywać używane części Plasmy (zmiana formatu) – karta przed krokiem 7.

## 2026-12-17 — izolacja projektu
- **bats-core 1.14.0 skopiowany do `tests/bats-core/`** (decyzja użytkownika). Powód: izolacja ukrywa katalog domowy, a `bats` był w `~/.local/bin`, więc testy przestały ruszać. Kopia działa w izolacji i w kontenerze, wersja stała (MIT, pobrane z GitHuba, tylko `bin/`, `lib/`, `libexec/`, `LICENSE.md`). Odrzucone: odsłonięcie `~/.local/bin` w ustawieniach (słabsza izolacja, zależność od komputera).

## 2026-12-17 — start z centrali (formularz, ścieżka szybka)
- **Wybory:** poziom „izolacja”; commity robi agent po każdym sprawdzonym kroku; karty przy każdej decyzji o wyglądzie i działaniu. Wszystkie praktyki „zawsze” poza tymi na prośbę: szkic, prototyp, słownik, makiety, kopia w prywatnym repo, testy w przeglądarce, symulowani użytkownicy, telefon, tryb nauki, przegląd zasad, ocena projektu. Nic pominiętego.
- **Ogólne zasady bez kopii w `CLAUDE.md` projektu** (decyzja użytkownika). Powód: są w osobistym `~/.claude/CLAUDE.md`, kopia dublowałaby je w każdej rozmowie. Projekt dostał tylko `@HANDOVER.md`, „Ten projekt”, „Granice pracy” i linie wzoru, których nie ma w osobistych. Spór „ogólne do `~/.claude/`” kontra „tylko do projektu”: w tym projekcie wygrywa wzór (z izolacją agent i tak nie zapisze w `~/.claude/`). Odrzucone: pełna kopia wzoru.
- **Formatowanie: shfmt** (decyzja użytkownika). Powód: shellcheck szuka błędów, ale nie pilnuje wyglądu kodu. shfmt 3.14.1 z repo Archa, BSD-3, ok. 3,5 MB. Instaluje użytkownik (`sudo pacman -S shfmt`); włączenie w `tests/sprawdz` po instalacji. Odrzucone: bez formatowania.
- *Założenia agenta:* testy w przeglądarce nie mają zastosowania (program terminalowy); `zbuduj` i `narzedzia/` ze wzoru commitowane bez zmian (kontener nie jest potrzebny, bramka sprawdza style tylko przy plikach CSS); termin przeglądu zasad 2027-01-17.

## 2026-12-17 — włączenie shfmt
- *Założenie agenta:* opcje `-i 4 -ci` (4 spacje, wcięte gałęzie `case`), bo tak był już pisany kod: zmiana ok. 100 linii zamiast ok. 3700 przy domyślnych tabulatorach. shfmt rozbija jednolinijkowe gałęzie `case` (`a) x; y ;;`) na kilka linii; przyjęte. Opcje w `tests/sprawdz`, nie w `.editorconfig`, bo podane opcje i tak wyłączają `.editorconfig` w shfmt. Brak shfmt w systemie oblewa sprawdzenie.

## 2026-12-18 — krok 4: wybór źródła w parach
- **Okno tylko z parami zamiennik/oryginał** (decyzja użytkownika). Powód: programy wybrano już w eksporcie; krótkie okno. Odrzucone: pełna lista do instalacji (~200 pozycji).
- *Założenia agenta:* oba z pary zaznaczone → komunikat i to samo okno z ostatnim wyborem; niezaznaczone z pary mają stan `odznaczony` i własną grupę w raporcie; okno działa też w `--na-sucho`; bez whiptail w próbie zostaje wybór domyślny z ostrzeżeniem (próba nie doinstalowuje libnewt); `--odpowiedzi` dla importu jak w eksporcie, oba z pary w pliku → błąd; wiersz `zamieniony` ma piąte pole z uwagą oryginału (np. zdalne źródło Flatpaka).
- Edytor centrali: propozycje `siec-aur.md` i `skille-na-prosbe.md` pominięte przez użytkownika.

## 2026-12-18 — krok 4: zatrzymanie przy „brak repo”
- Okno tak/nie „Kontynuuj bez nich” / „Przerwij” według pkt 8 planu, przed oknem par (zanim padnie propozycja źródła).
- *Założenia agenta:* lista „<repo>: <paczki>”, paczki z tym samym zestawem repo w jednej linii, kilka repo przez „albo”; po „Przerwij” lista i polecenie także na stderr; w `--odpowiedzi` decyzja to linia `@kontynuuj-bez-repo`, bez niej import się zatrzymuje (bezpieczniej niż ciche pominięcie); linie od `@` to polecenia, `wybor_z_odpowiedzi` je pomija (także w eksporcie); bez whiptail ostrzeżenie z listą i dalej bez tych paczek – jak przy oknie par. Odrzucone: osobny plik odpowiedzi na decyzje (więcej opcji wiersza poleceń).

## 2026-12-18 — krok 4: aktualizacja i instalacja z repozytoriów
- Import bez `--na-sucho` działa: okno „Aktualizacja systemu” (Aktualizuj / Przerwij) i `sudo pacman -Syu` przed rozpoznaniem źródeł (pkt 8 planu), potem paczki z repo jedną transakcją `sudo pacman -S --needed repo/paczka`, przy błędzie paczka po paczce.
- *Założenia agenta:* w `--odpowiedzi` zgoda na aktualizację to linia `@aktualizuj` (jak `@kontynuuj-bez-repo`), bez niej import się zatrzymuje; bez whiptail zgodę daje się w pytaniu samego pacmana; w trybie zwykłym pacman pyta sam (bez `--noconfirm`), jego stderr idzie na ekran i do pliku, bo tam są pytania; komunikat nieudanej paczki to linie `error:` pacmana; AUR, `[plik]` i Flatpak na razie trafiają do „Nie zainstalowano” z uwagą „jeszcze nieobsługiwane” (do zastąpienia w następnych krokach); raport po instalacji ma grupy „Zainstalowane” i „Nie zainstalowano”.

## 2026-12-19 — krok 4: pomocnik AUR i instalacja z AUR
- Paczki z AUR instaluje pomocnik jedną transakcją `<pomocnik> -S --needed --aur paczka...`, przy błędzie paczka po paczce (pkt 10 planu). Pomocnik: zainstalowany yay albo paru; inaczej yay (a bez niego paru) z najlepszego repozytorium; inaczej budowa yay z AUR (`git`, `base-devel`, `makepkg -si`) po oknie „Budowa yay” z PKGBUILD (Zbuduj / Pomiń AUR).
- *Założenia agenta:* budowana jest paczka `yay-bin` (gotowy program od autora yay), nie `yay` ze źródeł – bez ściągania kompilatora Go (kilkaset MB) i bez długiej kompilacji; autor ten sam. Okno z PKGBUILD pojawia się po instalacji `git` i `base-devel` (pacman pyta o nie sam), bo przepis pobiera `git clone`. „Pomiń AUR”, nieudana budowa albo instalacja pomocnika nie przerywają importu: paczki z AUR trafiają do „Nie zainstalowano” z uwagą „brak pomocnika AUR (yay albo paru)”. W `--odpowiedzi` budowa wymaga linii `@zbuduj-yay` (sprawdzanej przed instalacją czegokolwiek), pomocnik i makepkg dostają `--noconfirm`. Bez whiptail PKGBUILD idzie na ekran, a zgodę daje się w pytaniu makepkg. Odrzucone: pobieranie PKGBUILD przez `curl` przed instalacją `git` (dwa źródła przepisu do porównania, więcej kodu).

## 2026-12-19 — krok 4: paczki z pliku, Flatpak, lista końcowa
- Kolejność instalacji: repo → AUR → `[plik]` (`sudo pacman -U --needed katalog/paczki/<plik>`, jedną transakcją, przy błędzie plik po pliku) → Flatpak. Brakujące zdalne źródło Flatpaka import dodaje sam (`flatpak remote-add --if-not-exists`, adres z `zrodla-flatpak.tsv`, ten sam rodzaj instalacji: system/user).
- *Założenia agenta:* Flatpaki instalowane po jednym (`flatpak install --user|--system ŹRÓDŁO ID`), bo każdy jest niezależny, a błąd jednego nie blokuje reszty; w `--odpowiedzi` z `-y`. Bez programu flatpak import go nie doinstalowuje: Flatpaki trafiają do „Nie zainstalowano” z podpowiedzią (powtórka importu je dokończy). Nieudane dodanie źródła oznacza wszystkie jego Flatpaki jako nieudane z komunikatem, bez ponawiania. Lista końcowa kończy się grupą „Dane Flatpaka na tym systemie” tylko dla zamienionych Flatpaków, których `~/.var/app/<id>` istnieje na nowym systemie. Odrzucone: jedna transakcja flatpaka na źródło (więcej kodu, mały zysk).

## 2026-12-20 — krok 5: sprawdzenie na tym systemie, bez kontenera
- `/code-review low` importu (zmiany od `641b452`): bez znalezisk. Eksport uruchomił użytkownik (191 programów), import `--na-sucho --odpowiedzi` agent: wszystkie 191 „już są”, `/var/lib/pacman/sync` bez zmiany daty. Świeża baza w izolacji się nie pobrała (sieć zablokowana), więc import ostrzegł i użył systemowej – ścieżka świeżej bazy na prawdziwej sieci nie sprawdzona.
- Wybór użytkownika: **bez kontenera podman** – w izolacji podman nie działa (brak `/run/user/1000`). Zostają atrapy; prawdziwe `pacman -S/-U`, `yay`, `makepkg`, `flatpak` sprawdzi użytkownik przy właściwej migracji. Odrzucone: skrypt kontenera uruchamiany przez użytkownika (ręka przy każdym przebiegu), wyjątek izolacji dla podmana (dostęp do wszystkich kontenerów).
- Wybór użytkownika: `--odpowiedzi` to **zwykła opcja dla użytkownika**, opisana w README (krok 8): powtórzenie importu z tymi samymi wyborami bez klikania. Odrzucone: tylko do testów.

## 2026-12-20 — krok 6: eksport skrótów KDE i Krohnkite
- Nowe pliki eksportu (format 1, bez zmiany numeru, bo nie było wydania): `skroty.tsv` (do parsowania), `skroty-do-ustawienia.txt` (lista z `[ ]` i instrukcją), `krohnkite-wersja`, `krohnkite.tsv`. Raport ma sekcję „Skróty KDE i Krohnkite”. `/code-review low`: bez znalezisk.
- *Założenia agenta:* skrót do własnego programu (plik tylko w `~/.local/share/applications`, np. `WebApp-*`) jest zapisywany jako `wlasny` i wypisany w raporcie do wglądu, nie na liście (poza zakresem narzędzia). Nazwa programu na liście z `Name[<język z LANG>]`, bez tłumaczenia `Name=`. Grupa „Odebrane klawisze” to wpisy bez dodanych klawiszy (poza Krohnkite, który zawsze ma własną grupę); przy częściowym odebraniu lista mówi, co zostawić. Ustawienia Krohnkite zapisane w surowym zapisie KConfig (z `\s`, `\t`), żeby import odtworzył je dokładnie. Bez `kglobalshortcutsrc` eksport działa dalej z pustą listą i uwagą w raporcie.

## 2026-12-20 — krok 7: import KDE i rozpoznanie pulpitu
- Wybór użytkownika: **eksport zapisuje używane części Plasmy** w nowym pliku `pulpit.tsv` (`id`, `ostatnie`; format 1, bez zmiany numeru), żeby import na innym pulpicie przypomniał o zamiennikach (np. `spectacle`). Starszy eksport bez pliku = brak przypomnienia. Odrzucone: tylko raport eksportu.
- `/code-review low`: bez znalezisk.
- *Założenia agenta:* „używana” część Plasmy to taka ze zdarzeniem KDE, linią historii albo powodem „na pewno używany”. Inny pulpit rozpoznawany po plikach sesji logowania (`/usr/share/wayland-sessions`, `/usr/share/xsessions`, `Name=`), nie po liście nazw paczek. „Nic nie rozpoznano” po „Kontynuuj” działa jak Plasma (Krohnkite z komunikatem „zainstaluj i włącz”, lista z oznaczeniami). Ściąga zapisuje się do katalogu eksportu jako `skroty-sciaga.txt`, także przy `--na-sucho` (jak raport). Ściąga pokazuje obecne klawisze (także skróty Krohnkite jako akcje kafelkowania), bez odebranych. Ustawienia Krohnkite: „już ustawione” przy równej surowej wartości, brak klucza w `main.xml` = „nieznane w tej wersji” (wypisane); istniejąca kopia `kwinrc.bak-RRRR-MM-DD` nie jest nadpisywana; błąd `kwriteconfig6` przerywa import, nieudane przeładowanie KWin nie.

## 2026-12-20 — krok 8: usługi do wglądu
- Wybór użytkownika: **zapisywane są usługi włączone ręcznie**, systemowe i użytkownika, w nowym pliku `uslugi.tsv` (`zakres`, `usluga`; format 1, bez zmiany numeru). Import pokazuje tylko te, których nie ma włączonych na nowym systemie, z gotową komendą `systemctl enable --now`; nic nie włącza. Odrzucone: wszystkie włączone usługi (długa lista bez potrzeby działania), tylko systemowe (umknęłyby np. usługi użytkownika jak syncthing).
- *Założenia agenta:* `systemctl` z `--root` (same pliki, bez D-Bus: działa w izolacji, chroot i kontenerze). Systemowa „ręczna” = stan `enabled` przy innym presecie; dlatego na liście są też usługi włączone przez instalator dystrybucji (np. `cachyos-rate-mirrors.timer`) – na nowym systemie tej samej dystrybucji wyjdą jako „już włączone”. Użytkownika = dowiązania w `~/.config/systemd/user/*.wants` (preset użytkownika to „włączone”, więc nie odróżnia). Stan `not-found` = „brak na nowym systemie (zainstaluj paczkę albo pomiń)”, bez szukania paczki; `masked` z podpowiedzią `unmask`. Część „Usługi” na końcu importu, także przy `--na-sucho`.
- *Poprawka po eksporcie na prawdziwych danych:* KRunner wypadał jako „program, którego już nie ma”, bo Plasma 6 trzyma pliki skrótów swoich części w `/usr/share/kglobalaccel`, nie w `/usr/share/applications`. Skróty szukają teraz pliku `.desktop` także tam (eksport i oznaczenia przy imporcie); ranking używania bez zmian (to nie są pozycje menu).

## 2026-12-20 — nazwy przycisków w instrukcjach
- Wybór użytkownika: **nazwy polskie i angielskie** w README („Przed importem”) i w instrukcji listy skrótów, bo Plasma użytkownika jest po angielsku, a nowy system może być w innym języku. Odrzucone: tylko angielskie (nie pasuje do polskiej Plasmy), zostawić polskie (nie pasuje do obecnej).
- Potwierdzone na nagraniu z Plasmy 6: KWin Scripts, „Get New…”, „Install from File…”, „Apply”. Ze źródeł KDE (invent.kde.org, master): grupa „Window Management” / po polsku „Okna” (nie „Zarządzanie oknami” – poprawione), „Keyboard → Shortcuts” / „Klawiatura → Skróty”, przycisk „Add New” z pozycją „Application…”. *Niesprawdzone:* polskie tłumaczenia przycisków („Pobierz nowe skrypty…”, „Dodaj nowy → Aplikacja…”, „Zastosuj”) – są w osobnym repozytorium tłumaczeń.

## 2026-12-20 — test importu w kontenerze
- Wybór użytkownika: **skrypt `tests/kontener`, uruchamia użytkownik** (nowy powód: użytkownik sam poprosił o test w kontenerze; uchyla „bez kontenera” z kroku 7). Podman w izolacji agenta dalej nie działa (`lstat /run/user/1000`), więc wynik trafia do `kontener-wynik/` w projekcie i agent go stamtąd czyta. Odrzucone: wyjątek izolacji dla podmana (dostęp do wszystkich kontenerów), zostać przy atrapach.
- *Założenia agenta:* domyślnie obraz `archlinux:latest` i eksport z `eksport-proba/`; plik odpowiedzi `tests/kontener-odpowiedzi.txt` ma same zgody (`@…`) – programy wybiera eksport, a identyfikatory w odpowiedziach importu rozstrzygają tylko pary (pierwsza wersja pliku błędnie wybierała programy). Przygotowanie robi `pacman -Syu sudo`, więc aktualizacja wewnątrz importu zastaje system aktualny. Flatpak i KDE poza testem (brak pulpitu i uprawnień w kontenerze).
- Wynik pierwszego przebiegu (eksport z CachyOS → czysty Arch, 191 programów): kod 0; zainstalowane 162, już były 15, brak repozytorium 14 (cachyos, multilib – zgodnie z pkt 8 planu bez AUR). Drugi przebieg: 177 „już są”, nic nie instaluje, kod 0. Usługi: 10 do włączenia, 8 bez paczki (CachyOS, NVIDIA). Z `--noconfirm` pacman sam wybiera domyślnych dostawców zależności (np. `jack2` zamiast `pipewire-jack`). Ścieżka AUR i budowa yay nie zadziałały ani razu: wszystkie paczki AUR z tego eksportu były w repo `cachyos`, więc trafiły do „brak repozytorium”.
- *Założenia agenta (2026-12-20, prośba użytkownika o test AUR i CachyOS):* mały eksport testowy `tests/fixtures/kontener-aur/` (`tests/kontener arch aur`): `htop` z `extra` i `neofetch`, który jest tylko w AUR (sprawdzone w API AUR: 7.1.0-2, zależy od `bash`, przepis pobiera `git`) – skrypt basha, więc budowa trwa sekundy, a na czystym Archu brak yay wymusza budowę `yay-bin`. Obraz CachyOS: `docker.io/cachyos/cachyos-v3` (oficjalne konto `cachyos` na Docker Hub, aktualizowany 2026-12-19), wariant v3 jak repo `cachyos-extra-v3` starego systemu. Na CachyOS pomocnik AUR może przyjść z repo (np. `paru`), więc tam sprawdzana jest ścieżka „pomocnik z repo”, nie budowa yay.
- Wynik `tests/kontener cachyos aur` (2026-12-20): przebieg 1 – kod 0, `htop` z `cachyos-extra-v3`, pomocnik `yay` zainstalowany z repo `cachyos`, `neofetch` zbudowany i zainstalowany z AUR (yay sam zaimportował klucz PGP autora). Przebieg 2 – kod 0, „Już są (2)”. Pierwsza prawdziwa instalacja z AUR. Linie `could not isolate the network … DisableSandboxNetwork` i `error: command failed to execute correctly` przy hookach pacmana to ograniczenie podmana bez roota (pacman 7 izoluje sieć hooków), nie błąd migracji; import się nie przerywa. Drobiazg: przebieg 2 pisze „Instaluję paczki z repozytoriów…”, choć nie ma czego.
- Wynik `tests/kontener arch aur` (2026-12-20): przebieg 1 – kod 0, `htop` z `extra`; brak yay i paru w repo, więc import zainstalował `git` i `base-devel`, zbudował `yay-bin` 13.1.0-1 (`makepkg -si`, suma pliku „Passed”) i nim zainstalował `neofetch` z AUR. Przebieg 2 – kod 0, „Już są (2)”. Ścieżka budowy yay działa. Drobiazg: domyślne `makepkg.conf` Archa ma `debug`, więc razem z yay instaluje się `yay-bin-debug` (4 MB); komunikat `gdb-add-index: No index was created` przy budowie jest nieszkodliwy.
- Wynik `tests/kontener cachyos` (2026-12-20, pełny eksport z `eksport-proba/`, 191 programów): przebieg 1 – kod 0, zainstalowane 168, już były 23, „brak repozytorium” 0 (na CachyOS są repo `cachyos` i `multilib`). Trzy paczki (`lib32-gcc-libs`, `lib32-glibc`, `libyuv`) dały 404 na `cdn77.cachyos.org`, pacman pobrał je z innego serwera lustrzanego i zainstalował. Przebieg 2 – kod 0, „Już są (191)”; `-Syu` zamienił `lib32-zlib` na `lib32-zlib-ng-compat` (pacman z `--noconfirm` w przebiegu 1 wybrał domyślnego dostawcę, przy aktualizacji repo CachyOS proponuje zamiennik) – kolejny przykład sprawy dostawców z „Otwartych spraw”. Krohnkite: komunikat „nie jest zainstalowany albo włączony” – oczekiwany, w kontenerze nie ma KDE. Usługi jak w pierwszym teście: 10 do włączenia, 8 bez paczki (tu też, bo obraz nie ma np. `ananicy-cpp`, NVIDIA).

## 2026-12-20 — dostawcy zależności przy imporcie
- Wybór użytkownika: **zostawić jak jest.** W zwykłym imporcie (bez `--odpowiedzi`) pacman sam pyta o dostawcę (np. `jack2` czy `pipewire-jack`), a domyślnego wybiera tylko w trybie `--odpowiedzi` (`--noconfirm`), czyli w testach w kontenerze. To znane ograniczenie testów, nie błąd. Odrzucone: zapisywać w eksporcie zainstalowanych dostawców i podawać ich pacmanowi wprost (średnia zmiana w eksporcie i imporcie, nowy plik eksportu), tylko wypisać różnice w raporcie po imporcie.

## 2026-12-20 — okna whiptail: kodowanie i kolory
- Zgłoszenie użytkownika (zrzut): w oknie eksportu „przenie<9B><87>” zamiast „przenieść” oraz szary tekst na błękitnej liście nie do przeczytania.
- *Założenie agenta:* gdy kodowanie nie jest UTF-8 (terminal bez ustawionego języka), `bin/migracja` ustawia `LC_CTYPE=C.UTF-8` (i `LC_ALL`, jeśli jest ustawione). C.UTF-8 jest wbudowane w glibc. Odrzucone: ustawiać kodowanie przy każdym wywołaniu whiptail (wiele miejsc).
- Wybór użytkownika: **okna czarno-białe** przez `NEWT_COLORS` (lista czarna na białym, kursor biały na czarnym, okno czarne na jasnoszarym); własne `NEWT_COLORS` użytkownika wygrywa. Odrzucone: ciemny zestaw (zależny od tego, jak motyw pokazuje żółty i niebieski), zmiana samej listy.

## 2026-12-23 — zamknięcie projektu
- Wybór użytkownika: **projekt zamknięty bez zmian w kodzie, wnioski w `docs/wnioski.md`.** Powód: użytkownik chce tylko przenieść projekty na drugi komputer; wystarczą do tego jedna komenda `pacman` i `rsync` przez SSH. Odrzucone: wycięcie skrótów, Krohnkite, rozpoznawania pulpitu i usług (przeróbka działającego kodu, który nie jest już potrzebny).
