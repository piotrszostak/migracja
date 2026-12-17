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
