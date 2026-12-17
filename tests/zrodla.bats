#!/usr/bin/env bats
# Testy lib/zrodla.sh: surowe listy paczek, Flatpaki i ich zdalne źródła, sprawdzanie AUR
# (atrapa curl) i pliki paczek spoza repo z pamięci podręcznej pacmana.

bats_require_minimum_version 1.5.0
load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib zrodla
    PRZYKLADY_ZRODLA="$PRZYKLADY/zrodla"
    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/atrapa-pacman"
    export ATRAPA_FLATPAK_KATALOG="$BATS_TEST_TMPDIR/atrapa-flatpak"
    export ATRAPA_CURL_KATALOG="$BATS_TEST_TMPDIR/atrapa-curl"
    cp -R "$PRZYKLADY_ZRODLA/pacman" "$ATRAPA_PACMAN_KATALOG"
    cp -R "$PRZYKLADY_ZRODLA/flatpak" "$ATRAPA_FLATPAK_KATALOG"
    cp -R "$PRZYKLADY_ZRODLA/curl" "$ATRAPA_CURL_KATALOG"
    WYNIK="$BATS_TEST_TMPDIR/wynik"
}

# Pamięć podręczna pacmana w atrapie systemu: dwa katalogi CacheDir z pacman.conf.
przygotuj_pamiec_podreczna() {
    cp -R "$PRZYKLADY_ZRODLA/system/." "$MIGRACJA_ROOT/"
    local pkg="$MIGRACJA_ROOT/var/cache/pacman/pkg" inny="$MIGRACJA_ROOT/var/cache/inny"
    mkdir -p "$pkg" "$inny"
    printf 'abcdef' >"$pkg/foo-1.0-1-x86_64.pkg.tar.zst"
    printf 'podpis' >"$pkg/foo-1.0-1-x86_64.pkg.tar.zst.sig"
    printf 'stara' >"$pkg/foo-0.9-1-x86_64.pkg.tar.zst"
    printf 'pułapka' >"$pkg/foo-bar-1.0-1-x86_64.pkg.tar.zst"
    printf 'abcd' >"$inny/stare-3:1.2-2-any.pkg.tar.xz"
}

# --- zrodla_surowe ---

@test "zrodla_surowe: zapisuje listy pacmana i flatpaka bez obróbki" {
    run zrodla_surowe "$WYNIK"
    [ "$status" -eq 0 ]
    diff "$WYNIK/pacman-Q.txt" "$PRZYKLADY_ZRODLA/pacman/Q"
    diff "$WYNIK/pacman-Qqe.txt" "$PRZYKLADY_ZRODLA/pacman/Qqe"
    diff "$WYNIK/pacman-Qqm.txt" "$PRZYKLADY_ZRODLA/pacman/Qqm"
    diff "$WYNIK/flatpak-list.txt" "$PRZYKLADY_ZRODLA/flatpak/lista-surowa"
    grep -qx 'list --columns=application,version,branch,installation,origin' "$ATRAPA_FLATPAK_KATALOG/wywolania"
}

@test "zrodla_surowe: bez komendy flatpak nie ma pliku flatpaka i nie ma błędu" {
    export ZRODLA_FLATPAK=brak-flatpaka-w-atrapie
    run zrodla_surowe "$WYNIK"
    [ "$status" -eq 0 ]
    [ -f "$WYNIK/pacman-Q.txt" ]
    [ ! -e "$WYNIK/flatpak-list.txt" ]
    [ ! -e "$ATRAPA_FLATPAK_KATALOG/wywolania" ]
}

@test "zrodla_surowe: błąd pacmana przerywa z kodem różnym od 0" {
    rm "$ATRAPA_PACMAN_KATALOG/Qqe"
    run zrodla_surowe "$WYNIK"
    [ "$status" -ne 0 ]
}

# --- zrodla_flatpaki ---

@test "zrodla_flatpaki: identyfikator, rodzaj instalacji i źródło" {
    run zrodla_flatpaki
    [ "$status" -eq 0 ]
    [ "$output" = "com.brave.Browser	system	flathub
org.example.Notatki	user	mojrepo" ]
    grep -qx 'list --app --columns=application,installation,origin' "$ATRAPA_FLATPAK_KATALOG/wywolania"
}

@test "zrodla_flatpaki: bez komendy flatpak pusto i kod 0" {
    export ZRODLA_FLATPAK=brak-flatpaka-w-atrapie
    run zrodla_flatpaki
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
}

# --- zrodla_flatpak_zdalne ---

@test "zrodla_flatpak_zdalne: nazwa, adres i system/user z pola opcji" {
    run zrodla_flatpak_zdalne
    [ "$status" -eq 0 ]
    [ "$output" = "flathub	https://dl.flathub.org/repo/	system
mojrepo	https://example.org/repo/	user
flathub-beta	https://dl.flathub.org/beta-repo/	system" ]
    grep -qx 'remotes --columns=name,url,options' "$ATRAPA_FLATPAK_KATALOG/wywolania"
}

@test "zrodla_flatpak_zdalne: bez komendy flatpak pusto i kod 0" {
    export ZRODLA_FLATPAK=brak-flatpaka-w-atrapie
    run zrodla_flatpak_zdalne
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
}

# --- zrodla_aur ---

@test "zrodla_aur: wypisuje tylko nazwy znane AUR, jedno zapytanie na wszystkie" {
    run zrodla_aur < <(printf 'mojeapp\nyay-bin\n\nfoo-bar\ngtk+3-git\n')
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | LC_ALL=C sort)" = "foo-bar
gtk+3-git
yay-bin" ]
    [ "$(wc -l <"$ATRAPA_CURL_KATALOG/wywolania")" -eq 1 ]
    grep -qF 'https://aur.archlinux.org/rpc/v5/info?arg[]=mojeapp&arg[]=yay-bin&arg[]=foo-bar&arg[]=gtk%2B3-git' \
        "$ATRAPA_CURL_KATALOG/wywolania"
}

@test "zrodla_aur: zapytania partiami po ZRODLA_AUR_PARTIA nazw" {
    export ZRODLA_AUR_PARTIA=2
    run zrodla_aur < <(printf 'a\nyay-bin\nb\nfoo-bar\nc\n')
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | LC_ALL=C sort)" = "foo-bar
yay-bin" ]
    [ "$(wc -l <"$ATRAPA_CURL_KATALOG/wywolania")" -eq 3 ]
    run grep -c 'arg\[\]=c$' "$ATRAPA_CURL_KATALOG/wywolania"
    [ "$output" = "1" ]
}

