# Plan: skrypt migracji paczek i ustawień KDE między systemami na Archu

**Projekt zamknięty 2026-12-23** (decyzja użytkownika). Nie ma następnych kroków; plan zostaje jako opis tego, co powstało. Wnioski: `docs/wnioski.md`.

Ten plan jest dla agenta, który zaczyna bez kontekstu. Decyzje użytkownika są zamknięte i nie otwieraj ich bez nowego powodu. O nowe decyzje dotyczące wyglądu lub działania pytaj kartą. Powody i odrzucone warianty są w `docs/decyzje.md`.

Wersja planu: 2026-12-17 (po czwartym przeglądzie: skróty nie są importowane, tylko wypisywane z instrukcją).

## Cel
Jedno narzędzie z dwoma trybami:
- **eksport** (stary system): ustala, których programów użytkownik naprawdę używa, pokazuje ranking w kategoriach, pozwala odhaczyć nieużywane i zapisuje do katalogu wynik, ustawienia Krohnkite oraz listę zmienionych skrótów;
- **import** (nowy system): instaluje wybrane programy z najlepszego dostępnego źródła, przywraca ustawienia Krohnkite i wypisuje zmienione skróty z instrukcją, jak je ustawić ręcznie.

Obsługiwane systemy: Arch, EndeavourOS, CachyOS. Poza zakresem są Artix i inne systemy bez systemd oraz Manjaro.

Poza zakresem są **własne programy użytkownika**: pliki `.desktop`, które są tylko w `~/.local/share/applications` (aplikacje webowe `WebApp-*`, `userapp-*`, `My dream setup.desktop`), oraz własne skrypty. Narzędzie zajmuje się wyłącznie programami z paczek (repo, AUR, paczki zbudowane lokalnie) i z Flatpaka. Własnych programów nie liczy i nie wypisuje.

Poza zakresem jest **instalowanie Krohnkite**: użytkownik instaluje i włącza go sam. Narzędzie przenosi jego ustawienia.

Poza zakresem jest **zmienianie skrótów na nowym systemie**: narzędzie ich nie zapisuje ani nie woła menedżera skrótów. Wypisuje listę zmienionych skrótów z instrukcją, a użytkownik ustawia je ręcznie w Ustawieniach systemowych.

Kopia danych z katalogu domowego też jest poza zakresem: robi ją istniejący `kopia.sh`.

## Fakty ze starego systemu (EndeavourOS, KDE Plasma 6, Wayland), sprawdzone 2026-12-16
**System i paczki**
- `/` jest zamontowane z `noatime`, więc czasy dostępu do plików są bezużyteczne.
- Jest 229 paczek jawnych z repo, 14 spoza repo i 5 Flatpaków (Brave, Heroic, Bottles, Xonotic, Bazaar). Paczki spoza repo (`pacman -Qm`) to nie tylko AUR, ale też paczki zbudowane lokalnie lub pochodzące z usuniętych repo.
- `/etc/pacman.conf` ma repozytoria `[endeavouros]`, `[core]`, `[extra]` i `[multilib]`. Na świeżym Archu `[multilib]` jest domyślnie wyłączone (zakomentowane w `pacman.conf`), więc paczki z multilib (np. Steam, Wine, `lib32-*`) mogą tam być niedostępne.
- Lokalna baza pacmana nie zapisuje, z którego repo zainstalowano paczkę. `pacman -Sl` oznacza paczkę jako zainstalowaną w każdym repo, które ma paczkę o tej nazwie (np. na CachyOS jednocześnie `cachyos-v3` i `extra`).
- `pacman -Sy` wymaga roota także z własnym `--dbpath`. `checkupdates` (paczka `pacman-contrib`) obchodzi to przez `fakeroot`. `fakeroot` jest w repo `core` i jest zależnością `base-devel`.
- Flatpak ma jedno zdalne źródło, systemowe: `flathub`.
- Dostępne narzędzia: `whiptail` (paczka `libnewt`), `sqlite3` (paczka `sqlite`), `kreadconfig6`, `kwriteconfig6`, `podman`, `fakeroot`.
- D-Bus z basha: `busctl` (systemd) i `gdbus` (glib2) są zawsze dostępne. `qdbus6` pochodzi z `qt6-tools`, którego na świeżym KDE może nie być, więc go nie używać.
- Autostart: w `~/.config/autostart` jest `syncthing.desktop`.

**Baza KDE** `~/.local/share/kactivitymanagerd/resources/database` (SQLite, otwierać tylko do odczytu: `file:...?mode=ro`)
- Baza działa w trybie WAL: obok `database` (270 KB) leżą `database-wal` (779 KB) i `database-shm`. Większość świeżych zdarzeń jest w `-wal`. Czytać na miejscu przez `mode=ro` albo kopiować wszystkie trzy pliki razem: kopia samego `database` gubi dane.
- Tabela `ResourceEvent(usedActivity, initiatingAgent, targettedResource, start, end)`: jeden wiersz to jedno użycie. Jest 426 zdarzeń z ok. 4 miesięcy.
  - **Uruchomienia programów** (70 zdarzeń): zasób `applications:<plik>.desktop`, sama nazwa pliku, bez ścieżki. Przykłady: `applications:floorp.desktop` 18, `applications:org.kde.dolphin.desktop` 9, `applications:com.anthropic.Claude.desktop` 9.
  - **Otwarte pliki** (356 zdarzeń): zasób to plik, a `initiatingAgent` to program, który go otworzył. Przykłady: `org.kde.dolphin` 143 + `dolphin` 1, `gwenview` 81 + `org.kde.gwenview` 80, `org.kde.systemsettings` 30, `org.kde.krunner` 13, `libreoffice-writer` 4, `org.kde.haruna` 1. Ten sam program występuje pod dwiema nazwami (z przedrostkiem `org.kde.` i bez). Są też pozycje niebędące programami, np. `/usr/lib/xdg-desktop-portal-kde`.
