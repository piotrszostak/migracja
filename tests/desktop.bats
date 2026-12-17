#!/usr/bin/env bats
# Testy lib/desktop.sh: czytanie plików .desktop, szukanie ich w katalogach, autostart.

load helper

setup() {
    przygotuj_atrapy
    cp -R "$PRZYKLADY/desktop/usr" "$PRZYKLADY/desktop/var" "$MIGRACJA_ROOT/"
    cp -R "$PRZYKLADY/desktop/dom/." "$HOME/"
    wczytaj_lib desktop
    S1="$MIGRACJA_ROOT/usr/share/applications"
}

@test "desktop_pole: zwraca wartość klucza z [Desktop Entry]" {
    run desktop_pole "$S1/floorp.desktop" "Desktop Entry" Name
    [ "$status" -eq 0 ]
    [ "$output" = "Floorp" ]
}

@test "desktop_pole: pomija klucz zlokalizowany i spacje wokół =" {
    run desktop_pole "$S1/org.kde.konsole.desktop" "Desktop Entry" Name
    [ "$status" -eq 0 ]
    [ "$output" = "Konsole" ]
}

@test "desktop_pole: czyta z sekcji [Desktop Action <akcja>]" {
    run desktop_pole "$S1/org.kde.konsole.desktop" "Desktop Action nowe-okno" Name
    [ "$status" -eq 0 ]
    [ "$output" = "Nowe okno" ]
}

@test "desktop_pole: nie bierze klucza z innej sekcji" {
    run desktop_pole "$S1/org.kde.konsole.desktop" "Desktop Entry" Exec
    [ "$output" = "konsole" ]
    run desktop_pole "$S1/floorp.desktop" "Desktop Action new-window" Categories
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
}

@test "desktop_pole: brak klucza → kod 1, nic" {
    run desktop_pole "$S1/floorp.desktop" "Desktop Entry" X-KDE-Shortcuts
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
}

@test "desktop_pole: komentarz z kluczem się nie liczy" {
    printf '[Desktop Entry]\n# Name=Zly\nName=Dobry\n' > "$BATS_TEST_TMPDIR/k.desktop"
    run desktop_pole "$BATS_TEST_TMPDIR/k.desktop" "Desktop Entry" Name
    [ "$output" = "Dobry" ]
}

@test "desktop_znajdz: plik systemowy → system i dwie równe ścieżki" {
    run desktop_znajdz floorp.desktop
    [ "$status" -eq 0 ]
    [ "$output" = "system	$S1/floorp.desktop	$S1/floorp.desktop" ]
}

@test "desktop_znajdz: flatpak systemowy i użytkownika" {
    local S2="$MIGRACJA_ROOT/var/lib/flatpak/exports/share/applications"
    local S3="$HOME/.local/share/flatpak/exports/share/applications"
    run desktop_znajdz com.usebottles.bottles.desktop
    [ "$output" = "flatpak-system	$S2/com.usebottles.bottles.desktop	$S2/com.usebottles.bottles.desktop" ]
    run desktop_znajdz com.brave.Browser.desktop
    [ "$output" = "flatpak-uzytkownik	$S3/com.brave.Browser.desktop	$S3/com.brave.Browser.desktop" ]
}

@test "desktop_znajdz: brak pliku → kod 1, nic" {
    run desktop_znajdz firefox.desktop
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
}

@test "desktop_znajdz: nadpisanie w ~/.local/share/applications → czyta plik użytkownika, źródło systemowe" {
    local U="$HOME/.local/share/applications"
    run desktop_znajdz org.kde.dolphin.desktop
    [ "$status" -eq 0 ]
    [ "$output" = "system	$U/org.kde.dolphin.desktop	$S1/org.kde.dolphin.desktop" ]
}

@test "desktop_znajdz: plik tylko w ~/.local/share/applications (własny program) → kod 2, nic" {
    run desktop_znajdz WebApp-test.desktop
    [ "$status" -eq 2 ]
    [ "$output" = "" ]
}

@test "desktop_widoczny: zwykły plik → 0, NoDisplay=true albo Hidden=true → 1" {
    run desktop_widoczny "$S1/floorp.desktop"
    [ "$status" -eq 0 ]
    run desktop_widoczny "$S1/ukryty-pomocnik.desktop"
    [ "$status" -eq 1 ]
    run desktop_widoczny "$S1/bez-kategorii.desktop"
    [ "$status" -eq 1 ]
}

@test "desktop_kategoria: pierwsza kategoria główna po polsku" {
    run desktop_kategoria "$S1/floorp.desktop"
    [ "$output" = "Internet" ]
}

