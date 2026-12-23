# migracja

@HANDOVER.md

## Ten projekt

Narzędzie w bashu do przenoszenia używanych programów i ustawień KDE między systemami na Archu: eksport ze starego, import na nowym.

- **Projekt zamknięty 2026-12-23**, wnioski: `docs/wnioski.md`. „Dalej” nie ma kolejnego kroku: powiedz to i zapytaj, co zrobić; kodu nie rozwijasz bez prośby.
- Plan: `docs/plan.md`, decyzje i powody: `docs/decyzje.md`. Zamkniętych decyzji nie otwierasz bez nowego powodu.
- Tylko bash (bez Pythona), liczenie w `awk`, `set -euo pipefail`. Pliki eksportu parsujesz, nigdy `source`/`eval`.
- Testy zawsze na atrapie `HOME` i atrapach komend w `PATH`; prawdziwego `~/.config`, bazy KDE, historii i `kglobalshortcutsrc` nie zmieniasz.
- Na tym komputerze niczego nie instalujesz i nie wołasz `sudo`; import tylko `--na-sucho`, prawdziwe instalacje tylko w kontenerze `podman`.
- Nie zmieniasz `pacman.conf`, kluczy pacmana, usług ani KWin (poza kontenerem i atrapami).
- Układ: funkcje w `lib/<obszar>.sh` (wczytanie nic nie robi poza definicjami), testy w `tests/<obszar>.bats`, przykłady w `tests/fixtures/<obszar>/`, atrapy komend w `tests/atrapy/`. Ścieżki systemowe zawsze z przedrostkiem `${MIGRACJA_ROOT:-}`.
- Pełne sprawdzenie jednym poleceniem: `tests/sprawdz` (testy, shellcheck i format). Sprawdzenie: `tests/bats-core/bin/bats tests/` (jeden obszar: `tests/bats-core/bin/bats tests/<obszar>.bats`; bats z systemu jest niewidoczny w izolacji) i `LC_ALL=C.UTF-8 shellcheck -s bash lib/*.sh tests/*.bats tests/helper.bash tests/atrapy/* tests/sprawdz bin/*` (bez `LC_ALL` shellcheck pada na polskich znakach); oba muszą przejść przed commitem.
- Format: `shfmt -i 4 -ci` (4 spacje, wcięte gałęzie `case`). Przed commitem formatujesz zmienione pliki tą komendą z `-w`; `tests/sprawdz` sprawdza ją z `-d`. Pliki w `tests/bats-core/` zostawiasz.
- Klawisze w jednym polu rozdziela znak `\x1f`, nie `|`, bo `Meta+|` to klawisz.

### Pułapki
- W bats każde `run` (także `run ! grep`) nadpisuje `$output` i `$stderr`: sprawdzenia wyniku polecenia stawiaj przed nim.
- W bats `run` wyłącza `set -e`: test na to, czy błąd w funkcji przerywa `bin/migracja`, uruchamiaj w osobnym bashu (`run bash -c 'set -euo pipefail; source …; funkcja'`).
- `pacman` bez `--noconfirm` zadaje pytania na stderr: nie przekierowuj jego stderr tylko do pliku (użyj `tee`).
- W bats `! komenda` w środku testu nigdy go nie oblewa: pisz `run ! …` albo `! komenda || false` (shellcheck SC2314).
- Test wołający `pacman`/`flatpak`/`curl`/`git`/`makepkg`/`yay` piszesz dopiero, gdy atrapa jest w `tests/atrapy/`; bez niej poleci prawdziwa komenda.
- W systemie brak domyślnego locale, więc awk liczy bajty zamiast znaków (`%-26s`, `length`): testy sprawdzające szerokość tekstu ustawiają `LC_ALL=C.UTF-8`.
- `whiptail` rysuje okno na stdout (wynik list daje na stderr): w funkcji, która oddaje wynik przez stdout albo jest wołana w `$(…)`/z przekierowaniem, okna tak/nie i komunikaty z `>&2`. Atrapa tego nie wykryje.
- `bin/migracja` pisze komunikaty postępu na stderr: w testach `run --separate-stderr`, inaczej trafią do `$output`.
- Test `bin/migracja eksport` bez `--odpowiedzi` wymaga `ATRAPA_WHIPTAIL_KATALOG` (atrapa whiptail bez niego odmawia). Test „brak komendy” (whiptail, flatpak) nie może liczyć na PATH: prawdziwe są w `/usr/bin`; okrój PATH albo nadpisz nazwę komendy (np. `ZRODLA_FLATPAK`).
- `pacman -Qqm` kończy się kodem 1, gdy nie ma paczek spoza repo, a `grep` – gdy nic nie pasuje: przy `set -e` dopuszczaj kod 1 (`|| [ "$?" -eq 1 ]`), nie `|| true`.
- W izolacji `git status` pokazuje jako nowe `.bashrc`, `.gitconfig`, `.mcp.json`, `.claude/agents` itp.: to zaślepki sandboxa (urządzenie `1,3`, czyli `/dev/null`), nie pliki projektu. Nie dodawaj ich do commitów; `git add` tylko po nazwach.
- W izolacji serwery lustrzane pacmana są zablokowane (`CONNECT tunnel failed, response 403`), więc `import --na-sucho` zawsze spada na systemową bazę; podman nie działa (brak `/run/user/1000`). Eksport na prawdziwych danych uruchamia użytkownik do folderu `eksport-proba/` w projekcie (ignorowany przez gita).
- W izolacji `systemctl` bez `--root` pada (`Failed to connect to system scope bus via local transport: Operation not permitted`): odczyt usług tylko z `--root=/`, w testach atrapa `tests/atrapy/systemctl`.
- Test na czystym Archu: `tests/kontener` uruchamia użytkownik poza izolacją, log czytasz z `kontener-wynik/`. W odpowiedziach importu identyfikatory programów rozstrzygają tylko pary; które programy instalować, mówi `wybor.txt` eksportu.
- Prawdziwy whiptail sprawdzisz bez ekranu: `script -qc "whiptail …" "$TMPDIR/log" </dev/null` pod `timeout 2`, potem `grep` w logu (krzaczki `<9B>`, kody kolorów `\e[..m`). Terminal użytkownika może nie mieć ustawionego języka, choć w izolacji `LANG` jest.
- Bramka przed commitem sprawdza wszystkie zmienione pliki: `git commit -- ścieżki` przy innych zmianach pada; rób jeden commit albo `git stash`.