- Tabela `ResourceScoreCache`, kolumna `cachedScore`: wynik malejący z czasem (świeżość × częstość), a nie liczba uruchomień. Ten sam zasób występuje w kilku wierszach, więc trzeba je sumować.
- KDE nie widzi programów startowanych z terminala, z autostartu ani skrótem z `[services]`. Przykład: Alacritty (główny terminal, `Meta+Return`) ma 0 zdarzeń.

**Historia terminala**
- `~/.local/share/fish/fish_history` ma linie `- cmd: ...` i `when: <czas unix>`, ok. 680 wpisów. fish usuwa duplikaty: każda linia występuje raz, z czasem ostatniego użycia.
- `~/.bash_history` ma 36 linii, bez znaczników czasu i bez usuwania duplikatów. Domyślną powłoką jest bash, ale głównie używany jest fish.
- fish nie ma zdefiniowanych skrótów (`abbr`: 0). Funkcje fisha nie są widoczne dla `command -v` wołanego z basha.

**Krohnkite**
- Wersja 0.9.8.5, zainstalowana ręcznie w `~/.local/share/kwin/scripts/krohnkite`. Jest tam `metadata.json` i spis ustawień w `contents/config/main.xml` (54 wpisy `<entry>`).
- Ustawienia są w `~/.config/kwinrc`, w sekcji `[Script-krohnkite]` (7 kluczy). Włącza go `[Plugins] krohnkiteEnabled=true`.
- Skróty Krohnkite pojawiają się w Ustawieniach systemowych (grupa KWin) dopiero wtedy, gdy skrypt jest włączony i załadowany przez KWin. Włączenie w Ustawieniach systemowych ładuje go od razu.

**Skróty** `~/.config/kglobalshortcutsrc` (narzędzie tylko czyta ten plik, na starym systemie)
- Plik ma sekcje `[komponent]` i linie `Akcja=obecny,domyślny,Opis`. Kilka klawiszy rozdziela `\t`, np. `KrohnkiteFocusDown=Meta+J,none,Krohnkite: Focus Down`. Skrót jest zmieniony, gdy obecny ≠ domyślny, także gdy obecny to `none` (użytkownik odebrał klawisz). Klucz `_k_friendly_name` nie jest skrótem, ale zawiera nazwę grupy widoczną w Ustawieniach systemowych.
- Skróty programów są w sekcjach `[services][plik.desktop]` w innym formacie: `akcja=obecny`, bez pola domyślnego i opisu. Akcja to zwykle `_launch`, ale może być inna (akcja z pliku `.desktop`). Jest 6 takich sekcji:
  - `Alacritty.desktop _launch=Meta+Return`, `firefox.desktop _launch=Meta+B`, `systemsettings.desktop _launch=Tools`;
  - `org.kde.krunner.desktop _launch=Search\tAlt+Space\tAlt+F2\tMeta+Space` (domyślne klawisze z dodanym `Meta+Space`);
  - `org.kde.plasma-systemmonitor.desktop _launch=none` i `rofi.desktop _launch=` (odebrany klawisz albo pozostałość, zależnie od wartości domyślnej, patrz pkt 14).
- Domyślny skrót programu jest w jego pliku `.desktop`: dla `_launch` w polu `X-KDE-Shortcuts=` sekcji `[Desktop Entry]`, dla innej akcji w polu `X-KDE-Shortcuts=` sekcji `[Desktop Action <akcja>]`. Klawisze są rozdzielone przecinkiem. Brak pola oznacza brak skrótu domyślnego.
- Edytor skrótów w Ustawieniach systemowych otwiera komenda `systemsettings kcm_keys`. Przy przypisaniu zajętego klawisza KDE samo pyta, czy odebrać go innej akcji.

## Ustalenia
**Eksport: co jest używane**
1. **Używanie** to suma znormalizowanych wyników z dwóch źródeł, plus dwa sygnały „na pewno używany”:
   - **KDE:** liczba zdarzeń programu w `ResourceEvent`, czyli suma:
     - uruchomień: wiersze z zasobem `applications:<plik>.desktop`;
     - otwartych plików: wiersze z innym zasobem, przypisane do programu przez `initiatingAgent`. Obie formy nazwy (`gwenview`, `org.kde.gwenview`) łączą się w jeden program. Nazwa → plik `.desktop`: najpierw `<nazwa>.desktop`, potem `org.kde.<nazwa>.desktop`, potem dopasowanie po `Exec=`. Pozycje bez dopasowania (np. `/usr/lib/xdg-desktop-portal-kde`) są pomijane i wypisane w raporcie do wglądu.
     - Zasób `applications:*`, który ma `cachedScore` > 0, ale nie ma zdarzeń, liczy się jako 1 zdarzenie.
   - **Terminal:** liczba różnych linii historii fish/bash zaczynających się od programu (historię basha trzeba najpierw pozbawić duplikatów). Raport nazywa to przybliżeniem.
     - Linia `flatpak run <identyfikator>` liczy się do tego Flatpaka, a nie do paczki `flatpak`.
     - Pomijane przedrostki: `sudo`, `doas`, `env` (z przypisaniami `ZMIENNA=wartość`), `time`, `nohup`, `exec`, `command`, `nice`. Liczy się pierwsze słowo po nich.
     - Słowo, którego `command -v` nie znajduje (zwykle funkcja fisha), jest liczone jako „nieznane” i wypisane w raporcie do wglądu, bez przypisania do paczki.
   - **Normalizacja:** wynik z każdego źródła jest dzielony przez największy wynik w tym źródle (0–1), a używanie to suma obu (0–2). Służy tylko do kolejności w rankingu; progi są w pkt 4.
   - **Na pewno używany:** program z wpisem w `~/.config/autostart` (bez `Hidden=true`) albo z przypisanym skrótem w `[services]` (wartość niepusta i różna od `none`). Nigdy nie trafia na listę nieużywanych, a raport pokazuje powód, np. „autostart” albo „skrót Meta+Return”. Wpisy z `/etc/xdg/autostart` nie są tu brane pod uwagę, bo instalują je paczki, a nie wybiera użytkownik.
   - Plik `.desktop` → paczka: szukanie po nazwie w kolejności `/usr/share/applications`, `/var/lib/flatpak/exports/share/applications`, `~/.local/share/flatpak/exports/share/applications`, potem `pacman -Qo` (zbiorczo, wiele plików naraz).
     - Plik w `~/.local/share/applications` o tej samej nazwie co plik systemowy to nadpisanie (np. po edycji menu) i liczy się do paczki pliku systemowego.
     - Plik tylko w `~/.local/share/applications` to własny program: jest pomijany.
     - Flatpak: nazwa pliku `.desktop` to identyfikator aplikacji.
   - Komenda z historii (pierwsze słowo po przedrostkach) → `command -v` → `pacman -Qo`.
   - Liczone są paczki z repo, spoza repo i Flatpaki. Paczka zainstalowana jako zależność (`pacman -Qd`, np. Dolphin z meta-paczki), która ma ślady użycia, też trafia do rankingu.
   - **Ostatnie użycie:** najnowsze zdarzenie programu z `ResourceEvent` (uruchomienie albo otwarty plik) albo najnowsze `when:` z historii fisha (bash nie ma czasów). Jest zapisywane w eksporcie i pokazywane przy pozycji w raporcie i na liście wyboru.
