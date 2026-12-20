# Migracja systemu

Narzędzie do przeniesienia programów (paczki Archa, AUR, Flatpak) i ustawień KDE na nowy
system: Arch, EndeavourOS, CachyOS. Plan i zakres: `docs/plan.md`.

## Eksport (stary system)

```bash
bin/migracja eksport KATALOG
```

Liczy, których programów używasz, wypisuje raport i pokazuje listy z checkboxami (jedna na
kategorię i lista „Bez śladów użycia”). Przy każdej pozycji jest data ostatniego użycia.
Zaznaczone pozycje trafiają do wyboru, który import zainstaluje. Gdy brakuje `whiptail`,
skrypt doinstalowuje paczkę `libnewt`.

Zapisuje też zmienione skróty KDE (tylko czyta `~/.config/kglobalshortcutsrc`) i ustawienia
Krohnkite. Lista skrótów do ręcznego ustawienia na nowym systemie jest w
`KATALOG/skroty-do-ustawienia.txt`.

`--odpowiedzi PLIK` zamiast okienek czyta wybór z pliku (opis niżej, „Plik odpowiedzi”).

## Import (nowy system)

### Przed importem

Na Plasmie zainstaluj i włącz Krohnkite, zanim uruchomisz import: import tylko przenosi jego
ustawienia, sam go nie instaluje. W Ustawieniach systemowych: Zarządzanie oknami → Skrypty
KWin → „Pobierz nowe skrypty…” → Krohnkite, potem zaznacz go na liście i kliknij „Zastosuj”.
Po angielsku: Window Management → KWin Scripts → „Get New…” → Krohnkite, zaznacz, „Apply”.
Bez tego import napisze w części „Krohnkite”, że go nie ma, i każe uruchomić import ponownie
(programy instaluje i tak).

```bash
bin/migracja import --na-sucho KATALOG
bin/migracja import KATALOG
```

Pierwsza komenda to próba bez instalowania: dla każdego wybranego programu ustala źródło na
nowym systemie (repo dystrybucji > core/extra/multilib > repo dodatkowe > AUR = Flatpak, na
końcu plik paczki z eksportu) i wypisuje, co i skąd zostałoby zainstalowane, co już jest,
czemu brakuje repozytorium i czego nie ma skąd wziąć. Niczego nie zmienia. Druga instaluje.

Gdy jakiś program jest tylko w repozytorium, którego nowy system nie ma (np. wyłączony
`multilib`), import najpierw pokazuje okno z listą repozytoriów i programów: „Przerwij” (włącz
albo dodaj repozytorium i uruchom import ponownie) albo „Kontynuuj bez nich” (zostaną na liście
końcowej). Potem okno wyboru źródła dla par zamiennik z repo / oryginał z AUR albo Flatpaka.

Na starcie import rozpoznaje pulpit nowego systemu. Plasma (zainstalowany `plasma-desktop`):
na końcu ustawia Krohnkite (gdy jest zainstalowany i włączony; przedtem kopia
`~/.config/kwinrc.bak-RRRR-MM-DD`) i wypisuje listę skrótów z oznaczeniami „najpierw zainstaluj”.
Inny pulpit albo menedżer okien (sesje logowania w `/usr/share/wayland-sessions` i
`/usr/share/xsessions`): Krohnkite pominięty, skróty jako ściąga w `KATALOG/skroty-sciaga.txt`
i przypomnienie o używanych częściach Plasmy. Gdy nic nie rozpoznano, okno „Kontynuuj” /
„Przerwij”.

Import bez `--na-sucho` najpierw pyta o aktualizację systemu (`sudo pacman -Syu`), potem
instaluje paczki z repozytoriów, z AUR (przez yay albo paru; gdy ich nie ma, najpierw instaluje
yay z repozytorium albo buduje go z AUR po pokazaniu przepisu PKGBUILD), pliki paczek
z `KATALOG/paczki/` i Flatpaki (brakujące źródło Flatpaka dodaje z adresem z eksportu). Co się
nie udało, trafia na listę „Nie zainstalowano” z powodem.

### Usługi

