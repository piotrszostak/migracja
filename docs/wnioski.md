# Wnioski z projektu migracja

Projekt zamknięty 2026-12-23. Tu jest to, co warto zabrać do następnych projektów. Szczegóły: `docs/decyzje.md`.

## Co się sprawdziło

1. **Prawdziwe dane od początku.** Atrapy komend nie wykryły krzaczków w oknach whiptail ani zgubionego KRunnera. Dane z systemu pokazały też, że tylko 70 z 426 zdarzeń KDE to uruchomienia programów, a reszta to otwarte pliki.
2. **Najtrudniejszą część zastąpić prostą.** Import skrótów planowaliśmy przez trzy przeglądy; wystarczyła lista do odhaczenia.
3. **Próba na sucho i bezpieczne powtórzenie.** `--na-sucho` niczego nie zmienia, a drugi import pomija to, co już jest.
4. **Surowe dane obok przetworzonych.** Błąd w rankingu nie zabiera listy programów.
5. **Decyzja z powodem i odrzuconymi opcjami.** Zamknięte tematy nie wracają bez nowego powodu.
6. **Jedno polecenie sprawdza wszystko** (`tests/sprawdz`), a bramka uruchamia je przed commitem.
7. **Narzędzia testowe w projekcie, w stałej wersji.** Izolacja ukryła `bats` z katalogu domowego i testy przestały działać.
8. **Czego agent nie może uruchomić, uruchamia użytkownik, a log trafia do projektu.** Tak sprawdziliśmy import 191 programów w kontenerze (`tests/kontener`).

## Co zrobić inaczej

- **Najpierw zapytać o najprostszą drogę.** Do przeniesienia projektów na drugi komputer wystarczyły jedna komenda `pacman` i jedno `rsync`.
- **Przed automatyzacją zapytać:** ile razy to zrobimy i ile trwa ręcznie?
- **Wcześniej uruchomić całość na prawdziwym ekranie.** Nieczytelne okna wyszły dopiero na końcu.

## Pułapki basha i Archa

Pełna lista jest w `CLAUDE.md`, „Pułapki”. Najbardziej przydatne gdzie indziej:

- `run` w bats wyłącza `set -e` i nadpisuje `$output`; samo `! komenda` w środku testu nigdy go nie oblewa.
- `grep` bez trafień i `pacman -Qqm` bez wyników kończą się kodem 1: dopuszczać tylko 1, nie `|| true`.
- `pacman` zadaje pytania na stderr, a `whiptail` rysuje okno na stdout.
- Bez ustawionego języka awk liczy bajty zamiast znaków, a whiptail psuje polskie litery: ustawić `C.UTF-8`.
- Baza SQLite w trybie WAL trzyma świeże dane w pliku `-wal`: kopiować wszystkie trzy pliki.
- W Archu instalować po `pacman -Syu`, nigdy po samym `pacman -Sy`.

## Czego nie sprawdzono

Instalacji Flatpaków, importu ustawień Krohnkite i przeładowania KWin na prawdziwym KDE, okien importu na prawdziwym ekranie oraz EndeavourOS.
