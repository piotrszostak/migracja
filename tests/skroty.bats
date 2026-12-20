#!/usr/bin/env bats
# Parsowanie ~/.config/kglobalshortcutsrc (lib/skroty.sh).

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib skroty
    PLIK="$PRZYKLADY/skroty/kglobalshortcutsrc"
    T=$'\t'
    S=$'\x1f' # separator klawiszy w jednym polu
}

# Pliki .desktop programów ze skrótami w atrapie systemu, właściciele w atrapie pacmana
# i plik skrótów z dodatkowym Flatpakiem i własnym programem (tylko w ~/.local).
przygotuj_programy() {
    cp -R "$PRZYKLADY/skroty/system/." "$MIGRACJA_ROOT/"
    cp -R "$PRZYKLADY/skroty/dom/." "$HOME/"
    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/pacman"
    mkdir -p "$ATRAPA_PACMAN_KATALOG"
    local a="$MIGRACJA_ROOT/usr/share/applications"
    # KRunner jak w Plasmie 6: plik tylko w /usr/share/kglobalaccel, nie w applications.
    printf '%s\n' "$a/Alacritty.desktop${T}alacritty 0.13-1" \
        "$MIGRACJA_ROOT/usr/share/kglobalaccel/org.kde.krunner.desktop${T}plasma-workspace 6.2-1" \
        "$a/org.kde.plasma-systemmonitor.desktop${T}plasma-systemmonitor 6.2-1" \
        "$a/jakis.desktop${T}jakis 1-1" >"$ATRAPA_PACMAN_KATALOG/wlasciciele"
    PLIK="$BATS_TEST_TMPDIR/kglobalshortcutsrc"
    cp "$PRZYKLADY/skroty/kglobalshortcutsrc" "$PLIK"
    printf '\n[services][com.brave.Browser.desktop]\n_launch=Meta+W\n' >>"$PLIK"
    printf '\n[services][WebApp-poczta.desktop]\n_launch=Meta+P\n' >>"$PLIK"
    export LANG=pl_PL.UTF-8
    unset LC_ALL LC_MESSAGES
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

@test "zmiany: zwykłe skróty z dodanymi i odebranymi klawiszami, Krohnkite osobno" {
    przygotuj_programy
    run skroty_zmiany "$PLIK"
    [ "$status" -eq 0 ]
    oczekiwane="krohnkite${T}kwin${T}KWin${T}KrohnkiteFocusDown${T}Krohnkite: Focus Down${T}Meta+J${T}-${T}Meta+J${T}-${T}-
krohnkite${T}kwin${T}KWin${T}KrohnkiteFocusPrev${T}Krohnkite: Focus Previous${T}Meta+,${T}-${T}Meta+,${T}-${T}-
krohnkite${T}kwin${T}KWin${T}KrohnkiteNextLayout${T}Krohnkite: Next Layout${T}Meta+\\${T}-${T}Meta+\\${T}-${T}-
krohnkite${T}kwin${T}KWin${T}KrohnkitePreviousLayout${T}Krohnkite: Previous Layout${T}Meta+|${T}-${T}Meta+|${T}-${T}-
krohnkite${T}kwin${T}KWin${T}KrohnkiteSetMaster${T}Krohnkite: Set Master${T}Meta+|${S}Meta+\\${T}-${T}Meta+|${S}Meta+\\${T}-${T}-
zwykly${T}kwin${T}KWin${T}Window Fullscreen${T}Make Window Fullscreen${T}-${T}Meta+F${T}-${T}Meta+F${T}-
zwykly${T}kwin${T}KWin${T}Kill Window${T}Kill Window${T}Meta+Shift+X${S}Meta+Ctrl+Esc${T}Meta+Ctrl+Esc${T}Meta+Shift+X${T}-${T}-
zwykly${T}kwin${T}KWin${T}Window Quick Tile Top${T}Quick Tile Window to the Top${T}-${T}Meta+Up${T}-${T}Meta+Up${T}-"
    [ "$(grep -E "^(zwykly|krohnkite)$T" <<<"$output")" = "$oczekiwane" ]
}

@test "zmiany: skróty programów porównane z X-KDE-Shortcuts, z nazwą (po polsku) i paczką" {
    przygotuj_programy
    run skroty_zmiany "$PLIK"
    [ "$status" -eq 0 ]
    oczekiwane="program${T}Alacritty.desktop${T}Alacritty${T}_launch${T}-${T}Meta+Return${T}-${T}Meta+Return${T}-${T}alacritty
program${T}jakis.desktop${T}Jakiś program${T}nowe-okno${T}Nowe okno${T}Meta+Shift+N${T}Meta+Alt+N${T}Meta+Shift+N${T}Meta+Alt+N${T}jakis
program${T}org.kde.krunner.desktop${T}KRunner${T}_launch${T}-${T}Search${S}Alt+Space${S}Alt+F2${S}Meta+Space${T}Alt+Space${S}Alt+F2${S}Search${T}Meta+Space${T}-${T}plasma-workspace
program${T}org.kde.plasma-systemmonitor.desktop${T}Monitor systemu${T}_launch${T}-${T}-${T}Meta+Esc${T}-${T}Meta+Esc${T}plasma-systemmonitor
program${T}com.brave.Browser.desktop${T}Brave${T}_launch${T}-${T}Meta+W${T}-${T}Meta+W${T}-${T}com.brave.Browser"
    [ "$(grep "^program$T" <<<"$output")" = "$oczekiwane" ]
    # Bez zmiany: jakis _launch (Meta+N jak domyślnie) i rofi (pusto, bez klawisza domyślnego).
    ! grep -qE "rofi|${T}Meta\+N${T}" <<<"$output" || false
}

@test "zmiany: skrót do nieistniejącego i do własnego programu jako osobne rodzaje" {
    przygotuj_programy
    run skroty_zmiany "$PLIK"
    [ "$status" -eq 0 ]
    grep -qxF "brak_programu${T}firefox.desktop${T}-${T}_launch${T}-${T}Meta+B${T}-${T}-${T}-${T}-" <<<"$output"
    grep -qxF "wlasny${T}WebApp-poczta.desktop${T}-${T}_launch${T}-${T}Meta+P${T}-${T}-${T}-${T}-" <<<"$output"
}

@test "zmiany: bez tłumaczenia w języku systemu nazwa z Name=" {
    przygotuj_programy
    export LANG=de_DE.UTF-8
    run skroty_zmiany "$PLIK"
    grep -q "^program${T}org.kde.plasma-systemmonitor.desktop${T}System Monitor${T}" <<<"$output"
    grep -q "^program${T}jakis.desktop${T}Jakiś program${T}nowe-okno${T}New window${T}" <<<"$output"
}

@test "zmiany: plik bez zmian daje pusty wynik" {
    printf '[kwin]\nWindow Close=Alt+F4,Alt+F4,Close Window\n' >"$BATS_TEST_TMPDIR/bez-zmian"
    run skroty_zmiany "$BATS_TEST_TMPDIR/bez-zmian"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "zmiany: brak pliku skrótów to błąd z komunikatem" {
    run skroty_zmiany "$HOME/nie-ma"
    [ "$status" -ne 0 ]
    [[ "$output" == *"nie ma pliku skrótów"* ]]
}

@test "lista: grupy w kolejności zwykłe, programy, Krohnkite, odebrane, z polem do odhaczenia" {
    przygotuj_programy
    skroty_zmiany "$PLIK" >"$BATS_TEST_TMPDIR/zmiany"
    run skroty_lista <"$BATS_TEST_TMPDIR/zmiany"
    [ "$status" -eq 0 ]
    oczekiwane='Skróty klawiszowe do ustawienia ręcznie

Zwykłe skróty
[ ] KWin › Kill Window — ustaw Meta+Shift+X, Meta+Ctrl+Esc (domyślnie: Meta+Ctrl+Esc)

Skróty programów
[ ] Program Alacritty — dodaj Meta+Return
[ ] Program Jakiś program › Nowe okno — dodaj Meta+Shift+N, usuń Meta+Alt+N
[ ] Program KRunner — dodaj Meta+Space (zostaw Alt+Space, Alt+F2, Search)
[ ] Program Brave — dodaj Meta+W

Skróty Krohnkite
[ ] KWin › Krohnkite: Focus Down — ustaw Meta+J (domyślnie: brak)
[ ] KWin › Krohnkite: Focus Previous — ustaw Meta+, (domyślnie: brak)
[ ] KWin › Krohnkite: Next Layout — ustaw Meta+\ (domyślnie: brak)
[ ] KWin › Krohnkite: Previous Layout — ustaw Meta+| (domyślnie: brak)
[ ] KWin › Krohnkite: Set Master — ustaw Meta+|, Meta+\ (domyślnie: brak)

Odebrane klawisze
[ ] KWin › Make Window Fullscreen — usuń Meta+F
[ ] KWin › Quick Tile Window to the Top — usuń Meta+Up
[ ] Program Monitor systemu — usuń Meta+Esc'
    [ "${output%%$'\n\nJak ustawić'*}" = "$oczekiwane" ]
}

@test "lista: pod listą instrukcja z edytorem skrótów i Krohnkite" {
    przygotuj_programy
    skroty_zmiany "$PLIK" >"$BATS_TEST_TMPDIR/zmiany"
    run skroty_lista <"$BATS_TEST_TMPDIR/zmiany"
    [[ "$output" == *"Jak ustawić"* ]]
    [[ "$output" == *"systemsettings kcm_keys"* ]]
    [[ "$output" == *"Dodaj nowy → Aplikacja"* ]]
    [[ "$output" == *"Skrypty KWin"* ]]
    [[ "$output" == *"Zastosuj"* ]]
    # Angielskie nazwy z Plasmy 6 (nagranie użytkownika, 2026-12-20).
    [[ "$output" == *"KWin Scripts"* ]]
    [[ "$output" == *'„Apply”'* ]]
    [[ "$output" == *"Add New → Application…"* ]]
    # Polska nazwa grupy ze źródeł KDE (systemsettings, Name[pl]=Okna).
    [[ "$output" == *"Okna → Skrypty KWin"* ]]
}

@test "lista: nieistniejący i własny program nie trafiają na listę, nagłówek komentarza pominięty" {
    przygotuj_programy
    run skroty_lista < <(
        printf '# rodzaj\tkomponent\n'
        skroty_zmiany "$PLIK"
    )
    [ "$status" -eq 0 ]
    ! grep -qE "firefox|Meta\+B|WebApp|Meta\+P|rodzaj" <<<"$output" || false
}

@test "lista: częściowo odebrane klawisze z tym, co zostaje" {
    run skroty_lista <<<"zwykly${T}kwin${T}KWin${T}Expose${T}Toggle Present Windows${T}Ctrl+F9${T}Ctrl+F9${S}Meta+F9${T}-${T}Meta+F9${T}-"
    [ "$status" -eq 0 ]
    grep -qxF "[ ] KWin › Toggle Present Windows — usuń Meta+F9 (zostaw Ctrl+F9)" <<<"$output"
}

@test "lista: bez opisu widać nazwę akcji" {
    run skroty_lista <<<"zwykly${T}kwin${T}KWin${T}Moja akcja${T}-${T}Meta+K${T}-${T}Meta+K${T}-${T}-"
    grep -qxF "[ ] KWin › Moja akcja — ustaw Meta+K (domyślnie: brak)" <<<"$output"
}

@test "lista: pusta lista to komunikat bez instrukcji" {
    run skroty_lista < <(
        printf '# rodzaj\tkomponent\n'
        printf 'brak_programu\tfirefox.desktop\t-\t_launch\t-\tMeta+B\t-\t-\t-\t-\n'
    )
    [ "$status" -eq 0 ]
    [ "$output" = "Skróty klawiszowe do ustawienia ręcznie

Brak zmienionych skrótów." ]
}

# --- skroty_oznacz: oznaczenia „najpierw zainstaluj” na nowym systemie (pkt 15 planu) ---

@test "oznacz: program bez pliku .desktop i Krohnkite niegotowy dostają uwagę, reszta -" {
    przygotuj_programy
    skroty_zmiany "$PLIK" >"$BATS_TEST_TMPDIR/zmiany"
    rm "$MIGRACJA_ROOT/usr/share/applications/Alacritty.desktop"
    run skroty_oznacz nie <"$BATS_TEST_TMPDIR/zmiany"
    [ "$status" -eq 0 ]
    grep -qxF "program${T}Alacritty.desktop${T}Alacritty${T}_launch${T}-${T}Meta+Return${T}-${T}Meta+Return${T}-${T}alacritty${T}najpierw zainstaluj alacritty" <<<"$output"
    grep -q "^program${T}org.kde.krunner.desktop${T}.*${T}-\$" <<<"$output"
    grep -q "^krohnkite${T}kwin${T}KWin${T}KrohnkiteFocusDown${T}.*${T}najpierw zainstaluj i włącz Krohnkite\$" <<<"$output"
    grep -q "^zwykly${T}kwin${T}KWin${T}Kill Window${T}.*${T}-\$" <<<"$output"
}

@test "oznacz: Krohnkite gotowy – skróty Krohnkite bez uwagi; komentarze przechodzą bez zmian" {
    run skroty_oznacz tak < <(
        printf '# rodzaj\tkomponent\n'
        printf 'krohnkite\tkwin\tKWin\tKrohnkiteFocusDown\tKrohnkite: Focus Down\tMeta+J\t-\tMeta+J\t-\t-\n'
    )
    [ "$status" -eq 0 ]
    [ "$output" = "# rodzaj${T}komponent
krohnkite${T}kwin${T}KWin${T}KrohnkiteFocusDown${T}Krohnkite: Focus Down${T}Meta+J${T}-${T}Meta+J${T}-${T}-${T}-" ]
}

@test "oznacz: program bez znanej paczki – ogólna uwaga" {
    run skroty_oznacz tak <<<"program${T}nie-ma.desktop${T}Coś${T}_launch${T}-${T}Meta+C${T}-${T}Meta+C${T}-${T}-"
    [[ "$output" == *"${T}najpierw zainstaluj program" ]]
}

@test "lista: uwaga z jedenastego pola w nawiasie na końcu pozycji" {
    run skroty_lista <<<"program${T}Alacritty.desktop${T}Alacritty${T}_launch${T}-${T}Meta+Return${T}-${T}Meta+Return${T}-${T}alacritty${T}najpierw zainstaluj alacritty"
    grep -qxF "[ ] Program Alacritty — dodaj Meta+Return (najpierw zainstaluj alacritty)" <<<"$output"
}

# --- skroty_sciaga: ściąga dla menedżera okien (pkt 18 planu) ---

@test "sciaga: programy i akcje z obecnymi klawiszami, bez instrukcji KDE i odebranych" {
    przygotuj_programy
    skroty_zmiany "$PLIK" >"$BATS_TEST_TMPDIR/zmiany"
    run skroty_sciaga <"$BATS_TEST_TMPDIR/zmiany"
    [ "$status" -eq 0 ]
    oczekiwane='Ściąga: skróty klawiszowe z KDE do przeniesienia do konfiguracji menedżera okien

Programy
Meta+Return — uruchom Alacritty (alacritty)
Meta+Shift+N — Jakiś program › Nowe okno (jakis)
Search, Alt+Space, Alt+F2, Meta+Space — uruchom KRunner (plasma-workspace)
Meta+W — uruchom Brave (com.brave.Browser)

Akcje
Meta+J — Krohnkite: Focus Down
Meta+, — Krohnkite: Focus Previous
Meta+\ — Krohnkite: Next Layout
Meta+| — Krohnkite: Previous Layout
Meta+|, Meta+\ — Krohnkite: Set Master
Meta+Shift+X, Meta+Ctrl+Esc — KWin › Kill Window'
    [ "${output%%$'\n\nMeta = '*}" = "$oczekiwane" ]
    [[ "$output" == *"Meta = klawisz Windows"* ]]
    ! grep -qE 'systemsettings|Make Window Fullscreen|Monitor systemu|firefox|WebApp|najpierw' <<<"$output" || false
}

@test "sciaga: bez pozycji komunikat" {
    run skroty_sciaga <<<"zwykly${T}kwin${T}KWin${T}Window Fullscreen${T}Make Window Fullscreen${T}-${T}Meta+F${T}-${T}Meta+F${T}-"
    [ "$status" -eq 0 ]
    [ "$output" = "Ściąga: skróty klawiszowe z KDE do przeniesienia do konfiguracji menedżera okien

Brak zmienionych skrótów." ]
}
