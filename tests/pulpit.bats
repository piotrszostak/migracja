#!/usr/bin/env bats
# Pulpit nowego systemu przy imporcie (lib/pulpit.sh, pkt 18 planu) i używane części Plasmy.

load helper
bats_require_minimum_version 1.5.0

setup() {
    przygotuj_atrapy
    wczytaj_lib pulpit
    T=$'\t'
    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/pacman"
    mkdir -p "$ATRAPA_PACMAN_KATALOG"
    printf 'bash 5.2-1\n' >"$ATRAPA_PACMAN_KATALOG/Q"
    SESJE="$MIGRACJA_ROOT/usr/share/wayland-sessions"
    EKSPORT="$BATS_TEST_TMPDIR/eksport"
    mkdir -p "$EKSPORT"
}

# sesja PLIK NAZWA [KATALOG] – plik sesji logowania z Name=
sesja() {
    local katalog="${3:-$SESJE}"
    mkdir -p "$katalog"
    printf '[Desktop Entry]\nName=%s\nName[pl]=Po polsku\nExec=%s\n' "$2" "${1%.desktop}" >"$katalog/$1"
}

# --- pulpit_uzywane: części Plasmy z rankingu do pulpit.tsv ---

@test "uzywane: tylko części pulpitu ze śladami użycia albo powodem, z ostatnim użyciem" {
    run pulpit_uzywane <<<"uzywany${T}Grafika${T}gwenview${T}jawna${T}1.00${T}5${T}0${T}1700000000${T}-
pulpit${T}-${T}spectacle${T}jawna${T}0.00${T}4${T}0${T}1765000000${T}-
pulpit${T}-${T}plasma-desktop${T}jawna${T}0.00${T}0${T}0${T}-${T}-
pulpit${T}-${T}plasma-systemmonitor${T}jawna${T}0.00${T}0${T}3${T}-${T}-
pulpit${T}-${T}krunner${T}zaleznosc${T}0.00${T}0${T}0${T}-${T}skrót Meta+Space"
    [ "$status" -eq 0 ]
    [ "$output" = "spectacle${T}1765000000
plasma-systemmonitor${T}-
krunner${T}-" ]
}

@test "uzywane: bez części pulpitu pusto, kod 0" {
    run pulpit_uzywane <<<"uzywany${T}Grafika${T}gwenview${T}jawna${T}1.00${T}5${T}0${T}1700000000${T}-"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

# --- pulpit_rozpoznaj ---

@test "rozpoznaj: zainstalowany plasma-desktop to Plasma" {
    printf 'plasma-desktop 6.2-1\n' >>"$ATRAPA_PACMAN_KATALOG/Q"
    sesja plasma.desktop "Plasma (Wayland)"
    run pulpit_rozpoznaj
    [ "$status" -eq 0 ]
    [ "$output" = "plasma" ]
}

@test "rozpoznaj: bez Plasmy sesje logowania Wayland i X11 to inny pulpit, nazwy z Name=" {
    sesja niri.desktop Niri
    sesja sway.desktop Sway
    sesja i3.desktop i3 "$MIGRACJA_ROOT/usr/share/xsessions"
    run pulpit_rozpoznaj
    [ "$status" -eq 0 ]
    [ "$output" = "inny${T}i3, Niri, Sway" ]
}

@test "rozpoznaj: ta sama nazwa w Wayland i X11 tylko raz" {
    sesja gnome.desktop GNOME
    sesja gnome.desktop GNOME "$MIGRACJA_ROOT/usr/share/xsessions"
    run pulpit_rozpoznaj
    [ "$output" = "inny${T}GNOME" ]
}

@test "rozpoznaj: bez Plasmy i bez sesji – brak" {
    run pulpit_rozpoznaj
    [ "$status" -eq 0 ]
    [ "$output" = "brak" ]
}

# --- pulpit_sprawdz: komunikat na starcie importu ---

@test "sprawdz: Plasma – komunikat, kod 0, bez okna" {
    run --separate-stderr pulpit_sprawdz plasma -
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [[ "$stderr" == *"KDE Plasma"* ]]
}

@test "sprawdz: inny pulpit – nazwa, Krohnkite pominięty i ściąga skrótów, kod 0" {
    run --separate-stderr pulpit_sprawdz inny Niri
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"Niri"* ]]
    [[ "$stderr" == *"Krohnkite"*"pominięty"* ]]
    [[ "$stderr" == *"ściąg"* ]]
}

@test "sprawdz: brak pulpitu – okno z poleceniem, Kontynuuj daje kod 0" {
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/atrapa-whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    run pulpit_sprawdz brak -
    [ "$status" -eq 0 ]
    grep -qx -- '--yesno' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -q 'najpierw zainstaluj pulpit albo menedżer okien' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qx 'Kontynuuj' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
}