Na końcu importu część „Usługi” porównuje usługi systemd włączone ręcznie na starym systemie
(`uslugi.tsv`) ze stanem nowego. Niczego nie włącza: wypisuje, ile już jest włączonych, gotowe
komendy (`sudo systemctl enable --now …`, dla usług użytkownika `systemctl --user …`) dla
reszty i listę usług, których tu nie ma (najpierw zainstaluj program, który je dostarcza).
Usługę zamaskowaną poprzedza komenda `unmask`. Przejrzyj listę i uruchom tylko te komendy,
których potrzebujesz.

## Plik odpowiedzi (`--odpowiedzi PLIK`)

Zamiast okienek wybory są czytane z pliku. Przydaje się, gdy powtarzasz eksport albo import
z tymi samymi wyborami (np. po przerwaniu) i w testach. Format:

- jedna pozycja w linii; spacje na brzegach linii są pomijane, tak samo puste linie i linie
  od `#` (komentarz);
- id programu (nazwa paczki albo id Flatpaka, jak w `wybor.txt`) – program zaznaczony;
- linia od `@` – zgoda na krok, który w okienku wymagałby kliknięcia (lista niżej).

Eksport: plik to lista programów do przeniesienia, czyli dokładnie format `wybor.txt` – można
podać `wybor.txt` z poprzedniego eksportu. Id, którego nie ma na listach, daje ostrzeżenie
i jest pomijane.

Import: id wybierają źródło w parach „zamiennik z repo / oryginał z AUR albo Flatpaka”. Wpisz
jeden program z pary; wpisanie obu kończy import błędem, a gdy nie wpiszesz żadnego, nie
zostanie zainstalowany żaden z nich. Programy spoza par instalują się bez wpisu. Linie zgody:

| Linia | Okno, które zastępuje | Bez tej linii |
|---|---|---|
| `@kontynuuj-bez-repo` | brak repozytorium dla części programów: „Kontynuuj bez nich” | import się zatrzymuje z listą |
| `@kontynuuj-bez-pulpitu` | nie rozpoznano pulpitu: „Kontynuuj” | import się zatrzymuje |
| `@aktualizuj` | zgoda na `sudo pacman -Syu` (tylko bez `--na-sucho`) | import się zatrzymuje |
| `@zbuduj-yay` | budowa yay z AUR, gdy nie ma yay ani paru, także w repozytoriach | paczki z AUR trafiają na listę „Nie zainstalowano” |

Przy imporcie z plikiem odpowiedzi `pacman`, yay/paru i `flatpak` działają z `--noconfirm`
(nie zadają pytań); `sudo` nadal pyta o hasło. Przykład:

```text
# wybór źródeł
firefox
@kontynuuj-bez-repo
@aktualizuj
```

## Katalog eksportu – format w wersji 1

Wszystkie pliki to zwykły tekst w UTF-8. Pliki `.tsv` mają pola rozdzielone tabulatorem;
linie zaczynające się od `#` są komentarzem (pierwsza linia opisuje kolumny). Pole bez
wartości to `-`. Import czyta te pliki parserem, nigdy przez `source`.

