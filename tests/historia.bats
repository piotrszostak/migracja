#!/usr/bin/env bats
# Testy lib/historia.sh: słowo-program z linii historii fish/bash, zliczanie, rozpoznanie.

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib historia
    HIST="$PRZYKLADY/historia"
}

@test "pierwsze_slowo: zwykła komenda" {
    run historia_pierwsze_slowo "git status"
    [ "$status" -eq 0 ]
    [ "$output" = "git" ]
}

# Pomocnik: sprawdza, że dla LINII słowem jest OCZEKIWANE.
slowo_to() {
    run historia_pierwsze_slowo "$1"
    [ "$status" -eq 0 ] || {
        echo "status=$status dla: $1"
        return 1
    }
    [ "$output" = "$2" ] || {
        echo "dla '$1' jest '$output', oczekiwano '$2'"
        return 1
    }
}

@test "pierwsze_slowo: pomija sudo, doas, time, nohup, exec, command" {
    slowo_to "sudo pacman -Syu" pacman
    slowo_to "doas pacman -Syu" pacman
    slowo_to "time make" make
    slowo_to "nohup floorp" floorp
    slowo_to "exec fish" fish
    slowo_to "command ls -la" ls
}

@test "pierwsze_slowo: kilka przedrostków naraz" {
    slowo_to "sudo nice -n 5 time make -j8" make
    slowo_to "nohup sudo env A=1 pacman -Qi" pacman
}

@test "pierwsze_slowo: env z przypisaniami i opcjami" {
    slowo_to "env X=1 floorp" floorp
    slowo_to "env -i X=1 Y=2 floorp --new" floorp
    slowo_to "env -u DISPLAY floorp" floorp
}

@test "pierwsze_slowo: nice z opcją -n N" {
    slowo_to "nice -n 10 make" make
    slowo_to "nice make" make
}

@test "pierwsze_slowo: zwykłe przypisania na początku" {
    slowo_to "LANG=C ls" ls
    slowo_to "A=1 B=2 sudo pacman -S vim" pacman
}

@test "pierwsze_slowo: flatpak run daje flatpak:identyfikator" {
    slowo_to "flatpak run com.brave.Browser" flatpak:com.brave.Browser
    slowo_to "flatpak run --branch=stable --command=sh org.gimp.GIMP plik.png" flatpak:org.gimp.GIMP
    slowo_to "flatpak update" flatpak
}

@test "pierwsze_slowo: ścieżka zostaje bez zmian" {
    slowo_to "/usr/bin/git log" /usr/bin/git
    slowo_to "./x --opcja" ./x
}

@test "pierwsze_slowo: pusta linia albo sam przedrostek dają kod 1" {
    run historia_pierwsze_slowo ""
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    run historia_pierwsze_slowo "   "
    [ "$status" -eq 1 ]
    run historia_pierwsze_slowo "sudo"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    run historia_pierwsze_slowo "env X=1"
    [ "$status" -eq 1 ]
    run historia_pierwsze_slowo "flatpak run"
    [ "$status" -eq 1 ]
}

@test "fish: jedna linia wyniku na wpis, słowo i when" {
    run historia_fish "$HIST/fish_history"
    [ "$status" -eq 0 ]
    oczekiwane=$(printf '%s\t%s\n' \
        pacman 1700000100 \
        flatpak:com.brave.Browser 1700000200 \
        floorp 1700000300 \
        make 1700000400 \
        mojafunkcja 1700000500 \
        git 1700000600 \
        git 1700000700 \
        for 1700000800 \
        echo 1700000900)
    [ "$output" = "$oczekiwane" ]
}

@test "fish: escapowanie \\\\ i \\n – liczy się pierwsza linia komendy" {
    plik="$BATS_TEST_TMPDIR/fish_history"
    # Wpis 1: zapis \\n to ukośnik + n w jednej linii; wpis 2: zapis \n kończy pierwszą linię.
    printf '%s\n' \
        '- cmd: ab\\ncd x' '  when: 5' \
        '- cmd: vim\nls' '  when: 6' >"$plik"
    run historia_fish "$plik"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\t5\nvim\t6' 'ab\ncd')" ]
}