2. **Paczki systemowe** są pomijane i wypisane tylko do wglądu: jądra, `*-firmware`, `*-ucode`, bootloadery, sterowniki GPU, `base`/`base-devel`, systemd i paczki dystrybucji (`eos-*`, `endeavouros-*`, `cachyos-*`).
   - **Części pulpitu Plasma** (zainstalowane paczki z grupy `plasma`, `pacman -Qqg plasma`, np. `plasma-desktop`, `systemsettings`, `spectacle`) też są pomijane: nie ma ich na listach wyboru ani w `programy.tsv`. Raport wypisuje je osobno z datą ostatniego użycia. Zależność z tej grupy trafia tam tylko wtedy, gdy ma ślady użycia. Programy KDE spoza grupy (np. `kdeconnect`, `kdenlive`, `dolphin`) zostają zwykłymi programami.
3. **Bez śladów użycia** to każda paczka jawna z zerowym używaniem, bez sygnału „na pewno używany” i bez pliku `.desktop` widocznego w menu (brak pliku albo `NoDisplay=true`).
   - Są to usługi, czcionki, wtyczki (np. `kio-extras`, `ffmpegthumbs`), biblioteki, meta-paczki (np. `plasma-meta`) i narzędzia wołane przez skrypty (np. `rsync`, `jq` z `kopia.sh`). Inne przykłady: `pipewire`, `networkmanager`, `bluez`, `cups`.
   - Trafiają na osobną listę „Bez śladów użycia”, domyślnie zaznaczoną.
   - Paczka z widocznym `.desktop` i zerowym używaniem to program okienkowy, którego nikt nie uruchamia ani nie otwiera nim plików: trafia na listę nieużywanych.
4. **Ranking i nieużywane:**
   - Pozycja jest **nieużywana**, gdy spełnia wszystkie trzy warunki:
     - w KDE ma najwyżej 1 zdarzenie albo mniej niż 5% zdarzeń lidera kategorii w KDE;
     - w historii terminala ma mniej niż 2 różne linie;
     - nie ma sygnału „na pewno używany”.
   - Na listę nieużywanych trafia też pozycja z zerowym używaniem z pkt 3 (druga część).
   - Próg w terminalu jest bezwzględny, bo jedno narzędzie z setkami linii (np. `git`) zaniżałoby wszystkim procenty.
   - Pozostałe pozycje są używane. Raport pokazuje najwyżej 10 pierwszych w kategorii. Lista wyboru (pkt 6) zawiera wszystkie używane, także 11. i dalsze.
   - Raport jest w terminalu i w pliku tekstowym i podaje, od kiedy są dane KDE (najstarsze zdarzenie). Pusta baza KDE (historia wyłączona w ustawieniach prywatności) nie przerywa eksportu: raport o tym informuje.
5. **Kategorie** pochodzą z `Categories=` w pliku `.desktop` i mają polskie nazwy: Internet (Network), Gry (Game), Biuro (Office), Grafika (Graphics), Multimedia (AudioVideo, Audio, Video), Programowanie (Development), Nauka (Science), Edukacja (Education), Ustawienia (Settings), System, Narzędzia (Utility).
   - Liczy się pierwsza kategoria główna w `Categories=`.
   - Paczka z kilkoma plikami `.desktop` (np. `libreoffice-fresh`) dostaje kategorię najczęściej używanego pliku, a bez użycia kategorię pierwszego alfabetycznie widocznego pliku.
   - Programy bez `.desktop`, ale z plikiem w `/usr/bin`, idą do kategorii Terminal.
