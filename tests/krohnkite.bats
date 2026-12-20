#!/usr/bin/env bats
# Wersja i ustawienia Krohnkite przy eksporcie (lib/krohnkite.sh).

bats_require_minimum_version 1.5.0

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib krohnkite
    cp -R "$PRZYKLADY/krohnkite/dom/." "$HOME/"
    T=$'\t'
    # Atrapy kwriteconfig6, busctl i gdbus zapisują wywołania w $KDE/wywolania.
    KDE="$BATS_TEST_TMPDIR/kde"
    mkdir -p "$KDE"
    export ATRAPA_KDE_KATALOG="$KDE"
    EKSPORT="$BATS_TEST_TMPDIR/eksport"
    cp -R "$PRZYKLADY/krohnkite/eksport" "$EKSPORT"
}

# Liczba linii wywołań atrapy o danej nazwie (0, gdy nic nie wołano).
ile_wywolan() {
    [ -f "$KDE/wywolania" ] || {
        echo 0
        return
    }
    grep -c "^$1 " "$KDE/wywolania" || [ "$?" -eq 1 ]
}

@test "gotowy: zainstalowany i włączony to kod 0, nic nie wypisuje" {
    run krohnkite_gotowy
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "gotowy: brak katalogu skryptu to kod 1" {
    rm -r "$HOME/.local/share/kwin"
    run krohnkite_gotowy
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "gotowy: skrypt w /usr/share/kwin/scripts też się liczy" {
    rm -r "$HOME/.local/share/kwin"
    mkdir -p "$MIGRACJA_ROOT/usr/share/kwin/scripts/krohnkite"
    run krohnkite_gotowy
    [ "$status" -eq 0 ]
}

@test "gotowy: krohnkiteEnabled=false to kod 1" {
    sed -i 's/krohnkiteEnabled=true/krohnkiteEnabled=false/' "$HOME/.config/kwinrc"
    run krohnkite_gotowy
    [ "$status" -eq 1 ]
}

@test "gotowy: krohnkiteEnabled poza sekcją [Plugins] się nie liczy" {
    printf '[Plugins]\nfoo=1\n\n[Inne]\nkrohnkiteEnabled=true\n' >"$HOME/.config/kwinrc"
    run krohnkite_gotowy
    [ "$status" -eq 1 ]
}

@test "gotowy: brak kwinrc to kod 1; własna ścieżka kwinrc" {
    rm "$HOME/.config/kwinrc"
    run krohnkite_gotowy
    [ "$status" -eq 1 ]
    printf '[Plugins]\nkrohnkiteEnabled=true\n' >"$BATS_TEST_TMPDIR/inny"
    run krohnkite_gotowy "$BATS_TEST_TMPDIR/inny"
    [ "$status" -eq 0 ]
}

@test "import: eksport bez ustawień to pusto, kod 0, bez wywołań" {
    printf '# klucz\twartosc\n' >"$EKSPORT/krohnkite.tsv"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(ile_wywolan kwriteconfig6)" -eq 0 ]
}

@test "import: niegotowy daje komunikat, wersję i wszystkie ustawienia odescapowane, niczego nie zapisuje" {
    rm -r "$HOME/.local/share/kwin"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"== Krohnkite =="* ]]
    [[ "$output" == *"zainstaluj i włącz Krohnkite, potem uruchom import ponownie"* ]]
    [[ "$output" == *"0.9.8.5"* ]]
    [[ "$output" == *"  screenGapBottom = 10"* ]]
    [[ "$output" == *"  ignoreCaption = A B"* ]]
    [[ "$output" == *"  ignoreTitle = Okno zapisu${T}pliku"* ]]
    [[ "$output" == *"  starySkrypt = 1"* ]]
    [ "$(ile_wywolan kwriteconfig6)" -eq 0 ]
    [ "$(ile_wywolan busctl)" -eq 0 ]
    [ ! -e "$HOME/.config/kwinrc.bak-$(date +%F)" ]
}

@test "import: niegotowy także przy wyłączonym skrypcie" {
    sed -i 's/krohnkiteEnabled=true/krohnkiteEnabled=false/' "$HOME/.config/kwinrc"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"zainstaluj i włącz Krohnkite"* ]]
    [ "$(ile_wywolan kwriteconfig6)" -eq 0 ]
}

@test "import: pomija to, co już ustawione, wypisuje nieznane i do ustawienia" {
    run krohnkite_import "$EKSPORT" --na-sucho
    [ "$status" -eq 0 ]
    [[ "$output" == *"Już ustawione (3)"* ]]
    [[ "$output" == *"  enableMonocleLayout = false"* ]]
    [[ "$output" == *"  ignoreClass = yakuake,spectacle,Conky"* ]]
    [[ "$output" == *"Nieznane w tej wersji"* ]]
    [[ "$output" == *"  starySkrypt = 1"* ]]
    [[ "$output" == *"Zostałyby ustawione (3)"* ]]
    [[ "$output" == *"  screenGapBottom: 8 -> 10"* ]]
    [[ "$output" == *"  screenGapTop: brak -> 4"* ]]
}