@test "sprawdz: brak pulpitu – Przerwij daje kod 1 z poleceniem" {
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/atrapa-whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr pulpit_sprawdz brak -
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"najpierw zainstaluj pulpit albo menedżer okien"* ]]
}

@test "sprawdz: brak pulpitu z plikiem odpowiedzi – @kontynuuj-bez-pulpitu daje kod 0 bez okna" {
    printf '@kontynuuj-bez-pulpitu\n' >"$BATS_TEST_TMPDIR/odp"
    run pulpit_sprawdz brak - "$BATS_TEST_TMPDIR/odp"
    [ "$status" -eq 0 ]
}

@test "sprawdz: brak pulpitu z plikiem odpowiedzi bez zgody – kod 1 z podpowiedzią" {
    printf 'floorp\n' >"$BATS_TEST_TMPDIR/odp"
    run --separate-stderr pulpit_sprawdz brak - "$BATS_TEST_TMPDIR/odp"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"@kontynuuj-bez-pulpitu"* ]]
}

@test "sprawdz: brak pulpitu bez whiptail – ostrzeżenie i kod 0" {
    export IMPORT_WHIPTAIL=nie-ma-takiej-komendy
    run --separate-stderr pulpit_sprawdz brak -
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"najpierw zainstaluj pulpit albo menedżer okien"* ]]
}

# --- pulpit_przypomnienie: części Plasmy na innym pulpicie ---

@test "przypomnienie: części Plasmy z datą ostatniego użycia i nazwą nowego pulpitu" {
    printf '# id\tostatnie\nspectacle\t1765000000\nplasma-systemmonitor\t-\n' >"$EKSPORT/pulpit.tsv"
    run pulpit_przypomnienie "$EKSPORT" Niri
    [ "$status" -eq 0 ]
    [[ "$output" == *"Niri"* ]]
    grep -qx '  spectacle (ostatnio 2025-12-06)' <<<"$output"
    grep -qx '  plasma-systemmonitor (ostatnio brak)' <<<"$output"
}