6. **Wybór w eksporcie:** listy z checkboxami w `whiptail`, jedna na kategorię (używane zaznaczone, nieużywane odznaczone), plus lista „Bez śladów użycia”. Przy każdej pozycji widać datę ostatniego użycia albo „brak”. Gdy `whiptail` brakuje, skrypt doinstalowuje `libnewt`.
7. **Eksport wybiera programy** (co zachować). Źródło instalacji rozstrzyga import, bo zależy od repozytoriów nowej dystrybucji.
   - **Repo pochodzenia:** przy każdej paczce eksport zapisuje wszystkie repo, które mają paczkę o tej nazwie (`pacman -Sl`), w kolejności z `pacman.conf`. Pierwsze z nich to przypuszczalne repo pochodzenia; raport nazywa to przybliżeniem, bo pacman nie zapisuje prawdziwego źródła.
   - **Surowe listy:** niezależnie od wyboru eksport zawsze zapisuje nieobrobione `pacman -Q` (wszystkie paczki z wersjami), `pacman -Qqe`, `pacman -Qqm` i `flatpak list` z wersjami i rodzajem instalacji. Import ich nie używa; są zabezpieczeniem na wypadek błędu w rankingu lub wyborze.

**Import: skąd instalować**
8. **Aktualizacja, repozytoria i kolejność źródeł:**
   - Przed rozpoznaniem źródeł import proponuje `sudo pacman -Syu` i bez zgody nie idzie dalej. Instalowanie po samym `pacman -Sy` (częściowa aktualizacja) jest zakazane.
   - **Sprawdzenie repozytoriów, zanim padnie jakakolwiek propozycja źródła.** Paczka ma problem tylko wtedy, gdy nowy system nie ma żadnego z zapisanych dla niej repo (pkt 7), np. jest tylko w wyłączonym `multilib` albo w dodatkowym repo z pkt 11. Wtedy import zatrzymuje się z listą repozytoriów i paczek oraz komunikatem „włącz/dodaj repozytorium, potem uruchom import ponownie”. Do wyboru jest też „kontynuuj bez nich”: te paczki trafiają na listę końcową jako „brak repo: <nazwa>”, bez propozycji z AUR ani Flatpaka.
   - **Już zainstalowane** paczki i Flatpaki są pomijane (`pacman -S --needed`, przy AUR to samo, przy Flatpaku sprawdzenie `flatpak info`) i wypisane jako „już jest”. Dzięki temu import da się powtórzyć po przerwaniu.
   - Kolejność źródeł: repo dystrybucji > repo Archa (core/extra/multilib) > repo dodatkowe (pkt 11, np. `chaotic-aur`) > AUR = Flatpak (ostateczność). Przy każdej paczce zawsze widać źródło, np. `[cachyos-v3]`, `[extra]`, `[chaotic-aur]`, `[AUR]`, `[flatpak]`, `[plik]` (pkt 10). Repo dystrybucji to `endeavouros`, `cachyos` i `cachyos-*` (rozpoznawane po nazwie); inne repo spoza core/extra/multilib to repo dodatkowe.
   - Instalacja jako `repo/paczka` (np. `extra/floorp`), żeby zainstalowane źródło było tym pokazanym.
   - Gdy program jest tylko w AUR i Flatpaku, domyślnie zaznaczone jest źródło ze starego systemu.
   - **Przebieg instalacji:**
     - Najpierw sprawdzana jest dostępność każdej paczki i kolizje między wybranymi, np. zamiennik z oryginałem (`floorp` i `floorp-bin`): na liście można zaznaczyć tylko jeden z nich.
     - Potem paczki z repo instalowane są jedną transakcją `pacman`. Przy błędzie import przechodzi paczka po paczce, a nieudane trafiają na listę końcową z komunikatem pacmana.
     - Normalnie `pacman` pyta sam (np. o wybór dostawcy). W trybie `--odpowiedzi` działa z `--noconfirm`, żeby test się nie zawiesił.
9. **Zamienniki** (heurystyka, zawsze do potwierdzenia checkboxem): program z AUR lub Flatpaka, który ma odpowiednik w oficjalnym repo, dostaje odpowiednik zaznaczony, a wersję z AUR/Flatpaka odznaczoną.
   - Dopasowanie: obcięcie końcówek `-bin`, `-git`, `-appimage`, a dla Flatpaka ostatni człon identyfikatora małymi literami. Przykłady: `floorp-bin` → `floorp`, `com.usebottles.bottles` → `bottles`. `com.brave.Browser` nie ma odpowiednika.
   - Gdy program jest tylko w AUR i/lub Flatpaku, widać przy nim „brak w repo” ze źródłami do wyboru.
   - Przy zamianie Flatpaka na paczkę widać ostrzeżenie, że dane z `~/.var/app/<identyfikator>` nie przejdą same, bo paczka trzyma je w `~/.config` lub `~/.local/share`. To samo ostrzeżenie trafia na listę końcową, jeśli na nowym systemie istnieje `~/.var/app/<identyfikator>`.
10. **AUR i paczki bez źródła:**
    - Dostępność w AUR jest sprawdzana przez API AUR (`https://aur.archlinux.org/rpc/v5/info`, przez `curl`), także zanim jest pomocnik AUR. Zapytania są zbiorcze: wiele paczek w jednym zapytaniu (`arg[]=a&arg[]=b`), a nie jedno zapytanie na paczkę.
    - Gdy nie ma `yay` ani `paru`, skrypt najpierw instaluje jeden z nich z repo, jeśli jest (EndeavourOS i CachyOS mają je w swoich repo). Dopiero gdy go tam nie ma, buduje `yay` (`git` + `base-devel` + `makepkg`). Przy budowaniu użytkownik widzi PKGBUILD.
    - Paczka spoza repo, której nie ma w AUR (zbudowana lokalnie albo z usuniętego repo), to „brak źródła”:
      - Jeśli w `/var/cache/pacman/pkg` jest plik tej paczki w zainstalowanej wersji, eksport kopiuje go do katalogu eksportu. Raport podaje rozmiar.
      - Import pokazuje taką paczkę ze źródłem `[plik]` i instaluje ją przez `pacman -U`.
      - Bez pliku paczka trafia na listę końcową.
