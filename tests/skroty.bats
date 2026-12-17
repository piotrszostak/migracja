#!/usr/bin/env bats
# Parsowanie ~/.config/kglobalshortcutsrc (lib/skroty.sh).

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib skroty
    PLIK="$PRZYKLADY/skroty/kglobalshortcutsrc"
    T=$'\t'
    S=$'\x1f'  # separator klawiszy w jednym polu
}

@test "czytaj: zwykły skrót z nazwą grupy z _k_friendly_name" {
    run skroty_czytaj "$PLIK"
    [ "$status" -eq 0 ]
    grep -qxF "zwykly${T}kwin${T}KWin${T}KrohnkiteFocusDown${T}Meta+J${T}none${T}Krohnkite: Focus Down" <<<"$output"
}

@test "czytaj: nazwa grupy zapisana po akcjach, a bez _k_friendly_name nazwa komponentu" {
    run skroty_czytaj "$PLIK"
    grep -qxF "zwykly${T}KDE Keyboard Layout Switcher${T}Keyboard Layout Switcher${T}Switch to Next Keyboard Layout${T}Meta+Alt+K${T}Meta+Alt+K${T}Switch to Next Keyboard Layout" <<<"$output"
    grep -qxF "zwykly${T}mediacontrol${T}mediacontrol${T}playpausemedia${T}Media Play${T}Media Play${T}Play/Pause media playback" <<<"$output"
}

@test "czytaj: _k_friendly_name nie jest skrótem" {
    run skroty_czytaj "$PLIK"
    ! grep -q "_k_friendly_name" <<<"$output" || false
}

@test "czytaj: podsekcja [kwin][\$InverseAction] i puste linie nie dają wierszy" {
    run skroty_czytaj "$PLIK"
    ! grep -qE "InverseAction|Decrease Opacity|^zwykly${T}${T}" <<<"$output" || false
}

@test "czytaj: kilka klawiszy (\\t w pliku) rozdzielone \x1f, puste pole to none" {
    run skroty_czytaj "$PLIK"
    grep -qxF "zwykly${T}kwin${T}KWin${T}Expose${T}Meta+F9${S}Ctrl+F9${T}Ctrl+F9${S}Meta+F9${T}Toggle Present Windows (Current desktop)" <<<"$output"
    grep -qxF "zwykly${T}kwin${T}KWin${T}Window Quick Tile Top${T}none${T}Meta+Up${T}Quick Tile Window to the Top" <<<"$output"
    grep -qxF "zwykly${T}kwin${T}KWin${T}Window Fullscreen${T}none${T}Meta+F${T}Make Window Fullscreen" <<<"$output"
}

@test "czytaj: klawisz z przecinkiem (Meta+\\\\, w pliku) i z ukośnikiem (Meta+\\\\\\\\)" {
    run skroty_czytaj "$PLIK"
    grep -qxF "zwykly${T}kwin${T}KWin${T}KrohnkiteFocusPrev${T}Meta+,${T}none${T}Krohnkite: Focus Previous" <<<"$output"
    grep -qxF "zwykly${T}kwin${T}KWin${T}KrohnkiteNextLayout${T}Meta+\\${T}none${T}Krohnkite: Next Layout" <<<"$output"
}

@test "czytaj: opis z przecinkiem, escapowanym i surowym" {
    run skroty_czytaj "$PLIK"
    grep -qxF "zwykly${T}kwin${T}KWin${T}Show Desktop${T}Meta+D${T}Meta+D${T}Peek at Desktop, then return" <<<"$output"
    grep -qxF "zwykly${T}kwin${T}KWin${T}Show Desktop Grid${T}Meta+G${T}Meta+G${T}Desktop Grid, all desktops" <<<"$output"
}

@test "czytaj: sekcje [services] – klawisze przez \x1f, puste i none rozróżnione" {
    run skroty_czytaj "$PLIK"
    [ "$status" -eq 0 ]
    oczekiwane="uslugi${T}Alacritty.desktop${T}_launch${T}Meta+Return
uslugi${T}firefox.desktop${T}_launch${T}Meta+B
uslugi${T}jakis.desktop${T}nowe-okno${T}Meta+Shift+N
uslugi${T}jakis.desktop${T}_launch${T}Meta+N
uslugi${T}org.kde.krunner.desktop${T}_launch${T}Search${S}Alt+Space${S}Alt+F2${S}Meta+Space
uslugi${T}org.kde.plasma-systemmonitor.desktop${T}_launch${T}none
uslugi${T}rofi.desktop${T}_launch${T}"
    [ "$(grep "^uslugi" <<<"$output")" = "$oczekiwane" ]
    ! grep -q "^zwykly${T}services" <<<"$output" || false
}

