#!/usr/bin/env bats
# Testy lib/import.sh: odczyt katalogu eksportu i rozpoznanie, skąd instalować każdy wybrany
# program na nowym systemie (pkt 8, 10 planu). Nowy system to atrapy pacmana, flatpaka, curla
# i pacman.conf w atrapie systemu.

bats_require_minimum_version 1.5.0
load helper

setup() {
    przygotuj_atrapy
    # Raport łamie linie po znakach, nie bajtach (pułapka z CLAUDE.md).
    export LC_ALL=C.UTF-8
    wczytaj_lib pacman zrodla import
    local nowy="$PRZYKLADY/import/nowy"
    EKSPORT="$BATS_TEST_TMPDIR/eksport"
    cp -R "$PRZYKLADY/import/eksport" "$EKSPORT"
    cp -R "$nowy/system/." "$MIGRACJA_ROOT/"
    export ATRAPA_PACMAN_KATALOG="$BATS_TEST_TMPDIR/atrapa-pacman"
    export ATRAPA_FLATPAK_KATALOG="$BATS_TEST_TMPDIR/atrapa-flatpak"
    export ATRAPA_CURL_KATALOG="$BATS_TEST_TMPDIR/atrapa-curl"
    cp -R "$nowy/pacman" "$ATRAPA_PACMAN_KATALOG"
    cp -R "$nowy/flatpak" "$ATRAPA_FLATPAK_KATALOG"
    cp -R "$nowy/curl" "$ATRAPA_CURL_KATALOG"
}

# --- import_sprawdz_eksport ---

@test "import_sprawdz_eksport: przyjmuje eksport w wersji 1" {
    run import_sprawdz_eksport "$EKSPORT"
    [ "$status" -eq 0 ]
}

@test "import_sprawdz_eksport: katalog bez pliku wersja to nie eksport" {
    rm "$EKSPORT/wersja"
    run import_sprawdz_eksport "$EKSPORT"
    [ "$status" -ne 0 ]
    [[ "$output" == *"nie jest gotowym eksportem"* ]]
}

@test "import_sprawdz_eksport: nowsza wersja formatu kończy się komunikatem" {
    echo 2 >"$EKSPORT/wersja"
    run import_sprawdz_eksport "$EKSPORT"
    [ "$status" -ne 0 ]
    [[ "$output" == *"wersji 2"* ]]
}

# --- import_zrodla ---

@test "import_zrodla: źródło, stan i uwaga każdego wybranego programu w kolejności wyboru" {
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") "$PRZYKLADY/import/oczekiwane-zrodla.tsv"
}

@test "import_zrodla: o AUR pyta raz, zbiorczo, tylko o paczki bez repo na nowym systemie" {
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ATRAPA_CURL_KATALOG/wywolania")" -eq 1 ]
    grep -qx 'https://aur.archlinux.org/rpc/v5/info?arg\[\]=moja&arg\[\]=zaginiona&arg\[\]=aurowa&arg\[\]=usunieta&arg\[\]=floorp-bin&arg\[\]=firefox-bin' \
        "$ATRAPA_CURL_KATALOG/wywolania"
}

@test "import_zrodla: bez sieci paczka z pliku zostaje, reszta to brak źródła z uwagą" {
    touch "$ATRAPA_CURL_KATALOG/brak-sieci"
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'moja\tplik\tinstaluj\tmoja-1.0-1-x86_64.pkg.tar.zst'* ]]
    [[ "$output" == *$'aurowa\t-\tbrak_zrodla\tAUR nieosiągalny'* ]]
    [[ "$output" == *$'usunieta\t-\tbrak_zrodla\tAUR nieosiągalny'* ]]
    [[ "$stderr" == *"AUR"* ]]
}

@test "import_zrodla: plik paczki wpisany w eksporcie, ale nieobecny w paczki/, to brak źródła" {
    rm "$EKSPORT/paczki/moja-1.0-1-x86_64.pkg.tar.zst"
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'moja\t-\tbrak_zrodla\t-'* ]]
}

@test "import_zrodla: bez nic do sprawdzenia w AUR nie pyta sieci" {
    printf '# wybór\nobsidian\nfirefox\n' >"$EKSPORT/wybor.txt"
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -eq 0 ]
    [ ! -e "$ATRAPA_CURL_KATALOG/wywolania" ]
}

@test "import_zrodla: bez komendy flatpak Flatpaki nie są uznane za zainstalowane" {
    export ZRODLA_FLATPAK=brak-flatpaka-w-atrapie
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'org.gimp.GIMP\tflatpak\tinstaluj\tflathub/system'* ]]
}

@test "import_zrodla: błąd pacmana przerywa z kodem różnym od 0" {
    rm "$ATRAPA_PACMAN_KATALOG/Sl"
    run --separate-stderr import_zrodla "$EKSPORT"
    [ "$status" -ne 0 ]
}