11. **Repozytoria i Flatpak:**
    - Eksport zapisuje dodatkowe repozytoria z `pacman.conf` (poza core/extra/multilib i repo dystrybucji) z adresem serwera. Zapisuje też zdalne źródła Flatpaka (nazwa, adres, systemowe/użytkownika) i przy każdym Flatpaku rodzaj jego instalacji (systemowa/użytkownika).
    - Import repozytoriów tylko je wypisuje do ręcznego dodania (pkt 8) i nie zmienia `pacman.conf` ani kluczy.
    - Brakujące źródło Flatpaka (zwykle flathub) import dodaje sam.
12. **Koniec importu:** lista wszystkiego, czego nie zainstalowano (odznaczone, nieudane, „brak źródła”, „brak repo”), z informacją, skąd można to wziąć, oraz ostrzeżenia o danych Flatpaka (pkt 9). Po niej lista skrótów do ustawienia (pkt 15).
13. **Próba bez instalowania** (`--na-sucho`): import przechodzi całe rozpoznanie (repozytoria, źródła, zamienniki, kolizje, „już jest”) i wypisuje, co i skąd zostałoby zainstalowane, które ustawienia Krohnkite zostałyby zmienione oraz listę skrótów (pkt 15).
    - Niczego nie instaluje, nie woła `sudo` i nie zapisuje plików poza raportem i kopią bazy repozytoriów w katalogu tymczasowym.
    - Pomija `pacman -Syu`. Zamiast tego pobiera świeżą bazę repozytoriów do katalogu tymczasowego tak jak `checkupdates`: `fakeroot -- pacman -Sy --dbpath <tymczasowy> --logfile /dev/null`, z dowiązaniem do lokalnej bazy, żeby „już jest” działało. Systemowa baza pacmana zostaje nietknięta.
    - Gdy nie ma `fakeroot`, używa systemowej bazy i ostrzega, że może być nieaktualna. `fakeroot` nie jest doinstalowywany, bo próba ma niczego nie zmieniać.
    - Można jej używać na tym systemie.

**KDE**
14. **Eksport skrótów i Krohnkite.** Eksport czyta `kglobalshortcutsrc` i zapisuje wszystkie zmienione skróty, także `[services]`, skróty Krohnkite i odebrane klawisze.
    - **Zwykłe sekcje:** zmiana to obecny ≠ domyślny (także obecny `none`). Zapisywane są: komponent, nazwa grupy (`_k_friendly_name`), akcja, opis z trzeciego pola (pod nim akcja jest widoczna w Ustawieniach systemowych), obecne i domyślne klawisze.
    - **Sekcje `[services][plik.desktop]`:**
      - Wartość domyślna pochodzi z pliku `.desktop` szukanego tak jak w pkt 1 (`/usr/share/applications`, katalogi Flatpaka, nadpisanie w `~/.local/share/applications`): dla `_launch` pole `X-KDE-Shortcuts=` z `[Desktop Entry]`, dla innej akcji z `[Desktop Action <akcja>]`. Brak pola = brak skrótu domyślnego.
      - Klawisze obecne (rozdzielone `\t`) i domyślne (rozdzielone przecinkiem) są porównywane jako zbiory. Wartość pusta i `none` znaczą „brak klawiszy”.
      - Zapisywane są osobno klawisze **dodane** (są obecnie, nie ma ich w domyślnych) i **odebrane** (są w domyślnych, nie ma ich obecnie). Przykład: KRunner → dodany `Meta+Space`, nic nie odebrano.
      - Brak różnicy = brak zmiany. Przykład: `rofi.desktop _launch=` przy pliku bez `X-KDE-Shortcuts=` to pozostałość i nie trafia na listę; `org.kde.plasma-systemmonitor.desktop _launch=none` trafia jako odebrany klawisz tylko wtedy, gdy jego plik ma klawisz domyślny.
      - Przy każdym wpisie zapisywane są też nazwa programu (`Name=` z pliku `.desktop`) i paczka lub Flatpak (mapowanie z pkt 1).
      - Plik `.desktop`, którego na starym systemie już nie ma (program odinstalowany, np. `firefox.desktop`, jeśli Firefoksa nie ma): wpis trafia do raportu jako „skrót do nieistniejącego programu” i nie trafia na listę skrótów.
    - **Krohnkite:** eksport zapisuje wersję (z `metadata.json`) i ustawienia (`[Script-krohnkite]` z `kwinrc`). Jego skróty są zwykłymi skrótami komponentu KWin, rozpoznawanymi po przedrostku akcji `Krohnkite`. Sam Krohnkite nie jest kopiowany ani instalowany.
    - Nie są przenoszone wygląd, panele ani inne ustawienia KWin.