@test "czytaj: bez argumentu czyta \$HOME/.config/kglobalshortcutsrc" {
    mkdir -p "$HOME/.config"
    cp "$PLIK" "$HOME/.config/kglobalshortcutsrc"
    run skroty_czytaj
    [ "$status" -eq 0 ]
    [ "$(grep -c . <<<"$output")" -eq 22 ]
}

@test "czytaj: brak pliku to błąd z komunikatem" {
    run skroty_czytaj "$HOME/nie-ma"
    [ "$status" -ne 0 ]
    [[ "$output" == *"nie ma pliku skrótów"* ]]
}

@test "uslugi_przypisane: tylko wartości niepuste i różne od none, akcje jednego pliku połączone" {
    run skroty_uslugi_przypisane "$PLIK"
    [ "$status" -eq 0 ]
    oczekiwane="Alacritty.desktop${T}Meta+Return
firefox.desktop${T}Meta+B
jakis.desktop${T}Meta+Shift+N${S}Meta+N
org.kde.krunner.desktop${T}Search${S}Alt+Space${S}Alt+F2${S}Meta+Space"
    [ "$output" = "$oczekiwane" ]
}

@test "zmienione_zwykle: obecne różne od domyślnych jako zbiory, także odebrane (none)" {
    run skroty_zmienione_zwykle "$PLIK"
    [ "$status" -eq 0 ]
    oczekiwane="zwykly${T}kwin${T}KWin${T}KrohnkiteFocusDown${T}Meta+J${T}none${T}Krohnkite: Focus Down
zwykly${T}kwin${T}KWin${T}KrohnkiteFocusPrev${T}Meta+,${T}none${T}Krohnkite: Focus Previous
zwykly${T}kwin${T}KWin${T}KrohnkiteNextLayout${T}Meta+\\${T}none${T}Krohnkite: Next Layout
zwykly${T}kwin${T}KWin${T}KrohnkitePreviousLayout${T}Meta+|${T}none${T}Krohnkite: Previous Layout
zwykly${T}kwin${T}KWin${T}KrohnkiteSetMaster${T}Meta+|${S}Meta+\\${T}none${T}Krohnkite: Set Master
zwykly${T}kwin${T}KWin${T}Window Fullscreen${T}none${T}Meta+F${T}Make Window Fullscreen
zwykly${T}kwin${T}KWin${T}Kill Window${T}Meta+Shift+X${S}Meta+Ctrl+Esc${T}Meta+Ctrl+Esc${T}Kill Window
zwykly${T}kwin${T}KWin${T}Window Quick Tile Top${T}none${T}Meta+Up${T}Quick Tile Window to the Top"
    [ "$output" = "$oczekiwane" ]
}

@test "wczytanie nic nie wypisuje, funkcje działają pod set -euo pipefail" {
    run bash -c 'set -euo pipefail; source "$1/lib/skroty.sh"; echo wczytano
        skroty_czytaj "$2" >/dev/null; skroty_uslugi_przypisane "$2" >/dev/null
        skroty_zmienione_zwykle "$2" >/dev/null; echo koniec' _ "$KATALOG_PROJEKTU" "$PLIK"
    [ "$status" -eq 0 ]
    [ "$output" = "wczytano
koniec" ]
}

@test "uslugi_przypisane: brak pliku przenosi błąd" {
    run skroty_uslugi_przypisane "$HOME/nie-ma"
    [ "$status" -ne 0 ]
}

@test "czytaj: separator klawiszy jest jednoznaczny, gdy klawiszem jest | (Meta+|)" {
    run skroty_czytaj "$PLIK"
    [ "$status" -eq 0 ]
    wiersz="$(grep -F "${T}KrohnkiteSetMaster${T}" <<<"$output")"
    obecne="$(cut -f5 <<<"$wiersz")"
    IFS="$S" read -r -a klawisze <<<"$obecne"
    [ "${#klawisze[@]}" -eq 2 ]
    [ "${klawisze[0]}" = 'Meta+|' ]
    # shellcheck disable=SC1003  # dosłowny klawisz Meta+\ , nie escapowanie
    [ "${klawisze[1]}" = 'Meta+\' ]
}
