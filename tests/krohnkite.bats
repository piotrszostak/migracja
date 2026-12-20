#!/usr/bin/env bats
# Wersja i ustawienia Krohnkite przy eksporcie (lib/krohnkite.sh).

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib krohnkite
    cp -R "$PRZYKLADY/krohnkite/dom/." "$HOME/"
    T=$'\t'
}

@test "wersja: z metadata.json w ~/.local/share/kwin/scripts" {
    run krohnkite_wersja
    [ "$status" -eq 0 ]
    [ "$output" = "0.9.8.5" ]
}

@test "wersja: z /usr/share/kwin/scripts, gdy nie ma go u użytkownika" {
    rm -r "$HOME/.local/share/kwin"
    mkdir -p "$MIGRACJA_ROOT/usr/share/kwin/scripts/krohnkite"
    printf '{\n  "KPlugin": { "Id": "krohnkite", "Version" : "0.9.9" }\n}\n' \
        >"$MIGRACJA_ROOT/usr/share/kwin/scripts/krohnkite/metadata.json"
    run krohnkite_wersja
    [ "$status" -eq 0 ]
    [ "$output" = "0.9.9" ]
}

@test "wersja: bez Krohnkite kod 1 i pusto" {
    rm -r "$HOME/.local/share/kwin"
    run krohnkite_wersja
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "ustawienia: klucze z [Script-krohnkite] w zapisie z pliku, bez komentarzy i podsekcji" {
    run krohnkite_ustawienia
    [ "$status" -eq 0 ]
    oczekiwane="enableMonocleLayout${T}false
ignoreClass${T}yakuake,spectacle,Conky
screenGapBottom${T}8
ignoreTitle${T}Okno\\szapisu\\tpliku"
    [ "$output" = "$oczekiwane" ]
}

@test "ustawienia: brak kwinrc albo sekcji to pusto, kod 0" {
    run krohnkite_ustawienia "$HOME/nie-ma"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    printf '[Plugins]\nkrohnkiteEnabled=false\n' >"$BATS_TEST_TMPDIR/kwinrc"
    run krohnkite_ustawienia "$BATS_TEST_TMPDIR/kwinrc"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "wczytanie nic nie wypisuje, funkcje działają pod set -euo pipefail" {
    run bash -c 'set -euo pipefail; source "$1/lib/krohnkite.sh"; echo wczytano
        krohnkite_wersja >/dev/null; krohnkite_ustawienia >/dev/null; echo koniec' _ "$KATALOG_PROJEKTU"
    [ "$status" -eq 0 ]
    [ "$output" = "wczytano
koniec" ]
}