@test "zrodla_aur: puste wejście – bez zapytania, kod 0" {
    run zrodla_aur < <(printf '\n')
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    [ ! -e "$ATRAPA_CURL_KATALOG/wywolania" ]
}

@test "zrodla_aur: brak sieci – kod 2 i komunikat na stderr" {
    touch "$ATRAPA_CURL_KATALOG/brak-sieci"
    run --separate-stderr zrodla_aur < <(printf 'yay-bin\n')
    [ "$status" -eq 2 ]
    [ "$output" = "" ]
    [[ "$stderr" == *AUR* ]]
}

@test "atrapa curl: odmawia adresu innego niż aur.archlinux.org" {
    run curl -fsS 'https://example.org/rpc/v5/info?arg[]=a'
    [ "$status" -ne 0 ]
    [[ "$output" == *odmawiam* ]]
}

# --- zrodla_spoza_repo ---

@test "zrodla_spoza_repo: status AUR, plik w zainstalowanej wersji z CacheDir i rozmiar" {
    przygotuj_pamiec_podreczna
    run zrodla_spoza_repo "$WYNIK/paczki" < <(printf 'mojeapp\nfoo\nyay-bin\nstare\nfoo-bar\n')
    [ "$status" -eq 0 ]
    [ "$output" = "foo	1.0-1	brak_zrodla	foo-1.0-1-x86_64.pkg.tar.zst	6
foo-bar	2.0-3	aur	-	-
mojeapp	0.5-1	brak_zrodla	-	-
stare	3:1.2-2	brak_zrodla	stare-3:1.2-2-any.pkg.tar.xz	4
yay-bin	12.4.2-1	aur	-	-" ]
    [ "$(cd "$WYNIK/paczki" && LC_ALL=C ls)" = "foo-1.0-1-x86_64.pkg.tar.zst
stare-3:1.2-2-any.pkg.tar.xz" ]
    [ "$(cat "$WYNIK/paczki/foo-1.0-1-x86_64.pkg.tar.zst")" = "abcdef" ]
}

@test "zrodla_spoza_repo: bez pacman.conf szuka w domyślnym /var/cache/pacman/pkg" {
    przygotuj_pamiec_podreczna
    rm "$MIGRACJA_ROOT/etc/pacman.conf"
    run zrodla_spoza_repo "$WYNIK/paczki" < <(printf 'foo\nstare\n')
    [ "$status" -eq 0 ]
    [ "$output" = "foo	1.0-1	brak_zrodla	foo-1.0-1-x86_64.pkg.tar.zst	6
stare	3:1.2-2	brak_zrodla	-	-" ]
}

@test "zrodla_spoza_repo: nic do skopiowania – katalog paczek nie powstaje" {
    przygotuj_pamiec_podreczna
    run zrodla_spoza_repo "$WYNIK/paczki" < <(printf 'mojeapp\nyay-bin\n')
    [ "$status" -eq 0 ]
    [ ! -e "$WYNIK/paczki" ]
}

@test "zrodla_spoza_repo: AUR nieosiągalny – status nieznane, ostrzeżenie, pliki dalej kopiowane" {
    przygotuj_pamiec_podreczna
    touch "$ATRAPA_CURL_KATALOG/brak-sieci"
    run --separate-stderr zrodla_spoza_repo "$WYNIK/paczki" < <(printf 'foo\nyay-bin\n')
    [ "$status" -eq 0 ]
    [ "$output" = "foo	1.0-1	nieznane	foo-1.0-1-x86_64.pkg.tar.zst	6
yay-bin	12.4.2-1	nieznane	-	-" ]
    [[ "$stderr" == *AUR* ]]
    [ -f "$WYNIK/paczki/foo-1.0-1-x86_64.pkg.tar.zst" ]
}

@test "zrodla_spoza_repo: puste wejście – puste wyjście bez zapytań" {
    run zrodla_spoza_repo "$WYNIK/paczki" < <(printf '')
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    [ ! -e "$ATRAPA_CURL_KATALOG/wywolania" ]
}
