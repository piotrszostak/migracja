# Mapa konfiguracji projektu

- `CLAUDE.md` – zasady projektu: plan i decyzje w `docs/`, tylko bash, testy na atrapach, bez instalowania na tym komputerze (dodane 2026-12-17).
- `CLAUDE.md`: shellcheck w sprawdzeniu obejmuje też `bin/*` (skrypt główny, dodane 2026-12-17).
- `CLAUDE.md`: pułapki o locale w awk i o stderr `bin/migracja` w testach (dodane 2026-12-17).
- Izolacja (poziom `izolacja`, z centrali): `.claude/settings.json`, `.claude/hooks/blokada-gita.js`, `.githooks/pre-commit`, skill `sprawdz-izolacje` (dodane 2026-12-17).
- `tests/bats-core/` (bats 1.14.0 w projekcie) i `tests/sprawdz` (pełne sprawdzenie); `CLAUDE.md` wskazuje je zamiast `bats` z systemu (dodane 2026-12-17).
- Propozycje w `.claude/do-centrali/`: `bramka-sprawdzenie.md` (bramka woła `tests/sprawdz`), `izolacja-narzedzia-w-domu.md` (dodane 2026-12-17); `siec-aur.md` (ustawienie projektu: domena `aur.archlinux.org` w sieci izolacji, dodane 2026-12-17).
