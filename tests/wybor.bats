#!/usr/bin/env bats
# Testy lib/wybor.sh: pozycje list wyboru z rankingu, okna whiptail (atrapa),
# wybór z pliku odpowiedzi i doinstalowanie libnewt, gdy whiptail brakuje.

bats_require_minimum_version 1.5.0

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib wybor
    export TZ=UTC LC_ALL=C.UTF-8
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/whiptail"
    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/pacman"
    export ATRAPA_SUDO_KATALOG="$BATS_TEST_TMPDIR/sudo"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG" "$ATRAPA_PACMAN_KATALOG" "$ATRAPA_SUDO_KATALOG"
}

# Spacje na tabulatory; _SP_ to spacja wewnątrz pola.
tab() { sed 's/ /\t/g; s/_SP_/ /g'; }

# Wyjście ranking_licz: posortowane po kategorii (LC_ALL=C), potem malejąco po wyniku.
ranking_przyklad() {
    tab <<'EOF'
systemowa - linux jawna 0.00 0 0 - -
bez_sladow - pipewire jawna 0.00 0 0 - -
bez_sladow - cups jawna 0.00 0 0 1787000000 -
uzywany Internet floorp jawna 1.06 50 3 1787000500 -
nieuzywany Internet com.brave.Browser flatpak 0.05 1 1 1787000100 -
uzywany Internet syncthing jawna 0.00 0 0 - autostart
uzywany Naukowe octave jawna 0.40 4 0 1787000200 -
nieuzywany Narzędzia kcalc jawna 0.00 0 0 - -
uzywany System alacritty jawna 0.00 0 0 - skrót_SP_Meta+Return
uzywany Terminal git jawna 1.00 0 50 1787000900 -
EOF
}

pozycje_przyklad() {
    tab <<'EOF'
Internet floorp 2026-08-17 ON
Internet syncthing brak_SP_·_SP_autostart ON
Internet com.brave.Browser 2026-08-17_SP_[flatpak] OFF
System alacritty brak_SP_·_SP_skrót_SP_Meta+Return ON
Bez_SP_śladów_SP_użycia cups 2026-08-17 ON
EOF
}

@test "wybor_pozycje: kolejność list jak w raporcie, używane przed nieużywanymi, bez śladów na końcu" {
    run wybor_pozycje < <(ranking_przyklad)
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") <(
        tab <<'EOF'
Internet floorp 2026-08-17 ON
Internet syncthing brak_SP_·_SP_autostart ON
Internet com.brave.Browser 2026-08-17_SP_[flatpak] OFF
System alacritty brak_SP_·_SP_skrót_SP_Meta+Return ON
Narzędzia kcalc brak OFF
Terminal git 2026-08-17 ON
Naukowe octave 2026-08-17 ON
Bez_SP_śladów_SP_użycia cups 2026-08-17 ON
Bez_SP_śladów_SP_użycia pipewire brak ON
EOF
    )
}

@test "wybor_pozycje: data w strefie z TZ" {
    run wybor_pozycje < <(
        tab <<'EOF'
uzywany Internet floorp jawna 1.00 5 0 1786924800 -
EOF
    )
    [ "$output" = "$(printf 'Internet\tfloorp\t2026-08-17\tON')" ]
    TZ=America/New_York run wybor_pozycje < <(
        tab <<'EOF'
uzywany Internet floorp jawna 1.00 5 0 1786924800 -
EOF
    )
    [ "$output" = "$(printf 'Internet\tfloorp\t2026-08-16\tON')" ]
}

