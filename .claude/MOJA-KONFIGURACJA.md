# Mapa konfiguracji projektu

Następny przegląd zasad (`/przeglad-zasad`): 2027-01-17.

- `CLAUDE.md` – zasady projektu: plan i decyzje w `docs/`, tylko bash, testy na atrapach, bez instalowania na tym komputerze (dodane 2026-12-17).
- `CLAUDE.md`: shellcheck w sprawdzeniu obejmuje też `bin/*` (skrypt główny, dodane 2026-12-17).
- `CLAUDE.md`: pułapki o locale w awk i o stderr `bin/migracja` w testach (dodane 2026-12-17).
- Izolacja (poziom `izolacja`, z centrali): `.claude/settings.json`, `.claude/hooks/blokada-gita.js`, `.githooks/pre-commit`, skill `sprawdz-izolacje` (dodane 2026-12-17).
- `tests/bats-core/` (bats 1.14.0 w projekcie) i `tests/sprawdz` (pełne sprawdzenie); `CLAUDE.md` wskazuje je zamiast `bats` z systemu (dodane 2026-12-17).
- Propozycje w `.claude/do-centrali/`: `bramka-sprawdzenie.md` (bramka woła `tests/sprawdz`), `izolacja-narzedzia-w-domu.md` (dodane 2026-12-17); `siec-aur.md` (ustawienie projektu: domena `aur.archlinux.org` w sieci izolacji, dodane 2026-12-17).
- Start z centrali (formularz 2026-12-17): `CLAUDE.md` dostał `@HANDOVER.md`, nagłówek „Ten projekt”, „Granice pracy” i dodatki do ogólnych zasad (ogólne działają z osobistego `~/.claude/CLAUDE.md`, bez kopii). Commitowane pliki wzoru: `zbuduj` (zaślepka kontenera), `narzedzia/` (sprawdzanie stylów CSS w bramce), skille `nowy-projekt` i `aktualizuj-projekt`, `.claude/hooks/package.json`. `.gitignore`: wzorce sekretów i folderów roboczych.
- Skille na prośbę (szkic, prototyp, drawing-board, user-roleplay, na-telefonie, przeglad-zasad, ocena-projektu): propozycja `.claude/do-centrali/skille-na-prosbe.md`; działa po „Wgraj do projektu” w edytorze centrali i restarcie. Włączenie na stałe: zmiana trybu praktyki w edytorze.
- `CLAUDE.md`: pułapki o `run` w bats i pytaniach pacmana na stderr (dodane 2026-12-18).
- `CLAUDE.md`: pułapka o whiptail rysującym na stdout; atrapy git/makepkg/yay w pułapce o atrapach (dodane 2026-12-19).
- `CLAUDE.md`: pułapka o zablokowanych serwerach lustrzanych pacmana i podmanie w izolacji (dodane 2026-12-20).
- `CLAUDE.md`: pułapka o `systemctl` bez `--root` w izolacji (dodane 2026-12-20).
- `CLAUDE.md`: pułapka o sprawdzaniu prawdziwego whiptail przez `script` i braku języka w terminalu użytkownika (dodane 2026-12-20).
- Zdalne repo: prywatne `origin` na GitHubie (2026-12-18); `CLAUDE.md` każe przypominać o `git push` zamiast proponować kopię.
- Formatowanie shfmt: włączone 2026-12-17 (`shfmt -i 4 -ci` w `tests/sprawdz`, zasada w `CLAUDE.md`, „Ten projekt”).
- `CLAUDE.md`: projekt zamknięty, „dalej” bez kolejnego kroku (zmienione 2026-12-23).

## Zmiany z edytora

- 2026-12-20: aktualizacja z centrali a914e5a → d2e30c8, naniesione proste zmiany: 2 (dla agenta zostały: 1)