15. **Lista skrótów do ręcznego ustawienia** (narzędzie nie zmienia skrótów na nowym systemie):
    - Eksport zapisuje ją jako plik tekstowy w katalogu eksportu, do przeczytania bez uruchamiania importu, do druku albo do otwarcia obok Ustawień systemowych. Import wypisuje ją na końcu w terminalu.
    - Każda pozycja to jedna linia z polem do odhaczenia `[ ]`, np.:
      - `[ ] KWin › Krohnkite: Focus Down — ustaw Meta+J (domyślnie: brak)`
      - `[ ] Program KRunner — dodaj Meta+Space (zostaw Search, Alt+Space, Alt+F2)`
      - `[ ] Program Alacritty — dodaj Meta+Return`
      - `[ ] Program Monitor systemu — usuń <klawisz domyślny>`
    - Grupy, w tej kolejności: zwykłe skróty, skróty programów, skróty Krohnkite, odebrane klawisze.
    - Import oznacza przy skrótach programów: „najpierw zainstaluj <paczka>”, gdy pliku `.desktop` nie ma na nowym systemie. Przy skrótach Krohnkite: „najpierw zainstaluj i włącz Krohnkite”, gdy nie jest zainstalowany i włączony (rozpoznanie jak w pkt 16). Plik w eksporcie nie ma tych oznaczeń, bo nie zna nowego systemu.
    - Lista nie oznacza kolizji z nowym systemem: KDE samo pyta przy przypisaniu zajętego klawisza.
    - Pod listą jest instrukcja (nazwy przycisków sprawdzić w kroku 8 na prawdziwej Plasmie 6):
      1. Otwórz edytor skrótów komendą `systemsettings kcm_keys` (albo Ustawienia systemowe → Klawiatura → Skróty).
      2. Zwykły skrót: wpisz opis akcji w wyszukiwarkę, wybierz akcję, dodaj własny skrót i naciśnij klawisz. Odebrany klawisz: usuń skrót domyślny.
      3. Skrót programu: wyszukaj program po nazwie. Gdy go nie ma na liście: „Dodaj nowy → Aplikacja”, wybierz program, ustaw klawisz.
      4. Gdy klawisz jest zajęty, KDE zapyta, czy odebrać go innej akcji.
      5. Krohnkite: najpierw zainstaluj go i włącz w skryptach KWin (Ustawienia systemowe → Zarządzanie oknami → Skrypty KWin). Jego skróty pojawią się dopiero wtedy, w grupie KWin, pod hasłem „Krohnkite”.
      6. Zmiany zapisuje przycisk „Zastosuj”.
    - Pusta lista: komunikat „brak zmienionych skrótów”.
16. **Krohnkite przy imporcie:**
    - **Warunek:** Krohnkite jest zainstalowany (z dowolnego źródła) i włączony. Rozpoznanie: katalog skryptu w `~/.local/share/kwin/scripts/krohnkite` lub `/usr/share/kwin/scripts/krohnkite` oraz `krohnkiteEnabled=true` w `kwinrc`.
    - Jeśli go nie ma albo nie jest włączony, import wypisuje ustawienia z komunikatem „zainstaluj i włącz Krohnkite, potem uruchom import ponownie”. Drugie uruchomienie dopisze ustawienia; to, co już jest ustawione tak samo, pomija.
    - Przenoszone są tylko ustawienia, które zna zainstalowana wersja: wpisy z jej `main.xml`. Reszta jest wypisana. Raport podaje obie wersje, gdy się różnią.
    - Ustawienia trafiają do `kwinrc` przez `kwriteconfig6`, potem KWin jest przeładowywany przez D-Bus (`busctl --user`, metoda `reconfigure`, zapasowo `gdbus`). Bez działającej sesji Plasmy przeładowania nie ma: ustawienia wczyta następne logowanie.

**Usługi**
17. Usługi są tylko zapisywane i wyświetlane po imporcie, nigdy włączane. Bez `systemctl` skrypt pomija tę część z komunikatem.

**Pulpit nowego systemu**
18. **Rozpoznanie na starcie importu** (przed pkt 8): import sprawdza, na jaki pulpit przenosi programy, mówi, co rozpoznał, i poleca, co zrobić:
    - **Plasma** (zainstalowany `plasma-desktop`): części pulpitu już są; skróty i Krohnkite jak w pkt 15–16.
    - **Menedżer okien albo inny pulpit** (np. niri, Hyprland, Sway, GNOME): część Krohnkite jest pomijana z jednym zdaniem wyjaśnienia (to dodatek do KWin), bez komunikatu „zainstaluj Krohnkite”. Lista zmienionych skrótów jest wypisana i zapisana do pliku jako ściąga do przeniesienia ręcznie do konfiguracji menedżera okien: klawisz i co robi (program albo akcja), bez instrukcji z Ustawień systemowych KDE i bez oznaczeń „najpierw zainstaluj Krohnkite”.
    - **Nic nie rozpoznano** (np. świeży system bez pulpitu): komunikat z poleceniem „najpierw zainstaluj pulpit albo menedżer okien, potem uruchom import”, do wyboru „kontynuuj”.
    - Programy KDE wybrane przy eksporcie (np. Dolphin) instalują się na każdym pulpicie; import ich nie odradza.

## Techniczne ramy
- Bash, bez Pythona, bo świeży Arch może go nie mieć. Liczenie wyników, procentów i progów w `awk`. `set -euo pipefail`.
- Narzędzia: coreutils, awk, curl, pacman, sqlite3 (tylko eksport), whiptail, kreadconfig6/kwriteconfig6, `busctl` (zapasowo `gdbus`) tylko do przeładowania KWin, `fakeroot` (opcjonalnie, tylko `--na-sucho`). Gdy `whiptail` brakuje, `libnewt` doinstalowuje zarówno eksport, jak i import (świeży Arch go nie ma).
- Skrypt działa jako zwykły użytkownik (`makepkg` nie działa jako root). `sudo` tylko przy `pacman` i systemowym Flatpaku. Uruchomienie jako root kończy się komunikatem.
- Narzędzie nigdy nie modyfikuje bazy KDE, historii ani `kglobalshortcutsrc` i otwiera je tylko do odczytu. Bazę KDE czyta na miejscu przez `mode=ro`, a jeśli kopiuje, to `database`, `-wal` i `-shm` razem.
- Przed zmianą `kwinrc` na nowym systemie robi jego kopię jako `kwinrc.bak-RRRR-MM-DD`.
- **Katalog eksportu** to zwykłe pliki tekstowe:
  - programy z kategorią, wynikiem, ostatnim użyciem, powodem „na pewno używany” i listą repo, które mają paczkę (pkt 7);
  - lista „bez śladów użycia”;
  - Flatpaki z rodzajem instalacji i źródła Flatpaka;
  - dodatkowe repozytoria;
  - usługi;
  - raport;
  - zmienione skróty w postaci do parsowania (pkt 14);
  - lista skrótów do ręcznego ustawienia z instrukcją (pkt 15), do czytania przez człowieka;
  - wersja i ustawienia Krohnkite;
  - podkatalog z plikami paczek „brak źródła” (pkt 10);
  - podkatalog z surowymi listami (pkt 7);
  - plik z wersją formatu.

  Format ustal na początku i opisz w README. Po pierwszym wydaniu zmiany formatu tylko kartą, a stare eksporty muszą się dalej wczytywać.