@test "przypomnienie: bez pliku albo bez wpisów pusto, kod 0" {
    run pulpit_przypomnienie "$EKSPORT" Niri
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    printf '# id\tostatnie\n' >"$EKSPORT/pulpit.tsv"
    run pulpit_przypomnienie "$EKSPORT" Niri
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

# --- pulpit_kde: część KDE na końcu importu ---

# Eksport ze skrótem programu (Alacritty), skrótem Krohnkite i ustawieniem Krohnkite.
przygotuj_eksport_kde() {
    {
        printf '# rodzaj\tkomponent\tgrupa\takcja\topis\tobecne\tdomyslne\tdodane\todebrane\tpaczka\n'
        printf 'program\tAlacritty.desktop\tAlacritty\t_launch\t-\tMeta+Return\t-\tMeta+Return\t-\talacritty\n'
        printf 'krohnkite\tkwin\tKWin\tKrohnkiteFocusDown\tKrohnkite: Focus Down\tMeta+J\t-\tMeta+J\t-\t-\n'
    } >"$EKSPORT/skroty.tsv"
    echo 0.9.8.5 >"$EKSPORT/krohnkite-wersja"
    printf '# klucz\twartosc\nenableMonocleLayout\tfalse\n' >"$EKSPORT/krohnkite.tsv"
    printf '# id\tostatnie\nspectacle\t1765000000\n' >"$EKSPORT/pulpit.tsv"
}

@test "kde: inny pulpit – bez Krohnkite, ściąga w terminalu i w pliku, przypomnienie o Plasmie" {
    przygotuj_eksport_kde
    run --separate-stderr pulpit_kde "$EKSPORT" inny Niri
    [ "$status" -eq 0 ]
    [[ "$output" == *"Krohnkite pominięty"* ]]
    grep -qxF 'Meta+Return — uruchom Alacritty (alacritty)' <<<"$output"
    grep -qxF 'Meta+J — Krohnkite: Focus Down' <<<"$output"
    [[ "$output" == *"spectacle"* ]]
    ! grep -q 'zainstaluj i włącz Krohnkite' <<<"$output" || false
    ! grep -q 'enableMonocleLayout' <<<"$output" || false
    grep -qxF 'Meta+Return — uruchom Alacritty (alacritty)' "$EKSPORT/skroty-sciaga.txt"
    [[ "$stderr" == *"skroty-sciaga.txt"* ]]
}

@test "kde: inny pulpit na sucho też zapisuje ściągę" {
    przygotuj_eksport_kde
    run pulpit_kde "$EKSPORT" inny Niri --na-sucho
    [ "$status" -eq 0 ]
    [ -f "$EKSPORT/skroty-sciaga.txt" ]
}

@test "kde: Plasma bez Krohnkite i bez Alacritty – komunikat, ustawienia i oznaczona lista skrótów" {
    przygotuj_eksport_kde
    run pulpit_kde "$EKSPORT" plasma -
    [ "$status" -eq 0 ]
    [[ "$output" == *"zainstaluj i włącz Krohnkite"* ]]
    [[ "$output" == *"enableMonocleLayout"* ]]
    grep -qxF '[ ] Program Alacritty — dodaj Meta+Return (najpierw zainstaluj alacritty)' <<<"$output"
    grep -qxF '[ ] KWin › Krohnkite: Focus Down — ustaw Meta+J (domyślnie: brak) (najpierw zainstaluj i włącz Krohnkite)' <<<"$output"
    [ ! -e "$EKSPORT/skroty-sciaga.txt" ]
    ! grep -q 'spectacle' <<<"$output" || false
}

@test "kde: Plasma z Alacritty i włączonym Krohnkite – lista bez oznaczeń" {
    przygotuj_eksport_kde
    mkdir -p "$MIGRACJA_ROOT/usr/share/applications" "$HOME/.local/share/kwin/scripts/krohnkite/contents/config" "$HOME/.config"
    printf '[Desktop Entry]\nName=Alacritty\n' >"$MIGRACJA_ROOT/usr/share/applications/Alacritty.desktop"
    printf '{ "KPlugin": { "Version": "0.9.8.5" } }\n' >"$HOME/.local/share/kwin/scripts/krohnkite/metadata.json"
    printf '<kcfg><group name=""><entry name="enableMonocleLayout" type="Bool"/></group></kcfg>\n' \
        >"$HOME/.local/share/kwin/scripts/krohnkite/contents/config/main.xml"
    printf '[Plugins]\nkrohnkiteEnabled=true\n\n[Script-krohnkite]\nenableMonocleLayout=false\n' >"$HOME/.config/kwinrc"
    run pulpit_kde "$EKSPORT" plasma - --na-sucho
    [ "$status" -eq 0 ]
    grep -qxF '[ ] Program Alacritty — dodaj Meta+Return' <<<"$output"
    grep -qxF '[ ] KWin › Krohnkite: Focus Down — ustaw Meta+J (domyślnie: brak)' <<<"$output"
}

@test "kde: błąd kwriteconfig6 – komunikat, a lista skrótów i tak się wypisuje, kod 0" {
    przygotuj_eksport_kde
    export ATRAPA_KDE_KATALOG="$BATS_TEST_TMPDIR/kde"
    mkdir -p "$ATRAPA_KDE_KATALOG" "$HOME/.local/share/kwin/scripts/krohnkite/contents/config" "$HOME/.config"
    touch "$ATRAPA_KDE_KATALOG/kwriteconfig6-blad"
    printf '{ "KPlugin": { "Version": "0.9.8.5" } }\n' >"$HOME/.local/share/kwin/scripts/krohnkite/metadata.json"
    printf '<kcfg><group name=""><entry name="enableMonocleLayout" type="Bool"/></group></kcfg>\n' \
        >"$HOME/.local/share/kwin/scripts/krohnkite/contents/config/main.xml"
    printf '[Plugins]\nkrohnkiteEnabled=true\n\n[Script-krohnkite]\nenableMonocleLayout=true\n' >"$HOME/.config/kwinrc"
    # Osobny bash z set -e jak w bin/migracja: `run` wyłącza set -e i nie wykryłby przerwania.
    run --separate-stderr bash -c 'set -euo pipefail; source "$1/lib/pulpit.sh"; pulpit_kde "$2" plasma -' \
        _ "$KATALOG_PROJEKTU" "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"kwriteconfig6 nie zapisał ustawienia enableMonocleLayout"* ]]
    grep -qxF '[ ] KWin › Krohnkite: Focus Down — ustaw Meta+J (domyślnie: brak)' <<<"$output"
}

@test "kde: brak pulpitu – jak na Plasmie (Krohnkite i lista z oznaczeniami)" {
    przygotuj_eksport_kde
    run pulpit_kde "$EKSPORT" brak -
    [ "$status" -eq 0 ]
    [[ "$output" == *"zainstaluj i włącz Krohnkite"* ]]
    [[ "$output" == *"(najpierw zainstaluj alacritty)"* ]]
}

@test "kde: starszy eksport bez plików skrótów i Krohnkite – komunikat, kod 0" {
    run pulpit_kde "$EKSPORT" plasma -
    [ "$status" -eq 0 ]
    [[ "$output" == *"nie ma zapisanych skrótów"* ]]
    run pulpit_kde "$EKSPORT" inny Niri
    [ "$status" -eq 0 ]
    [[ "$output" == *"nie ma zapisanych skrótów"* ]]
    [ ! -e "$EKSPORT/skroty-sciaga.txt" ]
}