@test "wybor_pozycje: same systemowe, części pulpitu i puste wejście nie dają żadnej listy" {
    run wybor_pozycje < <(printf 'systemowa\t-\tlinux\tjawna\t0.00\t0\t0\t-\t-\npulpit\t-\tspectacle\tjawna\t0.00\t3\t0\t1787000500\t-\n')
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    run wybor_pozycje </dev/null
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "wybor_whiptail: jedno okno na listę, tytuł z numerem, wybrane id w kolejności list" {
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    printf 'floorp\ncom.brave.Browser\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.1"
    : >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.2"
    printf 'cups\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.3"
    run --separate-stderr wybor_whiptail "$BATS_TEST_TMPDIR/pozycje"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'floorp\ncom.brave.Browser\ncups')" ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 3 ]

    # Pierwsze okno: argumenty po kolei (jeden w linii), bez rozmiaru, który zależy od terminala.
    run cat "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    [ "${lines[0]}" = "--title" ]
    [ "${lines[1]}" = "Internet (1/3)" ]
    [ "${lines[2]}" = "--separate-output" ]
    [ "${lines[3]}" = "--checklist" ]
    [[ "${lines[4]}" == *"Zaznaczone"*"nowy system"* ]]
    [[ "${lines[4]}" == *"Spacja"* ]]
    [[ "${lines[4]}" == *"ostatnie użycie"* ]]
    diff <(printf '%s\n' "${lines[@]:8}") - <<'EOF'
floorp
2026-08-17
ON
syncthing
brak · autostart
ON
com.brave.Browser
2026-08-17 [flatpak]
OFF
EOF
    grep -qx 'Bez śladów użycia (3/3)' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.3"
}

# Atrapa tput w katalogu testu (przed systemowym w PATH): atrapa_tput WIERSZE KOLUMNY,
# bez argumentów – tput kończy się błędem.
atrapa_tput() {
    mkdir -p "$BATS_TEST_TMPDIR/tput"
    if [ "$#" -eq 2 ]; then
        # shellcheck disable=SC2016  # $1 rozwija dopiero atrapa
        printf '#!/bin/sh\ncase "$1" in lines) echo %s ;; cols) echo %s ;; *) exit 1 ;; esac\n' "$1" "$2"
    else
        printf '#!/bin/sh\nexit 1\n'
    fi >"$BATS_TEST_TMPDIR/tput/tput"
    chmod +x "$BATS_TEST_TMPDIR/tput/tput"
    export PATH="$BATS_TEST_TMPDIR/tput:$PATH"
}

# Rozmiar okna z argumentów N-tego wywołania: wysokość szerokość wysokość_listy.
rozmiar() { sed -n '6,8p' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.$1" | paste -sd ' '; }

@test "wybor_whiptail: rozmiar dopasowany do liczby pozycji i terminala, minimum przy małej liście" {
    atrapa_tput 40 120
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    run --separate-stderr wybor_whiptail "$BATS_TEST_TMPDIR/pozycje"
    [ "$status" -eq 0 ]
    # 3 pozycje: 3 + 10 wierszy, ale nie mniej niż 12; szerokość minimum 60.
    [ "$(rozmiar 1)" = "13 60 3" ]
    [ "$(rozmiar 2)" = "12 60 2" ]
}

@test "wybor_whiptail: długa lista przycięta do wysokości terminala" {
    atrapa_tput 30 70
    for i in $(seq 1 50); do
        printf 'Internet\tprogram-o-bardzo-dlugiej-nazwie-%02d\t2026-08-17 [flatpak]\tON\n' "$i"
    done >"$BATS_TEST_TMPDIR/pozycje"
    run --separate-stderr wybor_whiptail "$BATS_TEST_TMPDIR/pozycje"
    [ "$status" -eq 0 ]
    [ "$(rozmiar 1)" = "28 66 18" ]
}

@test "wybor_whiptail: bez działającego tput rozmiar liczony dla 24x80" {
    atrapa_tput
    for i in $(seq 1 50); do printf 'Internet\tp%02d\tbrak\tOFF\n' "$i"; done >"$BATS_TEST_TMPDIR/pozycje"
    run --separate-stderr wybor_whiptail "$BATS_TEST_TMPDIR/pozycje"
    [ "$status" -eq 0 ]
    [ "$(rozmiar 1)" = "22 60 12" ]
}

@test "wybor_whiptail: anulowanie okna kończy się kodem 1 i komunikatem" {
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    printf 'floorp\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.1"
    : >"$ATRAPA_WHIPTAIL_KATALOG/anuluj.2"
    run --separate-stderr wybor_whiptail "$BATS_TEST_TMPDIR/pozycje"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"anulowany"* ]]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 2 ]
}