- Pliki eksportu są **parsowane** (`awk`, `read`), nigdy wczytywane przez `source` ani `eval`.
- **Tryb z plikiem odpowiedzi** (`--odpowiedzi PLIK`): zamiast okienek `whiptail` wybory są czytane z pliku w tym samym formacie co zapisany wybór. Służy testom w kontenerze. `pacman` działa wtedy z `--noconfirm`.
- **Tryb `--na-sucho`** (pkt 13): tylko import, bez żadnych zmian w systemie.
- Testy: `bats-core` i `shellcheck` (oba w repo `extra`) to nowe biblioteki, więc wymagają karty. Bez zgody: zwykły skrypt testowy w bashu.

## Stan
- Etapy: kroki 0–7 zrobione; **teraz** krok 8 (domknięcie); później: przeprowadzka na prawdziwym systemie (robi użytkownik).
- Krok 8: usługi – zrobione; README – zrobione; końcowy przegląd `/code-review low` – zrobiony (całe `lib/` i `bin/`, dwa znaleziska naprawione z testem); nazwy przycisków na Plasmie 6 – zrobione 2026-12-20 z nagrania użytkownika (Plasma po angielsku: KWin Scripts, „Get New…”, „Apply” potwierdzone; teksty podają nazwy polskie i angielskie). Ekran Skróty i nazwy grup sprawdzone w źródłach KDE.

## Kroki
Każdy krok to cienki plaster ze sprawdzeniem i commitem. Najpierw paczki, potem KDE: po kroku 5 narzędzie nadaje się już do przeprowadzki.

0. **Przygotowanie projektu.** ~~Założenie projektu komendą `zaloz-projekt`~~ — skryptu nie ma na tym komputerze; repozytorium gita, `CLAUDE.md`, ten plan i `docs/decyzje.md` założył agent (2026-12-17). Zrobione.
1. **Testy-najpierw dla parsowania** na stałych przykładach. Najpierw karta: bats-core i shellcheck. Przykłady:
   - historia fisha (z deduplikacją, `when:`, `flatpak run`, przedrostkami `sudo`/`env X=1`/`time` i funkcją fisha jako „nieznane”) i basha (z powtórzeniami);
   - mała baza SQLite w trybie WAL z `ResourceEvent` i `ResourceScoreCache`, tworzona w teście (część zdarzeń tylko w `-wal`). Zawiera uruchomienia `applications:*` oraz otwarte pliki z `initiatingAgent` w obu formach (`gwenview` i `org.kde.gwenview`) i pozycję niebędącą programem (`/usr/lib/xdg-desktop-portal-kde`). Program otwierany tylko przez pliki musi wyjść jako używany;
   - `pacman.conf` z wyłączonym `multilib`;
   - wyjście `pacman -Sl` z paczką w dwóch repo;
   - katalogi plików `.desktop` (z nadpisaniem w `~/.local` i własnym programem do pominięcia);
   - `~/.config/autostart` z wpisem włączonym i z `Hidden=true`;
   - `kglobalshortcutsrc` ze zwykłym skrótem, `none`, pustym wpisem `[services]` przy pliku bez `X-KDE-Shortcuts=`, `none` przy pliku z klawiszem domyślnym, KRunnerem (dodany klawisz), akcją inną niż `_launch` i wpisem do nieistniejącego pliku `.desktop`.

   `pacman`, `flatpak`, `curl` i `fakeroot` zastępują atrapy przez podmianę `PATH`.
2. **Wynik używania, kategorie, „bez śladów użycia”, ostatnie użycie** → raport w terminalu i w pliku (pkt 1–5). Sprawdź na prawdziwym systemie:
   - Floorp, Claude i Dolphin są na pierwszym miejscu w swoich kategoriach;
   - Gwenview jest wśród używanych (otwierany głównie przez pliki);
   - Alacritty (skrót) i Syncthing (autostart) są wśród używanych z podanym powodem;
   - `pipewire`, `networkmanager` i `rsync` (jeśli zainstalowany) są na liście „bez śladów użycia”;
   - w raporcie nie ma żadnego `WebApp-*`.
3. **Listy w whiptail** z datą ostatniego użycia i zapis eksportu: paczki z listą repo, surowe listy, repozytoria, źródła Flatpaka, pliki paczek „brak źródła” (pkt 6, 7, 10, 11). Tryb `--odpowiedzi`.
4. **Import paczek** (pkt 8–13):
   - `pacman -Syu` za zgodą;
   - sprawdzenie repozytoriów z zatrzymaniem;
   - pomijanie zainstalowanych;
   - zamienniki z ostrzeżeniem o danych Flatpaka;
   - checkboxy ze źródłami i wykluczaniem kolizji;
   - instalacja jedną transakcją z przejściem paczka po paczce przy błędzie;
   - AUR przez API (zbiorczo), yay/paru, `pacman -U` dla plików, flatpak;
   - lista niezainstalowanych, wypisanie repozytoriów;
   - tryb `--na-sucho` z bazą w katalogu tymczasowym.
