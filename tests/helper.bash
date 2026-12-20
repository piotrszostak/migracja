# Wspólne przygotowanie testów: atrapa katalogu domowego, katalogu systemowego i komend.
# Użycie w pliku .bats:  load helper  (w setup wołane jest przygotuj_atrapy)

KATALOG_PROJEKTU="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
# shellcheck disable=SC2034  # używane w plikach .bats
PRZYKLADY="$BATS_TEST_DIRNAME/fixtures"

przygotuj_atrapy() {
    export HOME="$BATS_TEST_TMPDIR/dom"
    # Przedrostek ścieżek systemowych (/usr/share, /var/lib, /etc) czytanych przez lib/*.sh.
    export MIGRACJA_ROOT="$BATS_TEST_TMPDIR/system"
    mkdir -p "$HOME" "$MIGRACJA_ROOT"
    # Atrapy pacman, flatpak, curl, fakeroot mają pierwszeństwo przed prawdziwymi.
    export PATH="$BATS_TEST_DIRNAME/atrapy:$PATH"
}

wczytaj_lib() {
    local plik
    for plik in "$@"; do
        # shellcheck source=/dev/null
        source "$KATALOG_PROJEKTU/lib/$plik.sh"
    done
}

# Przykładowy system do testów używania (tests/fixtures/uzywanie): katalog domowy z bazą KDE,
# historią, autostartem i skrótami, pliki .desktop w atrapie systemu, atrapy pacmana i flatpaka
# oraz programy git i htop w katalogu $BIN na początku PATH. Wołać po przygotuj_atrapy.
przygotuj_przyklad_uzywania() {
    local przyklad="$BATS_TEST_DIRNAME/fixtures/uzywanie"
    cp -R "$przyklad/dom/." "$HOME/"
    cp -R "$przyklad/system/." "$MIGRACJA_ROOT/"
    mkdir -p "$HOME/.local/share/kactivitymanagerd/resources"
    sqlite3 "$HOME/.local/share/kactivitymanagerd/resources/database" <"$przyklad/zdarzenia.sql"

    # Programy „zainstalowane” w atrapie: tylko te znajdzie command -v przed systemowymi.
    BIN="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$BIN"
    printf '#!/bin/sh\n' >"$BIN/git"
    printf '#!/bin/sh\n' >"$BIN/htop"
    chmod +x "$BIN/git" "$BIN/htop"
    export PATH="$BIN:$PATH"

    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/pacman" ATRAPA_FLATPAK_KATALOG="$BATS_TEST_TMPDIR/flatpak"
    cp -R "$przyklad/pacman" "$ATRAPA_PACMAN_KATALOG"
    cp -R "$przyklad/flatpak" "$ATRAPA_FLATPAK_KATALOG"
    export ATRAPA_CURL_KATALOG="$BATS_TEST_TMPDIR/curl"
    cp -R "$przyklad/curl" "$ATRAPA_CURL_KATALOG"
    sed "s|@ROOT@|$MIGRACJA_ROOT|; s|@BIN@|$BIN|" "$przyklad/pacman/wlasciciele.szablon" \
        >"$ATRAPA_PACMAN_KATALOG/wlasciciele"

    # Usługi: systemowe z nagranego systemctl, jedna usługa użytkownika włączona dowiązaniem.
    export ATRAPA_SYSTEMCTL_KATALOG="$BATS_TEST_TMPDIR/systemctl"
    mkdir -p "$ATRAPA_SYSTEMCTL_KATALOG" "$HOME/.config/systemd/user/default.target.wants"
    cp "$BATS_TEST_DIRNAME/fixtures/uslugi/lista-system" "$ATRAPA_SYSTEMCTL_KATALOG/"
    ln -s /usr/lib/systemd/user/syncthing.service \
        "$HOME/.config/systemd/user/default.target.wants/syncthing.service"
}