# --- import_raport ---

@test "import_raport: grupy z liczbami, źródło przy każdej paczce, repo dodatkowe na końcu" {
    import_zrodla "$EKSPORT" 2>/dev/null >"$BATS_TEST_TMPDIR/zrodla"
    run import_raport "$EKSPORT" <"$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    diff - <(printf '%s\n' "$output") <<'KONIEC'
Do zainstalowania (10):
  [extra]            obsidian
  [chaotic-aur]      brave-bin
  [cachyos-extra-v3] btop
  [extra]            htop
  [plik]             moja (moja-1.0-1-x86_64.pkg.tar.zst)
  [AUR]              aurowa
  [AUR]              usunieta
  [flatpak]          com.brave.Browser (flathub/user)
  [extra]            floorp (zamiennik za floorp-bin)
  [extra]            bottles (zamiennik za com.usebottles.bottles)

Zamienniki (3) – zamiast wersji z AUR albo Flatpaka paczka z repozytorium:
  floorp-bin [AUR] → floorp [extra]
  firefox-bin [AUR] → firefox (już jest)
  com.usebottles.bottles [flatpak] → bottles [extra]
    uwaga: dane z ~/.var/app/com.usebottles.bottles nie przejdą same; paczka
    trzyma je w ~/.config albo ~/.local/share

Już są (2):
  firefox, org.gimp.GIMP

Brak repozytorium (2) – włącz albo dodaj repozytorium, potem uruchom import ponownie:
  steam (multilib)
  eos-narzedzie (endeavouros)

Brak źródła (2):
  zaginiona
  nieznana (brak w programy.tsv)

Repozytoria dodatkowe ze starego systemu (do ręcznego dodania w pacman.conf):
  chaotic-aur  /etc/pacman.d/chaotic-mirrorlist
KONIEC
}

@test "import_raport: pustych grup nie wypisuje" {
    printf '# repo\tadres\n' >"$EKSPORT/repozytoria-dodatkowe.tsv"
    run import_raport "$EKSPORT" <<<$'firefox\t-\tjuz_jest\t-'
    [ "$status" -eq 0 ]
    [ "$output" = $'Już są (1):\n  firefox' ]
}

@test "import_raport: długą listę „już są” łamie do 78 znaków" {
    local i
    for i in $(seq 1 30); do printf 'paczka-%02d\t-\tjuz_jest\t-\n' "$i"; done >"$BATS_TEST_TMPDIR/zrodla"
    run import_raport "$EKSPORT" <"$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [ "$(awk 'length > 78' <<<"$output" | wc -l)" -eq 0 ]
    [ "$(grep -c '^  paczka-' <<<"$output")" -ge 4 ]
}

# --- import_baza_tymczasowa ---

@test "import_baza_tymczasowa: odświeża bazę w katalogu tymczasowym z dowiązaniem do lokalnej" {
    run --separate-stderr import_baza_tymczasowa "$BATS_TEST_TMPDIR/tmp"
    [ "$status" -eq 0 ]
    [ "$output" = "$BATS_TEST_TMPDIR/tmp/baza" ]
    [ "$(readlink "$output/local")" = "$MIGRACJA_ROOT/var/lib/pacman/local" ]
    grep -qx -- "-Sy --disable-sandbox --dbpath $output --logfile /dev/null" "$ATRAPA_PACMAN_KATALOG/wywolania"
}

@test "import_baza_tymczasowa: bez fakeroot ostrzega i nie odświeża niczego" {
    export IMPORT_FAKEROOT=brak-fakeroot-w-atrapie
    run --separate-stderr import_baza_tymczasowa "$BATS_TEST_TMPDIR/tmp"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"fakeroot"*"systemow"* ]]
    [ ! -e "$ATRAPA_PACMAN_KATALOG/wywolania" ]
}

@test "import_baza_tymczasowa: nieudane odświeżenie (brak sieci) ostrzega i zwraca 1" {
    touch "$ATRAPA_PACMAN_KATALOG/Sy-blad"
    run --separate-stderr import_baza_tymczasowa "$BATS_TEST_TMPDIR/tmp"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"systemow"* ]]
}

@test "import_zrodla: z podaną bazą pyta pacmana o nią" {
    run --separate-stderr import_zrodla "$EKSPORT" "$BATS_TEST_TMPDIR/baza"
    [ "$status" -eq 0 ]
    grep -qx -- "-Sl --dbpath $BATS_TEST_TMPDIR/baza" "$ATRAPA_PACMAN_KATALOG/wywolania"
    grep -qx -- "-Q --dbpath $BATS_TEST_TMPDIR/baza" "$ATRAPA_PACMAN_KATALOG/wywolania"
}