@test "import: puste grupy są pomijane" {
    printf 'enableMonocleLayout\tfalse\n' >"$EKSPORT/krohnkite.tsv"
    run krohnkite_import "$EKSPORT" --na-sucho
    [ "$status" -eq 0 ]
    [[ "$output" == *"Już ustawione (1)"* ]]
    [[ "$output" != *"Nieznane"* ]]
    [[ "$output" != *"Zostałyby"* ]]
}

@test "import: wersja taka sama to jedna wersja, różna to obie" {
    run krohnkite_import "$EKSPORT" --na-sucho
    [[ "$output" == *"Wersja: 0.9.8.5"* ]]
    [[ "$output" != *"stara"* ]]
    printf '0.9.7\n' >"$EKSPORT/krohnkite-wersja"
    run krohnkite_import "$EKSPORT" --na-sucho
    [[ "$output" == *"0.9.7"* ]]
    [[ "$output" == *"0.9.8.5"* ]]
}

@test "import: --na-sucho niczego nie zapisuje i nie woła atrap" {
    run krohnkite_import "$EKSPORT" --na-sucho
    [ "$status" -eq 0 ]
    [ ! -e "$KDE/wywolania" ]
    [ ! -e "$HOME/.config/kwinrc.bak-$(date +%F)" ]
}

@test "import: zapis robi kopię kwinrc z datą" {
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    kopia="$HOME/.config/kwinrc.bak-$(date +%F)"
    [ -f "$kopia" ]
    cmp "$kopia" "$PRZYKLADY/krohnkite/dom/.config/kwinrc"
}

@test "import: istniejącej kopii nie nadpisuje" {
    kopia="$HOME/.config/kwinrc.bak-$(date +%F)"
    echo stara >"$kopia"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(cat "$kopia")" = "stara" ]
}

@test "import: kwriteconfig6 dostaje odescapowaną wartość" {
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(ile_wywolan kwriteconfig6)" -eq 3 ]
    grep -qxF "kwriteconfig6 --file $HOME/.config/kwinrc --group Script-krohnkite --key screenGapBottom 10" "$KDE/wywolania"
    grep -qxF "kwriteconfig6 --file $HOME/.config/kwinrc --group Script-krohnkite --key ignoreCaption A B" "$KDE/wywolania"
    [[ "$output" == *"Ustawiono 3"* ]]
}

@test "import: wartość z escapowanym tabulatorem i ukośnikiem trafia odescapowana" {
    printf 'ignoreTitle\ta\\\\b\\tc\n' >"$EKSPORT/krohnkite.tsv"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qxF "kwriteconfig6 --file $HOME/.config/kwinrc --group Script-krohnkite --key ignoreTitle a\\b${T}c" "$KDE/wywolania"
}

@test "import: nic do ustawienia to brak zapisu, kopii i przeładowania" {
    printf 'enableMonocleLayout\tfalse\nstarySkrypt\t1\n' >"$EKSPORT/krohnkite.tsv"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ ! -e "$KDE/wywolania" ]
    [ ! -e "$HOME/.config/kwinrc.bak-$(date +%F)" ]
}

@test "import: busctl działa, więc gdbus nie jest wołany" {
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qxF "busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure" "$KDE/wywolania"
    [ "$(ile_wywolan gdbus)" -eq 0 ]
    [[ "$output" != *"nie został przeładowany"* ]]
}

@test "import: busctl pada, więc gdbus przeładowuje KWin" {
    touch "$KDE/busctl-blad"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qxF "gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure" "$KDE/wywolania"
    [[ "$output" != *"nie został przeładowany"* ]]
}

@test "import: oba przeładowania padają to komunikat o następnym logowaniu, kod 0" {
    touch "$KDE/busctl-blad" "$KDE/gdbus-blad"
    run krohnkite_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"KWin nie został przeładowany (brak sesji Plasmy?): ustawienia wczyta następne logowanie."* ]]
}

@test "import: błąd kwriteconfig6 to kod różny od zera i komunikat na stderr, bez przeładowania" {
    touch "$KDE/kwriteconfig6-blad"
    run --separate-stderr krohnkite_import "$EKSPORT"
    [ "$status" -ne 0 ]
    [[ "$stderr" == *"kwriteconfig6"* ]]
    [ "$(ile_wywolan busctl)" -eq 0 ]
}

@test "atrapy: bez ATRAPA_KDE_KATALOG odmawiają" {
    unset ATRAPA_KDE_KATALOG
    run kwriteconfig6 --key x y
    [ "$status" -eq 1 ]
    run busctl --user call
    [ "$status" -eq 1 ]
    run gdbus call
    [ "$status" -eq 1 ]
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
        krohnkite_wersja >/dev/null; krohnkite_ustawienia >/dev/null; krohnkite_gotowy || true; echo koniec' _ "$KATALOG_PROJEKTU"
    [ "$status" -eq 0 ]
    [ "$output" = "wczytano
koniec" ]
}
