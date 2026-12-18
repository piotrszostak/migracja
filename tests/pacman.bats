#!/usr/bin/env bats
# Testy lib/pacman.sh: repozytoria z pacman.conf, repo paczek z `pacman -Sl`, właściciele plików.

bats_require_minimum_version 1.5.0
load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib pacman
    PRZYKLADY_PACMAN="$PRZYKLADY/pacman"
    # Atrapa pacmana czyta przygotowane wyjścia i zapisuje wywołania w kopii katalogu.
    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/atrapa-pacman"
    cp -R "$PRZYKLADY_PACMAN/atrapa" "$ATRAPA_PACMAN_KATALOG"
}

@test "pacman_repozytoria: włączone repo w kolejności z pliku, bez [options] i zakomentowanych" {
    run pacman_repozytoria "$PRZYKLADY_PACMAN/pacman-endeavouros.conf"
    [ "$status" -eq 0 ]
    [ "$output" = "endeavouros
core
extra
moje" ]
}

@test "pacman_repozytoria: bez argumentu czyta \${MIGRACJA_ROOT}/etc/pacman.conf" {
    mkdir -p "$MIGRACJA_ROOT/etc"
    cp "$PRZYKLADY_PACMAN/pacman-cachyos.conf" "$MIGRACJA_ROOT/etc/pacman.conf"
    run pacman_repozytoria
    [ "$status" -eq 0 ]
    [ "$output" = "cachyos-v3
cachyos
core
extra
multilib
chaotic-aur" ]
}

@test "pacman_repozytoria: brak pliku kończy się błędem" {
    run pacman_repozytoria "$BATS_TEST_TMPDIR/nie-ma.conf"
    [ "$status" -ne 0 ]
}

@test "pacman_repozytoria_dodatkowe: EndeavourOS – tylko własne repo z adresem Server, bez komentarza w linii" {
    run pacman_repozytoria_dodatkowe "$PRZYKLADY_PACMAN/pacman-endeavouros.conf"
    [ "$status" -eq 0 ]
    # shellcheck disable=SC2016 # $repo i $arch to dosłowny tekst z pacman.conf
    [ "$output" = 'moje	https://repo.example.org/$repo/$arch' ]
}

@test "pacman_repozytoria_dodatkowe: CachyOS – pomija cachyos*, repo z samym Include podaje ścieżkę" {
    run pacman_repozytoria_dodatkowe "$PRZYKLADY_PACMAN/pacman-cachyos.conf"
    [ "$status" -eq 0 ]
    [ "$output" = 'chaotic-aur	/etc/pacman.d/chaotic-mirrorlist' ]
}

@test "pacman_repozytoria_dodatkowe: brak pliku kończy się błędem" {
    run pacman_repozytoria_dodatkowe "$BATS_TEST_TMPDIR/nie-ma.conf"
    [ "$status" -ne 0 ]
}

@test "pacman_repo_paczek: wszystkie repo paczki w kolejności z pacman.conf, posortowane po nazwie" {
    run pacman_repo_paczek "$PRZYKLADY_PACMAN/pacman-cachyos.conf" <"$PRZYKLADY_PACMAN/atrapa/Sl"
    [ "$status" -eq 0 ]
    [ "$output" = "bash	cachyos-v3,core
coreutils	core
firefox	extra
floorp	cachyos-v3,extra
floorp-bin	chaotic-aur
lib32-glibc	multilib
paru	cachyos
steam	multilib" ]
}

@test "pacman_repo_paczek: z listą paczek wypisuje tylko je (puste linie i spacje pomijane)" {
    printf 'floorp\n\n  steam  \nnie-ma-takiej\n' >"$BATS_TEST_TMPDIR/lista"
    run pacman_repo_paczek "$PRZYKLADY_PACMAN/pacman-cachyos.conf" "$BATS_TEST_TMPDIR/lista" \
        <"$PRZYKLADY_PACMAN/atrapa/Sl"
    [ "$status" -eq 0 ]
    [ "$output" = "floorp	cachyos-v3,extra
steam	multilib" ]
}

@test "pacman_repo_paczek: repo spoza pacman.conf na końcu, w kolejności z wejścia" {
    printf 'bash\nfloorp\n' >"$BATS_TEST_TMPDIR/lista"
    # W pacman-endeavouros.conf nie ma cachyos-v3 ani multilib.
    run pacman_repo_paczek "$PRZYKLADY_PACMAN/pacman-endeavouros.conf" "$BATS_TEST_TMPDIR/lista" \
        <"$PRZYKLADY_PACMAN/atrapa/Sl"
    [ "$status" -eq 0 ]
    [ "$output" = "bash	core,cachyos-v3
floorp	extra,cachyos-v3" ]
}

@test "pacman_repo_paczek: brak pliku listy kończy się błędem" {
    run pacman_repo_paczek "$PRZYKLADY_PACMAN/pacman-cachyos.conf" "$BATS_TEST_TMPDIR/nie-ma" \
        <"$PRZYKLADY_PACMAN/atrapa/Sl"
    [ "$status" -ne 0 ]
}

@test "pacman_repo_paczek: brak pacman.conf kończy się błędem" {
    run pacman_repo_paczek "$BATS_TEST_TMPDIR/nie-ma.conf" <"$PRZYKLADY_PACMAN/atrapa/Sl"
    [ "$status" -ne 0 ]
}

@test "atrapa pacman: -Sl wypisuje przygotowane wyjście i zapisuje wywołanie" {
    run pacman -Sl
    [ "$status" -eq 0 ]
    [ "$output" = "$(cat "$PRZYKLADY_PACMAN/atrapa/Sl")" ]
    [ "$(cat "$ATRAPA_PACMAN_KATALOG/wywolania")" = "-Sl" ]
}

@test "atrapa pacman: odmawia każdej innej operacji z kodem 1" {
    local argumenty
    for argumenty in "-S floorp" "-Sy" "-Syu floorp" "-R bash" "-U plik.pkg.tar.zst" "-Qi bash" "-Sl extra"; do
        # shellcheck disable=SC2086
        run pacman $argumenty
        [ "$status" -eq 1 ]
        [[ "$output" == *"atrapa pacman: odmawiam"* ]]
    done
}

@test "atrapa pacman: bez ATRAPA_PACMAN_KATALOG odmawia z kodem 1" {
    unset ATRAPA_PACMAN_KATALOG
    run pacman -Sl
    [ "$status" -eq 1 ]
}

@test "pacman_repo_paczek: działa na wyjściu atrapy pacman -Sl" {
    printf 'floorp\n' >"$BATS_TEST_TMPDIR/lista"
    run bash -c 'source "$1"; pacman -Sl | pacman_repo_paczek "$2" "$3"' _ \
        "$KATALOG_PROJEKTU/lib/pacman.sh" "$PRZYKLADY_PACMAN/pacman-cachyos.conf" "$BATS_TEST_TMPDIR/lista"
    [ "$status" -eq 0 ]
    [ "$output" = "floorp	cachyos-v3,extra" ]
}

@test "atrapa pacman: -Qo w formacie prawdziwego pacmana (stdout/stderr, kod = liczba braków)" {
    run --separate-stderr pacman -Qo /usr/bin/ls /nie/ma /etc/hostname
    [ "$status" -eq 2 ]
    [ "$output" = "/usr/bin/ls is owned by coreutils 9.12-3" ]
    [ "$stderr" = "error: No package owns /nie/ma
error: No package owns /etc/hostname" ]
}

@test "pacman_wlasciciele: jedno zbiorcze -Qo, wynik w kolejności wejścia, brak właściciela to -" {
    run pacman_wlasciciele <<'WEJSCIE'
/usr/share/applications/steam.desktop
/etc/hostname
/usr/bin/ls

/usr/share/applications/floorp.desktop
WEJSCIE
    [ "$status" -eq 0 ]
    [ "$output" = "/usr/share/applications/steam.desktop	steam
/etc/hostname	-
/usr/bin/ls	coreutils
/usr/share/applications/floorp.desktop	floorp" ]
    [ "$(cat "$ATRAPA_PACMAN_KATALOG/wywolania")" = "-Qo -- /usr/share/applications/steam.desktop /etc/hostname /usr/bin/ls /usr/share/applications/floorp.desktop" ]
}

@test "pacman_wlasciciele: puste wejście – brak wyjścia i brak wywołania pacmana" {
    run pacman_wlasciciele </dev/null
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    [ ! -e "$ATRAPA_PACMAN_KATALOG/wywolania" ]
}

@test "funkcje działają pod set -euo pipefail (także gdy pacman -Qo kończy się kodem ≠ 0)" {
    run bash -c 'set -euo pipefail
        source "$1"
        pacman_repozytoria "$2" | paste -sd " "
        pacman_repozytoria_dodatkowe "$2"
        pacman -Sl | pacman_repo_paczek "$2" | wc -l
        printf "/etc/hostname\n" | pacman_wlasciciele
        echo koniec' _ "$KATALOG_PROJEKTU/lib/pacman.sh" "$PRZYKLADY_PACMAN/pacman-cachyos.conf"
    [ "$status" -eq 0 ]
    [ "$output" = "cachyos-v3 cachyos core extra multilib chaotic-aur
chaotic-aur	/etc/pacman.d/chaotic-mirrorlist
8
/etc/hostname	-
koniec" ]
}

@test "wczytanie lib/pacman.sh nic nie wypisuje i nie woła pacmana" {
    run bash -c 'set -euo pipefail; source "$1"' _ "$KATALOG_PROJEKTU/lib/pacman.sh"
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    [ ! -e "$ATRAPA_PACMAN_KATALOG/wywolania" ]
}