5. **Sprawdzenie części paczek:**
   - `/code-review low`, potem `--na-sucho` na tym systemie (eksport stąd, import na sucho tutaj, bez zmian). Sprawdź, że systemowa baza pacmana (`/var/lib/pacman/sync`) nie zmieniła daty modyfikacji.
   - **Zrobione 2026-12-20:** przegląd bez znalezisk, `--na-sucho` na tym systemie (191 „już są”, baza pacmana nietknięta). Kontener pominięty z wyboru użytkownika (`docs/decyzje.md`); punkty o kontenerze poniżej nieaktualne.
   - **2026-12-20, wznowione:** `tests/kontener` (uruchamia użytkownik, obraz archlinux, dwa przebiegi `--odpowiedzi`); wynik w `kontener-wynik/`. CachyOS, wyłączony `multilib` i EndeavourOS – jeszcze nie.
   - Potem import na czystym systemie w kontenerze `podman` (obrazy archlinux i cachyos) w trybie `--odpowiedzi`, także z wyłączonym `multilib` i z drugim uruchomieniem (wszystko „już jest”).
   - Kontener domyślnie działa jako root, a skrypt odmawia uruchomienia jako root. Obraz testowy zakłada więc zwykłego użytkownika z `sudo` bez hasła (tylko w kontenerze) i uruchamia skrypt jako on. Tak samo działa `makepkg` przy AUR.
   - EndeavourOS nie ma oficjalnego obrazu: sprawdź na archlinux z dodanym repo `endeavouros` (klucze tylko w kontenerze) albo pomiń z adnotacją.
   - Flatpak w kontenerze bez uprawnień zwykle nie działa: część Flatpaka sprawdź na atrapie `flatpak` i zaznacz w raporcie, że nie sprawdzono jej na prawdziwym systemie.
   - Pobranie obrazów wymaga zgody użytkownika: podaj nazwę, źródło i rozmiar.
   - **Po testach decyzja kartą** (rozstrzygnięte 2026-12-20: opcja dla użytkownika, opis w README w kroku 8): czy tryb `--odpowiedzi` ma być zwykłą, opisaną w README opcją dla użytkownika (powtórzenie importu z tymi samymi wyborami bez klikania), czy zostaje tylko do testów.
6. **Eksport KDE** (pkt 14, 15): zmienione skróty (zwykłe, `[services]` z dodanymi i odebranymi klawiszami, Krohnkite), wersja i ustawienia Krohnkite, plik z listą skrótów do odhaczania z instrukcją. Testy na atrapie katalogu domowego z przykładami z kroku 1. Na prawdziwym systemie (tylko odczyt) sprawdź, że lista zawiera Alacritty `Meta+Return`, KRunnera z samym `Meta+Space` i skróty Krohnkite, a nie zawiera `rofi`.
   - **Zrobione 2026-12-20** na atrapach (testy); sprawdzenie na prawdziwym `kglobalshortcutsrc` czeka na eksport uruchomiony przez użytkownika.
7. **Import KDE i rozpoznanie pulpitu** (pkt 15, 16, 18): rozpoznanie pulpitu nowego systemu na starcie importu z poleceniem, co zrobić; na menedżerze okien bez części Krohnkite, za to z listą skrótów jako ściągą zapisaną do pliku. Przed budową karta: czy eksport ma zapisywać używane części Plasmy (np. `spectacle`), żeby import na menedżerze okien mógł przypomnieć o zamienniku (zmiana formatu eksportu). Dalej: warunek Krohnkite, ustawienia z porównaniem wersji (`main.xml`), kopia `kwinrc`, przeładowanie KWin, lista skrótów z oznaczeniami „najpierw zainstaluj”. Przypadek „Krohnkite nie zainstalowany” musi dać komunikat i pełną listę skrótów. Testy na atrapie katalogu domowego i atrapie `busctl`; nie przeładowywać prawdziwego KWin bez zgody.
   - **Zrobione 2026-12-20** na atrapach (testy); eksport zapisuje `pulpit.tsv` (decyzja w `docs/decyzje.md`). Prawdziwy `kwriteconfig6` i przeładowanie KWin nie sprawdzone.
8. **Usługi do wglądu** (pkt 17), README z instrukcją (także: „przed importem zainstaluj i włącz Krohnkite” i rozdział o `--odpowiedzi`: format pliku, linie `@aktualizuj`, `@kontynuuj-bez-repo`, `@zbuduj-yay`), sprawdzenie nazw przycisków z instrukcji skrótów na prawdziwej Plasmie 6 (tylko oglądanie, bez zmian), końcowe `/code-review low`.
   - **Usługi zrobione 2026-12-20** na atrapach (testy) i odczycie tego systemu (`uslugi.tsv`, decyzja w `docs/decyzje.md`). README zrobione 2026-12-20 (`0346be6`). Zostaje przegląd reszty kodu i przyciski na Plasmie 6.

## Czego nie robić
- Nie dotykać prawdziwego `~/.config` użytkownika podczas testów: używać atrapy `HOME`.
- Nie zapisywać `kglobalshortcutsrc` i nie wołać menedżera skrótów (kglobalaccel), ani na starym, ani na nowym systemie.
- Nie instalować niczego na tym systemie bez zgody. Testy importu tylko w kontenerze; na tym systemie wyłącznie `--na-sucho`.
- Nie zmieniać `pacman.conf` ani kluczy pacmana (poza kontenerem testowym), także nie włączać `multilib` za użytkownika.
- Nie instalować po samym `pacman -Sy`. Nie odświeżać systemowej bazy pacmana w `--na-sucho`.
- Nie instalować Krohnkite.
- Nie przenosić wyglądu, paneli, tapet ani innych ustawień KWin.
- Nie zajmować się własnymi programami użytkownika (`.desktop` tylko w `~/.local`, własne skrypty).
- Nie włączać usług.
- Bez podpisu Claude w commitach.