@test "desktop_kategoria: pomija kategorie dodatkowe przed główną" {
    run desktop_kategoria "$S1/org.kde.dolphin.desktop"
    [ "$output" = "System" ]
    run desktop_kategoria "$MIGRACJA_ROOT/var/lib/flatpak/exports/share/applications/com.usebottles.bottles.desktop"
    [ "$output" = "Narzędzia" ]
}

@test "desktop_kategoria: brak Categories= → Inne" {
    run desktop_kategoria "$S1/org.kde.krunner.desktop"
    [ "$status" -eq 0 ]
    [ "$output" = "Inne" ]
}

@test "desktop_kategoria: Audio i Video → Multimedia, nieznane → Inne" {
    printf '[Desktop Entry]\nCategories=Qt;Video;Player;\n' > "$BATS_TEST_TMPDIR/v.desktop"
    run desktop_kategoria "$BATS_TEST_TMPDIR/v.desktop"
    [ "$output" = "Multimedia" ]
    printf '[Desktop Entry]\nCategories=Qt;KDE;\n' > "$BATS_TEST_TMPDIR/n.desktop"
    run desktop_kategoria "$BATS_TEST_TMPDIR/n.desktop"
    [ "$output" = "Inne" ]
}

@test "desktop_skrot_domyslny: _launch → klawisze z [Desktop Entry], po jednym w linii" {
    run desktop_skrot_domyslny "$S1/org.kde.krunner.desktop" _launch
    [ "$status" -eq 0 ]
    [ "$output" = "Alt+Space
Alt+F2
Search" ]
}

@test "desktop_skrot_domyslny: akcja → klawisze z [Desktop Action <akcja>]" {
    run desktop_skrot_domyslny "$S1/org.kde.konsole.desktop" nowe-okno
    [ "$status" -eq 0 ]
    [ "$output" = "Meta+Return
Ctrl+Alt+N" ]
    run desktop_skrot_domyslny "$S1/org.kde.konsole.desktop" _launch
    [ "$output" = "Ctrl+Alt+T" ]
}

@test "desktop_skrot_domyslny: brak pola albo akcji → nic, kod 0" {
    run desktop_skrot_domyslny "$S1/floorp.desktop" _launch
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    run desktop_skrot_domyslny "$S1/floorp.desktop" new-window
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
}

@test "autostart_wpisy: włączone wpisy z ~/.config/autostart, posortowane" {
    run autostart_wpisy
    [ "$status" -eq 0 ]
    [ "$output" = "org.kde.yakuake.desktop
syncthing.desktop" ]
}

@test "autostart_wpisy: podany katalog; brak katalogu → pusto, kod 0" {
    mkdir -p "$BATS_TEST_TMPDIR/inny"
    cp "$HOME/.config/autostart/syncthing.desktop" "$BATS_TEST_TMPDIR/inny/"
    run autostart_wpisy "$BATS_TEST_TMPDIR/inny"
    [ "$output" = "syncthing.desktop" ]
    run autostart_wpisy "$BATS_TEST_TMPDIR/nie-ma"
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    rm -r "$HOME/.config/autostart"
    run autostart_wpisy
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
}

@test "autostart_wpisy: pusty katalog → pusto, kod 0" {
    mkdir -p "$BATS_TEST_TMPDIR/pusty"
    run autostart_wpisy "$BATS_TEST_TMPDIR/pusty"
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
}

@test "desktop_flatpak_id: identyfikator to nazwa pliku bez .desktop" {
    run desktop_flatpak_id com.usebottles.bottles.desktop
    [ "$status" -eq 0 ]
    [ "$output" = "com.usebottles.bottles" ]
}

@test "desktop_flatpak_id: działa dla Flatpaka użytkownika; plik spoza Flatpaka → kod 1, nic" {
    run desktop_flatpak_id com.brave.Browser.desktop
    [ "$output" = "com.brave.Browser" ]
    run desktop_flatpak_id floorp.desktop
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
    run desktop_flatpak_id WebApp-test.desktop
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
}

@test "wczytanie nic nie wypisuje, funkcje działają pod set -euo pipefail" {
    run bash -euo pipefail -c '
        wynik="$(source "$1")"; [ -z "$wynik" ]
        source "$1"
        desktop_kategoria "$2/org.kde.krunner.desktop"
        desktop_skrot_domyslny "$2/floorp.desktop" _launch
        desktop_widoczny "$2/floorp.desktop"
        autostart_wpisy "$2/nie-ma"
        echo koniec' _ "$KATALOG_PROJEKTU/lib/desktop.sh" "$S1"
    [ "$status" -eq 0 ]
    [ "$output" = "Inne
koniec" ]
}