@test "wybor_z_odpowiedzi: komentarze, puste linie, spacje, duplikaty, kolejność pozycji" {
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    printf '# zapisany wybór\n\n  cups  \nfloorp\n\talacritty\nfloorp\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr wybor_z_odpowiedzi "$BATS_TEST_TMPDIR/pozycje" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'floorp\nalacritty\ncups')" ]
    [ -z "$stderr" ]
}

@test "wybor_z_odpowiedzi: nieznane id to ostrzeżenie (każde raz), bez błędu" {
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    printf 'nieznany\nfloorp\nnieznany\ninny\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr wybor_z_odpowiedzi "$BATS_TEST_TMPDIR/pozycje" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 0 ]
    [ "$output" = "floorp" ]
    [ "$(grep -c 'nieznany' <<<"$stderr")" -eq 1 ]
    [ "$(grep -c 'inny' <<<"$stderr")" -eq 1 ]
}

@test "wybor_z_odpowiedzi: linie od „@” to polecenia dla innych kroków – pomijane bez ostrzeżenia" {
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    printf '@kontynuuj-bez-repo\n  @inne\nfloorp\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr wybor_z_odpowiedzi "$BATS_TEST_TMPDIR/pozycje" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 0 ]
    [ "$output" = "floorp" ]
    [ -z "$stderr" ]
}

@test "wybor_z_odpowiedzi: brak pliku odpowiedzi to kod 1 z komunikatem" {
    pozycje_przyklad >"$BATS_TEST_TMPDIR/pozycje"
    run --separate-stderr wybor_z_odpowiedzi "$BATS_TEST_TMPDIR/pozycje" "$BATS_TEST_TMPDIR/nie-ma"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"nie-ma"* ]]
}

# Katalog z samymi atrapami pacman i sudo oraz bash: w tym PATH nie ma whiptail.
przygotuj_path_bez_whiptail() {
    BEZ="$BATS_TEST_TMPDIR/bez-whiptail"
    mkdir -p "$BEZ"
    ln -s "$BATS_TEST_DIRNAME/atrapy/pacman" "$BATS_TEST_DIRNAME/atrapy/sudo" "$(command -v bash)" "$BEZ/"
}

@test "wybor_wymagaj_whiptail: gdy whiptail jest, nic nie robi" {
    run --separate-stderr wybor_wymagaj_whiptail
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ -z "$stderr" ]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
}

@test "wybor_wymagaj_whiptail: brak whiptail – sudo pacman -S --needed libnewt, dalej brak to kod 1" {
    przygotuj_path_bez_whiptail
    PATH="$BEZ" run wybor_wymagaj_whiptail
    [ "$status" -eq 1 ]
    [[ "$output" == *"libnewt"* ]]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = "pacman -S --needed libnewt" ]
    [ "$(cat "$ATRAPA_PACMAN_KATALOG/wywolania")" = "-S --needed libnewt" ]
}

@test "wybor_wymagaj_whiptail: brak whiptail, po instalacji libnewt jest – kod 0" {
    przygotuj_path_bez_whiptail
    # Pacman testu: woła atrapę, a potem „instaluje” whiptail w tym samym katalogu.
    rm "$BEZ/pacman"
    cat >"$BEZ/pacman" <<EOF
#!$(command -v bash)
"$BATS_TEST_DIRNAME/atrapy/pacman" "\$@"
printf '#!/bin/sh\n' >"$BEZ/whiptail"
$(command -v chmod) +x "$BEZ/whiptail"
EOF
    chmod +x "$BEZ/pacman"
    PATH="$BEZ" run wybor_wymagaj_whiptail
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_PACMAN_KATALOG/wywolania")" = "-S --needed libnewt" ]
}

@test "atrapa sudo: odmawia wszystkiego poza pacmanem" {
    run sudo rm -rf /nie-istnieje
    [ "$status" -eq 1 ]
    [[ "$output" == *"odmawiam"* ]]
}
