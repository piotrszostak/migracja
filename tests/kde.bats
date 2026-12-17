#!/usr/bin/env bats
# Testy lib/kde.sh: odczyt bazy kactivitymanagerd i mapowanie programów na pliki .desktop.

load helper

PRZYKLADY_KDE="$BATS_TEST_DIRNAME/fixtures/kde"

# Buduje bazę w trybie WAL: część zdarzeń w pliku database, reszta tylko w database-wal.
# Pliki kopiowane są przed wyjściem sqlite3, bo zamknięcie połączenia robi checkpoint i kasuje WAL.
setup_file() {
    local budowa="$BATS_FILE_TMPDIR/budowa"
    mkdir -p "$budowa"
    (
        cd "$budowa" || exit 1
        sqlite3 database <<EOF
PRAGMA journal_mode=WAL;
PRAGMA wal_autocheckpoint=0;
.read $PRZYKLADY_KDE/zdarzenia-w-database.sql
PRAGMA wal_checkpoint(TRUNCATE);
.read $PRZYKLADY_KDE/zdarzenia-tylko-w-wal.sql
.shell mkdir kopia
.shell cp database database-wal database-shm kopia/
EOF
    ) >/dev/null
    # Katalog ze spacją i znakami specjalnymi URI, żeby sprawdzić budowanie file:...?mode=ro.
    export KATALOG_BAZY="$BATS_FILE_TMPDIR/baza KDE #1?x%20"
    mv "$budowa/kopia" "$KATALOG_BAZY"
    export BAZA="$KATALOG_BAZY/database"
}

