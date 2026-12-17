# Migracja systemu – zasady projektu

- Plan: `docs/plan.md`, decyzje i powody: `docs/decyzje.md`. Zamkniętych decyzji nie otwierasz bez nowego powodu. „Dalej” = następny krok z `docs/plan.md`.
- Tylko bash (bez Pythona), liczenie w `awk`, `set -euo pipefail`. Pliki eksportu parsujesz, nigdy `source`/`eval`.
- Testy zawsze na atrapie `HOME` i atrapach komend w `PATH`; prawdziwego `~/.config`, bazy KDE, historii i `kglobalshortcutsrc` nie zmieniasz.
- Na tym komputerze niczego nie instalujesz i nie wołasz `sudo`; import tylko `--na-sucho`, prawdziwe instalacje tylko w kontenerze `podman`.
- Nie zmieniasz `pacman.conf`, kluczy pacmana, usług ani KWin (poza kontenerem i atrapami).
- Układ: funkcje w `lib/<obszar>.sh` (wczytanie nic nie robi poza definicjami), testy w `tests/<obszar>.bats`, przykłady w `tests/fixtures/<obszar>/`, atrapy komend w `tests/atrapy/`. Ścieżki systemowe zawsze z przedrostkiem `${MIGRACJA_ROOT:-}`.
- Pełne sprawdzenie jednym poleceniem: `tests/sprawdz` (obie poniższe komendy). Sprawdzenie: `tests/bats-core/bin/bats tests/` (jeden obszar: `tests/bats-core/bin/bats tests/<obszar>.bats`; bats z systemu jest niewidoczny w izolacji) i `LC_ALL=C.UTF-8 shellcheck -s bash lib/*.sh tests/*.bats tests/helper.bash tests/atrapy/* tests/sprawdz bin/*` (bez `LC_ALL` shellcheck pada na polskich znakach); oba muszą przejść przed commitem.
- Klawisze w jednym polu rozdziela znak `\x1f`, nie `|`, bo `Meta+|` to klawisz.

## Pułapki
- W bats `! komenda` w środku testu nigdy go nie oblewa: pisz `run ! …` albo `! komenda || false` (shellcheck SC2314).
- Test wołający `pacman`/`flatpak`/`curl` piszesz dopiero, gdy atrapa jest w `tests/atrapy/`; bez niej poleci prawdziwa komenda.
- W systemie brak domyślnego locale, więc awk liczy bajty zamiast znaków (`%-26s`, `length`): testy sprawdzające szerokość tekstu ustawiają `LC_ALL=C.UTF-8`.
- `bin/migracja` pisze komunikaty postępu na stderr: w testach `run --separate-stderr`, inaczej trafią do `$output`.
- Test `bin/migracja eksport` bez `--odpowiedzi` wymaga `ATRAPA_WHIPTAIL_KATALOG` (atrapa whiptail bez niego odmawia). Test „brak komendy” (whiptail, flatpak) nie może liczyć na PATH: prawdziwe są w `/usr/bin`; okrój PATH albo nadpisz nazwę komendy (np. `ZRODLA_FLATPAK`).
- `pacman -Qqm` kończy się kodem 1, gdy nie ma paczek spoza repo, a `grep` – gdy nic nie pasuje: przy `set -e` dopuszczaj kod 1 (`|| [ "$?" -eq 1 ]`), nie `|| true`.
- W izolacji `git status` pokazuje jako nowe `.bashrc`, `.gitconfig`, `.mcp.json`, `zbuduj`, `narzedzia`, `.claude/agents` itp.: to zaślepki sandboxa (urządzenie `1,3`, czyli `/dev/null`), nie pliki projektu. Nie dodawaj ich do commitów; `git add` tylko po nazwach.
- Bramka przed commitem sprawdza wszystkie zmienione pliki: `git commit -- ścieżki` przy innych zmianach pada; rób jeden commit albo `git stash`.
