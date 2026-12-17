#!/usr/bin/env bats
# Testy skryptu bin/migracja: tryb eksport na przykładowym systemie z atrap.

bats_require_minimum_version 1.5.0

load helper

setup() {
    przygotuj_atrapy
    przygotuj_przyklad_uzywania
    export TZ=UTC LC_ALL=C.UTF-8
    EKSPORT="$BATS_TEST_TMPDIR/eksport"
}

@test "eksport: raport w terminalu i ten sam w pliku raport.txt" {
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 0 ]
    [ -f "$EKSPORT/raport.txt" ]
    diff <(printf '%s\n' "$output") "$EKSPORT/raport.txt"
}

@test "eksport: ranking na przykładzie – używane, nieużywane, bez śladów, systemowe" {
    run "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 0 ]
    diff - "$EKSPORT/raport.txt" <<'EOF2'
RAPORT UŻYWANIA PROGRAMÓW
Dane KDE (uruchomienia i otwarte pliki) od 2026-07-25.
Terminal: liczba różnych linii historii fish i bash (przybliżenie).
Wynik (0–2) służy tylko do kolejności: KDE i terminal, każde względem lidera.

== Internet ==
Używane (2):
   1. floorp                     wynik 1.00  KDE 3     terminal 0     ostatnio 2026-08-17
   2. syncthing                  wynik 0.00  KDE 0     terminal 0     ostatnio brak  · na pewno: autostart
Nieużywane (1):
   -  com.brave.Browser [flatpak] KDE 0     terminal 1     ostatnio 2026-08-17

== Grafika ==
Używane (1):
   1. gwenview                   wynik 1.00  KDE 3     terminal 0     ostatnio 2026-08-17

== System ==
Używane (1):
   1. alacritty                  wynik 0.00  KDE 0     terminal 0     ostatnio brak  · na pewno: skrót Meta+Return

== Terminal ==
Używane (1):
   1. git                        wynik 1.00  KDE 0     terminal 2     ostatnio 2026-08-17
Nieużywane (1):
   -  htop                       KDE 0     terminal 1     ostatnio brak

== Bez śladów użycia (2, domyślnie zaznaczone) ==
kcalc, pipewire

== Paczki systemowe, pominięte (1) ==
linux

== Do wglądu ==
Programy z bazy KDE bez pliku .desktop (pominięte):
   /usr/lib/xdg-desktop-portal-kde (1)
Komendy z historii bez programu (np. funkcje fisha):
   mojafunkcja (1)
EOF2
}

@test "eksport: bez katalogu docelowego kończy się podpowiedzią i kodem 2" {
    run "$KATALOG_PROJEKTU/bin/migracja" eksport
    [ "$status" -eq 2 ]
    [[ "$output" == *"Użycie:"* ]]
}

@test "eksport: odmawia pracy jako root" {
    mkdir -p "$BATS_TEST_TMPDIR/udawany-root"
    # shellcheck disable=SC2016 # treść skryptu, $1 i $@ mają się nie rozwijać
    printf '#!/bin/sh\n[ "$1" = -u ] && echo 0 || exec /usr/bin/id "$@"\n' >"$BATS_TEST_TMPDIR/udawany-root/id"
    chmod +x "$BATS_TEST_TMPDIR/udawany-root/id"
    PATH="$BATS_TEST_TMPDIR/udawany-root:$PATH" run "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"root"* ]]
    [ ! -e "$EKSPORT" ]
}