setup() {
    przygotuj_atrapy
    wczytaj_lib kde
    mkdir -p "$MIGRACJA_ROOT/usr/share/applications" \
        "$MIGRACJA_ROOT/var/lib/flatpak/exports/share/applications"
    cp "$PRZYKLADY_KDE"/usr-share-applications/*.desktop "$MIGRACJA_ROOT/usr/share/applications/"
    cp "$PRZYKLADY_KDE"/flatpak-applications/*.desktop "$MIGRACJA_ROOT/var/lib/flatpak/exports/share/applications/"
}

@test "przykład: baza ma plik -wal, a kopia samego database nie ma zdarzeń z WAL" {
    [ -s "$KATALOG_BAZY/database-wal" ]
    mkdir "$BATS_TEST_TMPDIR/bez-wal"
    cp "$BAZA" "$BATS_TEST_TMPDIR/bez-wal/database"
    run sqlite3 "file:$BATS_TEST_TMPDIR/bez-wal/database?mode=ro" \
        "SELECT count(*) FROM ResourceEvent WHERE initiatingAgent LIKE '%gwenview'"
    [ "$status" -eq 0 ]
    [ "$output" = "0" ]
}

@test "kde_zdarzenia: wypisuje uruchomienia, pliki i wynik bez zdarzeń, także z WAL" {
    run kde_zdarzenia "$BAZA"
    [ "$status" -eq 0 ]
    oczekiwane="plik	/usr/lib/xdg-desktop-portal-kde	1787000800
plik	/usr/lib/xdg-desktop-portal-kde	1787000900
plik	edytor	1787001000
plik	gwenview	1787000500
plik	gwenview	1787000600
plik	org.kde.dolphin	1787000400
plik	org.kde.gwenview	1787000700
uruchomienie	floorp.desktop	1787000100
uruchomienie	floorp.desktop	1787000200
uruchomienie	floorp.desktop	1787001100
uruchomienie	org.kde.dolphin.desktop	1787000300
wynik	org.kde.okular.desktop	-"
    [ "$output" = "$oczekiwane" ]
}

@test "kde_zdarzenia: nie zmienia plików bazy (database, -wal, -shm)" {
    przed=$(cd "$KATALOG_BAZY" && sha256sum database database-wal database-shm)
    kde_zdarzenia "$BAZA" >/dev/null
    po=$(cd "$KATALOG_BAZY" && sha256sum database database-wal database-shm)
    [ "$przed" = "$po" ]
    [ -s "$KATALOG_BAZY/database-wal" ]
}

@test "kde_zdarzenia: brak pliku bazy daje pusto i kod 0" {
    run kde_zdarzenia "$BATS_TEST_TMPDIR/nie-ma/database"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "kde_zdarzenia: pusta baza (bez tabel albo bez zdarzeń) daje pusto i kod 0" {
    : >"$BATS_TEST_TMPDIR/pusta"
    run kde_zdarzenia "$BATS_TEST_TMPDIR/pusta"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    sqlite3 "$BATS_TEST_TMPDIR/bez-zdarzen" <"$PRZYKLADY_KDE/zdarzenia-w-database.sql"
    sqlite3 "$BATS_TEST_TMPDIR/bez-zdarzen" "DELETE FROM ResourceEvent; DELETE FROM ResourceScoreCache"
    run kde_zdarzenia "$BATS_TEST_TMPDIR/bez-zdarzen"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "kde_zdarzenia: działa pod set -euo pipefail" {
    run bash -c 'set -euo pipefail; source "$1/lib/kde.sh"; kde_zdarzenia "$2" | wc -l; kde_zdarzenia "$3"; echo koniec' \
        _ "$KATALOG_PROJEKTU" "$BAZA" "$BATS_TEST_TMPDIR/nie-ma"
    [ "$status" -eq 0 ]
    [ "$output" = "12
koniec" ]
}

@test "kde_nazwa_agenta: zdejmuje przedrostek org.kde., inne nazwy bez zmian" {
    [ "$(kde_nazwa_agenta gwenview)" = "gwenview" ]
    [ "$(kde_nazwa_agenta org.kde.gwenview)" = "gwenview" ]
    [ "$(kde_nazwa_agenta org.kde.dolphin)" = "dolphin" ]
    [ "$(kde_nazwa_agenta /usr/lib/xdg-desktop-portal-kde)" = "/usr/lib/xdg-desktop-portal-kde" ]
    [ "$(kde_nazwa_agenta com.example.Edytor)" = "com.example.Edytor" ]
    [ "$(kde_nazwa_agenta org.kdeconnect.app)" = "org.kdeconnect.app" ]
}

@test "kde_agent_na_desktop: najpierw <nazwa>.desktop, potem org.kde.<nazwa>.desktop" {
    run kde_agent_na_desktop floorp
    [ "$status" -eq 0 ]
    [ "$output" = "floorp.desktop" ]
    run kde_agent_na_desktop gwenview
    [ "$status" -eq 0 ]
    [ "$output" = "org.kde.gwenview.desktop" ]
    # Gdy są oba pliki, wygrywa <nazwa>.desktop.
    printf '[Desktop Entry]\nExec=dolphin\n' >"$MIGRACJA_ROOT/usr/share/applications/dolphin.desktop"
    run kde_agent_na_desktop dolphin
    [ "$output" = "dolphin.desktop" ]
}

@test "kde_agent_na_desktop: dopasowanie po pierwszym słowie Exec= (basename) w katalogu Flatpaka" {
    run kde_agent_na_desktop edytor
    [ "$status" -eq 0 ]
    [ "$output" = "com.example.Edytor.desktop" ]
    # Exec= z sekcji akcji się nie liczy.
    run kde_agent_na_desktop inny
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "kde_agent_na_desktop: szuka też w Flatpaku użytkownika" {
    mkdir -p "$HOME/.local/share/flatpak/exports/share/applications"
    printf '[Desktop Entry]\nExec="/app/bin/notatnik" %%U\n' \
        >"$HOME/.local/share/flatpak/exports/share/applications/org.example.Notatnik.desktop"
    run kde_agent_na_desktop notatnik
    [ "$status" -eq 0 ]
    [ "$output" = "org.example.Notatnik.desktop" ]
}

@test "kde_agent_na_desktop: brak dopasowania daje kod 1 i nic" {
    run kde_agent_na_desktop /usr/lib/xdg-desktop-portal-kde
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    run kde_agent_na_desktop nieznany
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    run kde_agent_na_desktop ""
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "kde_zlicz: zdarzenia programów po pliku .desktop, najnowszy start i pominięci agenci" {
    run kde_zlicz "$BAZA"
    [ "$status" -eq 0 ]
    oczekiwane="com.example.Edytor.desktop	1	1787001000
floorp.desktop	3	1787001100
org.kde.dolphin.desktop	2	1787000400
org.kde.gwenview.desktop	3	1787000700
org.kde.okular.desktop	1	-
pominiete	/usr/lib/xdg-desktop-portal-kde	2"
    [ "$output" = "$oczekiwane" ]
}

@test "kde_zlicz: pusta albo brakująca baza daje pusto i kod 0, także pod set -euo pipefail" {
    run bash -c 'set -euo pipefail; source "$1/lib/kde.sh"; kde_zlicz "$2"; echo koniec' \
        _ "$KATALOG_PROJEKTU" "$BATS_TEST_TMPDIR/nie-ma"
    [ "$status" -eq 0 ]
    [ "$output" = "koniec" ]
}

@test "kde_zlicz: działa pod set -euo pipefail na bazie z WAL" {
    run bash -c 'set -euo pipefail; source "$1/lib/kde.sh"; kde_zlicz "$2" | grep -c .' \
        _ "$KATALOG_PROJEKTU" "$BAZA"
    [ "$status" -eq 0 ]
    [ "$output" = "6" ]
}