@test "fish: brak pliku – pusto, kod 0" {
    run historia_fish "$BATS_TEST_TMPDIR/nie_ma"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "bash: duplikaty usunięte, znaczniki czasu i puste linie pominięte" {
    run historia_bash "$HIST/.bash_history"
    [ "$status" -eq 0 ]
    oczekiwane=$(printf '%s\t-\n' git ls pacman)
    [ "$output" = "$oczekiwane" ]
}

@test "bash: brak pliku – pusto, kod 0" {
    run historia_bash "$BATS_TEST_TMPDIR/nie_ma"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "zlicz: fish + bash razem, liczba linii i najnowszy when, sortowanie po słowie" {
    run bash -c 'source "$1"; { historia_fish "$2/fish_history"; historia_bash "$2/.bash_history"; } | historia_zlicz' \
        _ "$KATALOG_PROJEKTU/lib/historia.sh" "$HIST"
    [ "$status" -eq 0 ]
    oczekiwane=$(printf '%s\t%s\t%s\n' \
        echo 1 1700000900 \
        flatpak:com.brave.Browser 1 1700000200 \
        floorp 1 1700000300 \
        for 1 1700000800 \
        git 3 1700000700 \
        ls 1 - \
        make 1 1700000400 \
        mojafunkcja 1 1700000500 \
        pacman 2 1700000100)
    [ "$output" = "$oczekiwane" ]
}

@test "zlicz: najnowszy when porównany liczbowo, nie tekstowo" {
    run historia_zlicz < <(printf 'vim\t999\nvim\t-\nvim\t1000\n')
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'vim\t3\t1000')" ]
}

@test "zlicz: puste wejście – pusto, kod 0" {
    run historia_zlicz </dev/null
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

# Pomocnik: katalog z atrapą programu "floorp" i niewykonywalnym plikiem, dodany do PATH.
atrapa_programow() {
    BIN="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$BIN"
    printf '#!/bin/sh\n' >"$BIN/floorp"
    chmod +x "$BIN/floorp"
    printf 'tekst\n' >"$BIN/niewykonywalny"
    export PATH="$BIN:$PATH"
}

@test "rozpoznaj: program z PATH daje jego ścieżkę" {
    atrapa_programow
    run historia_rozpoznaj floorp
    [ "$status" -eq 0 ]
    [ "$output" = "$BIN/floorp" ]
}

@test "rozpoznaj: ścieżka do pliku wykonywalnego zostaje" {
    atrapa_programow
    run historia_rozpoznaj "$BIN/floorp"
    [ "$status" -eq 0 ]
    [ "$output" = "$BIN/floorp" ]
}

@test "rozpoznaj: flatpak:ID wraca bez zmian" {
    run historia_rozpoznaj flatpak:com.brave.Browser
    [ "$status" -eq 0 ]
    [ "$output" = "flatpak:com.brave.Browser" ]
}

@test "rozpoznaj: funkcja fisha, funkcja basha, wbudowana, plik niewykonywalny – nieznane" {
    atrapa_programow
    mojafunkcja() { :; }
    for slowo in mojafunkcja_fisha mojafunkcja cd niewykonywalny; do
        run historia_rozpoznaj "$slowo"
        [ "$status" -eq 0 ] || {
            echo "status=$status dla $slowo"
            return 1
        }
        [ "$output" = "nieznane" ] || {
            echo "dla $slowo jest '$output'"
            return 1
        }
    done
}

@test "działa pod set -euo pipefail, a wczytanie niczego nie wypisuje" {
    run bash -c '
        set -euo pipefail
        source "$1"
        historia_pierwsze_slowo "sudo pacman -Syu"
        historia_fish "$2/fish_history" | historia_zlicz | head -1
        historia_bash "$2/nie_ma"
        historia_rozpoznaj flatpak:org.gimp.GIMP
        historia_rozpoznaj nie_ma_takiego_programu
        echo koniec' _ "$KATALOG_PROJEKTU/lib/historia.sh" "$HIST"
    [ "$status" -eq 0 ]
    oczekiwane=$(printf '%s\n' pacman "$(printf 'echo\t1\t1700000900')" flatpak:org.gimp.GIMP nieznane koniec)
    [ "$output" = "$oczekiwane" ]
    run bash -c 'set -euo pipefail; source "$1"' _ "$KATALOG_PROJEKTU/lib/historia.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}