# Jak ze mną pracować

Ogólne zasady są w osobistym `~/.claude/CLAUDE.md`; tu tylko dodatki projektu i rozstrzygnięcia.

- Plan przed zmianą kilku miejsc ma też punkt „Podagenci: które kroki równolegle”. Moje „ok” na plan to wyraźna prośba o podagentów z tego punktu.
- Pod koniec kroku usuwasz własne pliki robocze (szkice, makiety po wyborze, stare kopie i wersje) i wymieniasz je w raporcie.
- Moje zasady i skille w tym projekcie (wygrywa z zasadą osobistą o `~/.claude/`): trafiają do tego projektu (`CLAUDE.md`, `.claude/skills/`), nigdy do `~/.claude/`. Zasadę, skill albo ustawienie przydatne też innym projektom zapisujesz jako propozycję `.claude/do-centrali/<krótka-nazwa>.md` (nagłówek między `---`: `rodzaj: zasada|skill|ustawienie`, `cel: wzór|ogólne|projekt`, `dlaczego:`; pod nim treść albo fragment JSON) i mówisz o niej w raporcie. Każdą zmianę wpisz do mapy `.claude/MOJA-KONFIGURACJA.md`.
- Kopia: prywatne repozytorium `origin` na GitHubie. Po commitach przypomnij jednym zdaniem o `git push` (wysyłam ja).

# Praca z kodem

- Commit to samo `git commit -m "…"` (kilka `-m` na akapity), bez `cd`, `&&`, potoków i heredoca. Do commita dodajesz konkretne pliki (`git add <pliki>`), nigdy `git add -A` ani `git add .`.

# Granice pracy

- Pracujesz wyłącznie w folderze tego projektu. Nie czytasz ani nie zapisujesz plików poza nim, w szczególności w katalogu domowym (`~/`). Wyjątek tylko do odczytu: skille z `~/.claude/skills/` (z ich plikami) i, dla `/post-mortem`, zapisy rozmów w `~/.claude/projects/`. Reszty `~/.claude/` nie czytasz.
- Gdy zadanie wymaga pliku spoza projektu, zatrzymaj się i poproś mnie o skopiowanie go do projektu albo o `/add-dir`.
- Blokady w `.claude/settings.json` (odczyt i zapis poza projektem, sandbox) to część projektu. Plików ustawień Claude Code (`.claude/settings*.json`, `.claude/hooks/`) nie zmieniasz sam, także gdy narzędzie zapyta mnie o zgodę na zapis. Gdy potrzebny jest wyjątek: karta decyzji z tym, co wyjątek otwiera, a po akceptacji zapisujesz propozycję `.claude/do-centrali/<krótka-nazwa>.md` z nagłówkiem `rodzaj: ustawienie`, `cel: projekt`, `dlaczego:` i samym fragmentem JSON pod nim, a mnie mówisz, żebym w edytorze centrali („Do zrobienia”) kliknął „Wgraj do projektu”, i przypominasz o restarcie. `zbuduj`, `narzedzia/` i `.githooks/` (np. `SPRAWDZANE` i `SPRAWDZENIE` bramki) to pliki projektu, nie ustawienia: zmieniasz je sam narzędziami Edit i Write po mojej zgodzie w oknie; Bash ich nie zmieni.
- Odmowa z sandboxa albo blokady to informacja, a nie przeszkoda do obejścia: powiedz, czego brakuje, i zaproponuj najwęższy wyjątek.
