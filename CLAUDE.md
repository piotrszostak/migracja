# Migracja systemu – zasady projektu

- Plan: `docs/plan.md`, decyzje i powody: `docs/decyzje.md`. Zamkniętych decyzji nie otwierasz bez nowego powodu. „Dalej” = następny krok z `docs/plan.md`.
- Tylko bash (bez Pythona), liczenie w `awk`, `set -euo pipefail`. Pliki eksportu parsujesz, nigdy `source`/`eval`.
- Testy zawsze na atrapie `HOME` i atrapach komend w `PATH`; prawdziwego `~/.config`, bazy KDE, historii i `kglobalshortcutsrc` nie zmieniasz.
- Na tym komputerze niczego nie instalujesz i nie wołasz `sudo`; import tylko `--na-sucho`, prawdziwe instalacje tylko w kontenerze `podman`.
- Nie zmieniasz `pacman.conf`, kluczy pacmana, usług ani KWin (poza kontenerem i atrapami).