| Plik | Zawartość |
|---|---|
| `wersja` | numer wersji formatu, teraz `1` |
| `raport.txt` | raport używania dla człowieka (to samo, co w terminalu) |
| `programy.tsv` | kandydaci do przeniesienia, kolumny niżej |
| `wybor.txt` | wybrane id, jedno w linii (`#` – komentarz) |
| `flatpaki.tsv` | `id`, `instalacja` (`system`/`user`), `zrodlo` (np. `flathub`) |
| `zrodla-flatpak.tsv` | `nazwa`, `adres`, `instalacja` (`system`/`user`) |
| `repozytoria-dodatkowe.tsv` | `repo`, `adres` – repo spoza core/extra/multilib i repo dystrybucji, do ręcznego dodania |
| `spoza-repo.tsv` | wybrane paczki spoza repo: `nazwa`, `wersja`, `status`, `plik`, `bajty` |
| `paczki/` | pliki paczek „brak źródła” z pamięci podręcznej pacmana (import: `pacman -U`) |
| `skroty.tsv` | zmienione skróty KDE do parsowania, kolumny niżej |
| `skroty-do-ustawienia.txt` | lista zmienionych skrótów do odhaczania (`[ ]`) z instrukcją, do czytania przez człowieka |
| `krohnkite-wersja` | wersja Krohnkite ze starego systemu albo `-`, gdy go nie było |
| `krohnkite.tsv` | `klucz`, `wartosc` – sekcja `[Script-krohnkite]` z `kwinrc`; wartość w zapisie KConfig, tak jak w pliku (np. `\s` to spacja) |
| `pulpit.tsv` | `id`, `ostatnie` – używane części pulpitu Plasma (grupa `plasma`); brak pliku w starszym eksporcie = brak przypomnienia |
| `uslugi.tsv` | `zakres` (`system` albo `uzytkownik`), `usluga` – usługi włączone ręcznie: systemowe włączone wbrew domyślnemu ustawieniu (preset), użytkownika z dowiązań w `~/.config/systemd/user/*.wants`; import tylko je wypisuje z komendami, nigdy nie włącza; brak pliku w starszym eksporcie = komunikat |
| `skroty-sciaga.txt` | zapisuje import na innym pulpicie niż Plasma: ściąga skrótów do konfiguracji menedżera okien |
| `surowe/` | `pacman-Q.txt`, `pacman-Qqe.txt`, `pacman-Qqm.txt`, `flatpak-list.txt` – nieobrobione listy na wypadek błędu w rankingu |

### `programy.tsv`

| Kolumna | Znaczenie |
|---|---|
| `status` | `uzywany`, `nieuzywany` albo `bez_sladow` |
| `kategoria` | polska nazwa kategorii menu, `Terminal` albo `-` (bez śladów) |
| `id` | nazwa paczki albo identyfikator Flatpaka |
| `typ` | `jawna`, `zaleznosc` albo `flatpak` |
| `wynik` | używanie 0–2 (tylko do kolejności) |
| `kde`, `terminal` | zdarzenia KDE i różne linie historii terminala |
| `ostatnie` | ostatnie użycie, czas unix |
| `powod` | powód „na pewno używany” (np. `autostart`, `skrót Meta+Return`) |
| `repo` | wszystkie repo, które mają paczkę o tej nazwie, po przecinku, w kolejności z `pacman.conf` (pierwsze to przypuszczalne repo pochodzenia) |

### `skroty.tsv`

Kilka klawiszy w jednym polu rozdziela znak `\x1f` (nie `|` ani przecinek, bo `Meta+|` i `Meta+,`
to klawisze).

| Kolumna | Znaczenie |
|---|---|
| `rodzaj` | `zwykly`, `krohnkite` (skrót KWin z akcją od `Krohnkite`), `program` (skrót uruchamiający program), `brak_programu` (skrót do programu, którego na starym systemie już nie ma) albo `wlasny` (skrót do własnego programu z `~/.local/share/applications`); dwa ostatnie są tylko do wglądu |
| `komponent` | sekcja z `kglobalshortcutsrc` (np. `kwin`), a dla programu plik `.desktop` |
| `grupa` | nazwa grupy z Ustawień systemowych, a dla programu jego nazwa z pliku `.desktop` |
| `akcja` | nazwa akcji; dla programu `_launch` (uruchomienie) albo akcja z pliku `.desktop` |
| `opis` | opis akcji widoczny w Ustawieniach systemowych; dla programu nazwa akcji innej niż `_launch` |
| `obecne`, `domyslne` | klawisze na starym systemie i domyślne (dla programu z `X-KDE-Shortcuts=`) |
| `dodane`, `odebrane` | klawisze, których nie ma w domyślnych, i domyślne, których nie ma obecnie |
| `paczka` | dla programu paczka albo Flatpak z plikiem `.desktop` |

### `spoza-repo.tsv`, kolumna `status`

- `aur` – paczka jest w AUR;
- `brak_zrodla` – nie ma jej w AUR ani w repo; `plik` to jej kopia w `paczki/` albo `-`, gdy
  pamięć podręczna pacmana jej nie ma;
- `nieznane` – AUR był nieosiągalny podczas eksportu; plik skopiowany na zapas.

### Zmiany formatu

Po pierwszym wydaniu format zmienia się tylko z nowym numerem w `wersja`, a import musi dalej
czytać starsze eksporty.
