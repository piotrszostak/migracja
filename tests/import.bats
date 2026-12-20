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
    wczytaj_lib pacman zrodla wybor import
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

@test "import_raport: odznaczone w oknie wyboru źródła mają własną grupę po „już są”" {
    printf '# repo\tadres\n' >"$EKSPORT/repozytoria-dodatkowe.tsv"
    run import_raport "$EKSPORT" <<<$'firefox\t-\tjuz_jest\t-\nfloorp\textra\todznaczony\t-\nfloorp-bin\tAUR\todznaczony\t-'
    [ "$status" -eq 0 ]
    [ "$output" = $'Już są (1):\n  firefox\n\nOdznaczone (2) – nie będą instalowane:\n  floorp, floorp-bin' ]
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

# --- wybór źródła w parach zamiennik/oryginał ---

@test "import_pary: zamiennik z repo zaznaczony, oryginał odznaczony, bez par z zamiennikiem, który już jest" {
    run import_pary <"$PRZYKLADY/import/oczekiwane-zrodla.tsv"
    [ "$status" -eq 0 ]
    diff - <(printf '%s\n' "$output") <<'KONIEC'
Wybór źródła	floorp	[extra] zamiast floorp-bin	ON
Wybór źródła	floorp-bin	[AUR]	OFF
Wybór źródła	bottles	[extra] zamiast com.usebottles.bottles	ON
Wybór źródła	com.usebottles.bottles	[flatpak]	OFF
KONIEC
}

@test "import_pary: bez zamienników pusto" {
    run import_pary <<<$'obsidian\textra\tinstaluj\t-\nfirefox-bin\tAUR\tzamieniony\tfirefox\t-\nfirefox\t-\tjuz_jest\t-'
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "import_kolizje: para z zaznaczonymi obydwoma programami, każda w osobnej linii" {
    run import_kolizje "$PRZYKLADY/import/oczekiwane-zrodla.tsv" <<<$'floorp\nfloorp-bin\nbottles\ncom.usebottles.bottles'
    [ "$status" -eq 0 ]
    [ "$output" = $'floorp albo floorp-bin\nbottles albo com.usebottles.bottles' ]
}

@test "import_kolizje: po jednym z każdej pary albo żaden – pusto" {
    run import_kolizje "$PRZYKLADY/import/oczekiwane-zrodla.tsv" <<<$'floorp-bin'
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "import_zastosuj: wybór domyślny nie zmienia niczego" {
    run import_zastosuj "$PRZYKLADY/import/oczekiwane-zrodla.tsv" <<<$'floorp\nbottles'
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") "$PRZYKLADY/import/oczekiwane-zrodla.tsv"
}

@test "import_zastosuj: wybrany oryginał wraca do instalacji ze swoją uwagą, nie wybrane z pary są odznaczone" {
    run import_zastosuj "$PRZYKLADY/import/oczekiwane-zrodla.tsv" <<<$'floorp-bin'
    [ "$status" -eq 0 ]
    diff - <(printf '%s\n' "$output" | tail -n 5) <<'KONIEC'
floorp-bin	AUR	instaluj	-
floorp	extra	odznaczony	-
firefox-bin	AUR	zamieniony	firefox	-
com.usebottles.bottles	flatpak	odznaczony	-
bottles	extra	odznaczony	-
KONIEC
    [ "$(printf '%s\n' "$output" | head -n 14)" = "$(head -n 14 "$PRZYKLADY/import/oczekiwane-zrodla.tsv")" ]
}

@test "import_zastosuj: Flatpak wybrany zamiast paczki dostaje z powrotem zdalne źródło" {
    run import_zastosuj "$PRZYKLADY/import/oczekiwane-zrodla.tsv" <<<$'floorp\ncom.usebottles.bottles'
    [ "$status" -eq 0 ]
    [[ "$output" == *$'\ncom.usebottles.bottles\tflatpak\tinstaluj\tflathub/user\nbottles\textra\todznaczony\t-' ]]
}

# --- import_wybierz: okno par albo plik odpowiedzi ---

przygotuj_whiptail() {
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/atrapa-whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    ZRODLA="$PRZYKLADY/import/oczekiwane-zrodla.tsv"
}

@test "import_wybierz: bez par nie otwiera okna i nie zmienia źródeł" {
    przygotuj_whiptail
    printf 'obsidian\textra\tinstaluj\t-\n' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_wybierz "$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [ "$output" = $'obsidian\textra\tinstaluj\t-' ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

@test "import_wybierz: jedno okno z parami, wynik po zastosowaniu wyboru" {
    przygotuj_whiptail
    printf 'floorp-bin\nbottles\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.1"
    run --separate-stderr import_wybierz "$ZRODLA"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 1 ]
    grep -qx -- '--checklist' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qx 'Wybór źródła (1/1)' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    [[ "$output" == *$'\nfloorp-bin\tAUR\tinstaluj\t-\nfloorp\textra\todznaczony\t-\n'* ]]
    [[ "$output" == *$'\nbottles\textra\tinstaluj\tzamiennik za com.usebottles.bottles' ]]
}

@test "import_wybierz: oba programy z pary – komunikat i ponowne okno z ostatnim wyborem" {
    przygotuj_whiptail
    printf 'floorp\nfloorp-bin\nbottles\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.1"
    printf 'floorp-bin\nbottles\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.3"
    run --separate-stderr import_wybierz "$ZRODLA"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 3 ]
    grep -qx -- '--msgbox' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.2"
    grep -q 'floorp albo floorp-bin' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.2"
    # Ponowne okno: id, opis, stan po kolei – oba z kolizji zaznaczone, oryginał bottles nie.
    [ "$(grep -A2 -x 'floorp' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.3" | tail -n 1)" = ON ]
    [ "$(grep -A2 -x 'floorp-bin' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.3" | tail -n 1)" = ON ]
    [ "$(grep -A2 -x 'com.usebottles.bottles' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.3" | tail -n 1)" = OFF ]
    [[ "$output" == *$'\nfloorp-bin\tAUR\tinstaluj\t-\n'* ]]
}

@test "import_wybierz: anulowanie okna – kod 1, nic na wyjściu" {
    przygotuj_whiptail
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr import_wybierz "$ZRODLA"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"anulowany"* ]]
}

@test "import_wybierz: plik odpowiedzi zamiast okna" {
    przygotuj_whiptail
    printf '# wybór źródła\ncom.usebottles.bottles\nfloorp\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_wybierz "$ZRODLA" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 0 ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
    [[ "$output" == *$'\ncom.usebottles.bottles\tflatpak\tinstaluj\tflathub/user\nbottles\textra\todznaczony\t-' ]]
}

@test "import_wybierz: oba programy z pary w pliku odpowiedzi – kod 1 z nazwami" {
    przygotuj_whiptail
    printf 'floorp\nfloorp-bin\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_wybierz "$ZRODLA" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"floorp albo floorp-bin"* ]]
}

@test "import_wybierz: bez whiptail zostaje wybór domyślny z ostrzeżeniem" {
    przygotuj_whiptail
    export IMPORT_WHIPTAIL=brak-whiptail-w-atrapie
    run --separate-stderr import_wybierz "$ZRODLA"
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") "$ZRODLA"
    [[ "$stderr" == *"whiptail"* ]]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

# --- import_brak_repo: zatrzymanie, gdy nowy system nie ma repozytorium paczki ---

@test "import_brak_repo: bez paczek z brakiem repo nie otwiera okna, kod 0" {
    przygotuj_whiptail
    printf 'obsidian\textra\tinstaluj\t-\n' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_brak_repo "$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ -z "$stderr" ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

@test "import_brak_repo: okno tak/nie z repozytoriami i paczkami, „Kontynuuj bez nich” to kod 0" {
    przygotuj_whiptail
    run --separate-stderr import_brak_repo "$ZRODLA"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 1 ]
    local argumenty="$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qx -- '--yesno' "$argumenty"
    grep -qx 'Brak repozytorium' "$argumenty"
    [ "$(grep -A1 -x -- '--yes-button' "$argumenty" | tail -n 1)" = 'Kontynuuj bez nich' ]
    [ "$(grep -A1 -x -- '--no-button' "$argumenty" | tail -n 1)" = 'Przerwij' ]
    grep -q 'multilib: steam' "$argumenty"
    grep -q 'endeavouros: eos-narzedzie' "$argumenty"
    grep -q 'uruchom import ponownie' "$argumenty"
}

@test "import_brak_repo: paczki z tych samych repozytoriów w jednej linii, kilka repo przez „albo”" {
    przygotuj_whiptail
    printf '%s\n' $'steam\t-\tbrak_repo\tmultilib' $'wine\t-\tbrak_repo\tmultilib' \
        $'cos\t-\tbrak_repo\tmultilib,chaotic-aur' $'obsidian\textra\tinstaluj\t-' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_brak_repo "$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    grep -q 'multilib: steam, wine' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -q 'multilib albo chaotic-aur: cos' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    run ! grep -q 'obsidian' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
}

@test "import_brak_repo: „Przerwij” – kod 1, lista i polecenie na stderr" {
    przygotuj_whiptail
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr import_brak_repo "$ZRODLA"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"multilib: steam"* ]]
    [[ "$stderr" == *"uruchom import ponownie"* ]]
}

@test "import_brak_repo: plik odpowiedzi z @kontynuuj-bez-repo – kod 0 bez okna" {
    przygotuj_whiptail
    printf 'floorp\n  @kontynuuj-bez-repo  \n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_brak_repo "$ZRODLA" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 0 ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

@test "import_brak_repo: plik odpowiedzi bez @kontynuuj-bez-repo – kod 1 z podpowiedzią" {
    przygotuj_whiptail
    printf 'floorp\n# @kontynuuj-bez-repo\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_brak_repo "$ZRODLA" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 1 ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
    [[ "$stderr" == *"multilib: steam"* ]]
    [[ "$stderr" == *"@kontynuuj-bez-repo"* ]]
}

@test "import_brak_repo: bez whiptail ostrzeżenie z listą i dalej bez tych paczek" {
    przygotuj_whiptail
    export IMPORT_WHIPTAIL=brak-whiptail-w-atrapie
    run --separate-stderr import_brak_repo "$ZRODLA"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"multilib: steam"* ]]
    [[ "$stderr" == *"bez nich"* ]]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

@test "import_zrodla: z podaną bazą pyta pacmana o nią" {
    run --separate-stderr import_zrodla "$EKSPORT" "$BATS_TEST_TMPDIR/baza"
    [ "$status" -eq 0 ]
    grep -qx -- "-Sl --dbpath $BATS_TEST_TMPDIR/baza" "$ATRAPA_PACMAN_KATALOG/wywolania"
    grep -qx -- "-Q --dbpath $BATS_TEST_TMPDIR/baza" "$ATRAPA_PACMAN_KATALOG/wywolania"
}

# --- import_aktualizuj: sudo pacman -Syu za zgodą (pkt 8 planu) ---

przygotuj_sudo() {
    export ATRAPA_SUDO_KATALOG="$BATS_TEST_TMPDIR/atrapa-sudo"
    mkdir -p "$ATRAPA_SUDO_KATALOG"
}

@test "import_aktualizuj: okno tak/nie, „Aktualizuj” woła sudo pacman -Syu" {
    przygotuj_whiptail
    przygotuj_sudo
    run --separate-stderr import_aktualizuj
    [ "$status" -eq 0 ]
    local argumenty="$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qx -- '--yesno' "$argumenty"
    grep -qx 'Aktualizacja systemu' "$argumenty"
    [ "$(grep -A1 -x -- '--yes-button' "$argumenty" | tail -n 1)" = 'Aktualizuj' ]
    [ "$(grep -A1 -x -- '--no-button' "$argumenty" | tail -n 1)" = 'Przerwij' ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -Syu' ]
}

@test "import_aktualizuj: „Przerwij” – kod 1, bez pacmana" {
    przygotuj_whiptail
    przygotuj_sudo
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr import_aktualizuj
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"przerwany"* ]]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
    [ ! -e "$ATRAPA_PACMAN_KATALOG/wywolania" ]
}

@test "import_aktualizuj: plik odpowiedzi z @aktualizuj – bez okna, pacman z --noconfirm" {
    przygotuj_whiptail
    przygotuj_sudo
    printf 'floorp\n @aktualizuj \n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_aktualizuj "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 0 ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -Syu --noconfirm' ]
}

@test "import_aktualizuj: plik odpowiedzi bez @aktualizuj – kod 1 z podpowiedzią, bez pacmana" {
    przygotuj_whiptail
    przygotuj_sudo
    printf 'floorp\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_aktualizuj "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"@aktualizuj"* ]]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
}

@test "import_aktualizuj: nieudana aktualizacja – kod 1 z komunikatem" {
    przygotuj_whiptail
    przygotuj_sudo
    touch "$ATRAPA_PACMAN_KATALOG/Syu-blad"
    run --separate-stderr import_aktualizuj
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"aktualizacja systemu nie powiodła się"* ]]
}

@test "import_aktualizuj: bez whiptail pyta sam pacman (bez --noconfirm)" {
    przygotuj_whiptail
    przygotuj_sudo
    export IMPORT_WHIPTAIL=brak-whiptail-w-atrapie
    run --separate-stderr import_aktualizuj
    [ "$status" -eq 0 ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -Syu' ]
}

# --- import_instaluj_repo: paczki z repo jedną transakcją (pkt 8 planu) ---

@test "import_instaluj_repo: jedna transakcja repo/paczka tylko dla paczek z repo, stan zainstalowany" {
    przygotuj_whiptail
    przygotuj_sudo
    run --separate-stderr import_instaluj_repo "$ZRODLA"
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = \
        'pacman -S --needed extra/obsidian chaotic-aur/brave-bin cachyos-extra-v3/btop extra/htop extra/floorp extra/bottles' ]
    diff <(printf '%s\n' "$output") <(sed -E \
        's/^(obsidian|brave-bin|btop|htop|floorp|bottles)\t([^\t]*)\tinstaluj\t/\1\t\2\tzainstalowany\t/' "$ZRODLA")
}

@test "import_instaluj_repo: --noconfirm trafia do pacmana" {
    przygotuj_whiptail
    przygotuj_sudo
    printf 'htop\textra\tinstaluj\t-\n' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_repo "$BATS_TEST_TMPDIR/zrodla" --noconfirm
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -S --needed --noconfirm extra/htop' ]
}

@test "import_instaluj_repo: błąd transakcji – paczka po paczce, nieudana z komunikatem pacmana" {
    przygotuj_whiptail
    przygotuj_sudo
    printf '%s\n' $'obsidian\textra\tinstaluj\t-' $'htop\textra\tinstaluj\t-' $'btop\tcachyos-extra-v3\tinstaluj\t-' \
        >"$BATS_TEST_TMPDIR/zrodla"
    printf 'extra/htop\tfailed to commit transaction (conflicting files)\n' >"$ATRAPA_PACMAN_KATALOG/S-bledy"
    run --separate-stderr import_instaluj_repo "$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ATRAPA_SUDO_KATALOG/wywolania")" -eq 4 ]
    grep -qx 'pacman -S --needed extra/htop' "$ATRAPA_SUDO_KATALOG/wywolania"
    [ "$output" = "$(printf '%s\n' $'obsidian\textra\tzainstalowany\t-' \
        $'htop\textra\tnieudany\terror: failed to commit transaction (conflicting files)' \
        $'btop\tcachyos-extra-v3\tzainstalowany\t-')" ]
}

@test "import_instaluj_repo: bez paczek z repo nie woła pacmana, źródła bez zmian" {
    przygotuj_whiptail
    przygotuj_sudo
    printf '%s\n' $'aurowa\tAUR\tinstaluj\t-' $'firefox\t-\tjuz_jest\t-' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_repo "$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [ "$output" = "$(cat "$BATS_TEST_TMPDIR/zrodla")" ]
    [ "$stderr" = "" ]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
}

@test "import_instaluj_repo: z paczkami z repo pisze komunikat postępu na stderr" {
    przygotuj_whiptail
    przygotuj_sudo
    printf 'htop\textra\tinstaluj\t-\n' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_repo "$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [ "$stderr" = "Instaluję paczki z repozytoriów…" ]
}

# --- import_instaluj_pliki: paczki „brak źródła” z pliku w eksporcie (pkt 10 planu) ---

@test "import_instaluj_pliki: jedna transakcja pacman -U z plikami z paczki/, stan zainstalowany" {
    przygotuj_sudo
    run --separate-stderr import_instaluj_pliki "$PRZYKLADY/import/oczekiwane-zrodla.tsv" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = \
        "pacman -U --needed $EKSPORT/paczki/moja-1.0-1-x86_64.pkg.tar.zst" ]
    diff <(printf '%s\n' "$output") <(sed -E \
        's/^moja\tplik\tinstaluj\t/moja\tplik\tzainstalowany\t/' "$PRZYKLADY/import/oczekiwane-zrodla.tsv")
}

@test "import_instaluj_pliki: --noconfirm trafia do pacmana" {
    przygotuj_sudo
    printf 'moja\tplik\tinstaluj\tmoja-1.0-1-x86_64.pkg.tar.zst\n' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_pliki "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT" --noconfirm
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = \
        "pacman -U --needed --noconfirm $EKSPORT/paczki/moja-1.0-1-x86_64.pkg.tar.zst" ]
}

@test "import_instaluj_pliki: błąd transakcji – plik po pliku, nieudany z komunikatem pacmana" {
    przygotuj_sudo
    touch "$EKSPORT/paczki/druga-2-1-x86_64.pkg.tar.zst"
    printf '%s\n' $'moja\tplik\tinstaluj\tmoja-1.0-1-x86_64.pkg.tar.zst' \
        $'druga\tplik\tinstaluj\tdruga-2-1-x86_64.pkg.tar.zst' >"$BATS_TEST_TMPDIR/zrodla"
    printf '%s\tcould not satisfy dependencies\n' "$EKSPORT/paczki/druga-2-1-x86_64.pkg.tar.zst" \
        >"$ATRAPA_PACMAN_KATALOG/S-bledy"
    run --separate-stderr import_instaluj_pliki "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ATRAPA_SUDO_KATALOG/wywolania")" -eq 3 ]
    [ "$output" = "$(printf '%s\n' $'moja\tplik\tzainstalowany\tmoja-1.0-1-x86_64.pkg.tar.zst' \
        $'druga\tplik\tnieudany\terror: could not satisfy dependencies')" ]
}

@test "import_instaluj_pliki: bez paczek z pliku nie woła pacmana, źródła bez zmian" {
    przygotuj_sudo
    printf '%s\n' $'htop\textra\tinstaluj\t-' $'firefox\t-\tjuz_jest\t-' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_pliki "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = "$(cat "$BATS_TEST_TMPDIR/zrodla")" ]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
}

# --- raport po instalacji ---

@test "import_raport: zainstalowane ze źródłem i nieudane z komunikatem" {
    printf '%s\n' $'htop\textra\tzainstalowany\t-' $'btop\tcachyos-extra-v3\tzainstalowany\t-' \
        $'obsidian\textra\tnieudany\terror: conflicting files' >"$BATS_TEST_TMPDIR/zrodla"
    run import_raport "$EKSPORT" <"$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'Zainstalowane (2):\n  [extra]            htop\n  [cachyos-extra-v3] btop\n'* ]]
    [[ "$output" == *$'Nie zainstalowano (1):\n  obsidian [extra]: error: conflicting files'* ]]
}

# --- pomocnik AUR i instalacja z AUR (pkt 10 planu) ---

# Nowy system bez yay i paru (prawdziwe mogą być w /usr/bin, więc inne nazwy do szukania).
przygotuj_aur() {
    przygotuj_whiptail
    przygotuj_sudo
    export ATRAPA_YAY_KATALOG="$BATS_TEST_TMPDIR/atrapa-aur"
    export ATRAPA_GIT_KATALOG="$BATS_TEST_TMPDIR/atrapa-git"
    export ATRAPA_MAKEPKG_KATALOG="$BATS_TEST_TMPDIR/atrapa-makepkg"
    mkdir -p "$ATRAPA_YAY_KATALOG" "$ATRAPA_GIT_KATALOG" "$ATRAPA_MAKEPKG_KATALOG"
    export IMPORT_POMOCNICY_AUR="brak-yay brak-paru"
    ROBOCZY="$BATS_TEST_TMPDIR/roboczy"
    mkdir -p "$ROBOCZY"
    printf '@zbuduj-yay\n' >"$BATS_TEST_TMPDIR/zbuduj"
}

@test "import_pomocnik_aur: zainstalowany yay – bez instalowania czegokolwiek" {
    przygotuj_aur
    export IMPORT_POMOCNICY_AUR="yay paru"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = yay ]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
    [ ! -e "$ATRAPA_GIT_KATALOG/wywolania" ]
}

@test "import_pomocnik_aur: zainstalowany tylko paru – paru" {
    przygotuj_aur
    export IMPORT_POMOCNICY_AUR="brak-yay paru"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = paru ]
}

@test "import_pomocnik_aur: yay z najlepszego repozytorium, przed paru" {
    przygotuj_aur
    printf '%s\n' 'chaotic-aur yay 12.4.2-1' 'cachyos paru 2.1.0-1' 'cachyos yay 12.4.2-1' \
        >>"$ATRAPA_PACMAN_KATALOG/Sl"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = yay ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -S --needed cachyos/yay' ]
    [ ! -e "$ATRAPA_GIT_KATALOG/wywolania" ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

@test "import_pomocnik_aur: w repozytorium tylko paru – paru, z plikiem odpowiedzi --noconfirm" {
    przygotuj_aur
    printf 'cachyos paru 2.1.0-1\n' >>"$ATRAPA_PACMAN_KATALOG/Sl"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY" "$BATS_TEST_TMPDIR/zbuduj"
    [ "$status" -eq 0 ]
    [ "$output" = paru ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -S --needed --noconfirm cachyos/paru' ]
}

@test "import_pomocnik_aur: brak w repozytoriach – okno z PKGBUILD, „Zbuduj” buduje yay-bin" {
    przygotuj_aur
    printf 'pkgname=yay-bin\nsource=("https://github.com/Jguer/yay/releases/yay.tar.gz")\n' \
        >"$ATRAPA_GIT_KATALOG/PKGBUILD"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = yay ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -S --needed git base-devel' ]
    [ "$(cat "$ATRAPA_GIT_KATALOG/wywolania")" = \
        "clone --depth 1 https://aur.archlinux.org/yay-bin.git $ROBOCZY/yay-bin" ]
    local argumenty="$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qx 'Budowa yay' "$argumenty"
    grep -qF 'source=("https://github.com/Jguer/yay/releases/yay.tar.gz")' "$argumenty"
    [ "$(grep -A1 -x -- '--yes-button' "$argumenty" | tail -n 1)" = 'Zbuduj' ]
    [ "$(grep -A1 -x -- '--no-button' "$argumenty" | tail -n 1)" = 'Pomiń AUR' ]
    [ "$(cat "$ATRAPA_MAKEPKG_KATALOG/wywolania")" = "-D $ROBOCZY/yay-bin -si --needed" ]
}

@test "import_pomocnik_aur: „Pomiń AUR” – kod 1 z komunikatem, bez budowania" {
    przygotuj_aur
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"bez pomocnika AUR"* ]]
    [ ! -e "$ATRAPA_MAKEPKG_KATALOG/wywolania" ]
}

@test "import_pomocnik_aur: plik odpowiedzi z @zbuduj-yay – bez okna, wszystko z --noconfirm" {
    przygotuj_aur
    run --separate-stderr import_pomocnik_aur "$ROBOCZY" "$BATS_TEST_TMPDIR/zbuduj"
    [ "$status" -eq 0 ]
    [ "$output" = yay ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
    [ "$(cat "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -S --needed --noconfirm git base-devel' ]
    [ "$(cat "$ATRAPA_MAKEPKG_KATALOG/wywolania")" = "-D $ROBOCZY/yay-bin -si --needed --noconfirm" ]
}

@test "import_pomocnik_aur: plik odpowiedzi bez @zbuduj-yay – kod 1 z podpowiedzią, nic nie instaluje" {
    przygotuj_aur
    printf 'floorp\n' >"$BATS_TEST_TMPDIR/odpowiedzi"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY" "$BATS_TEST_TMPDIR/odpowiedzi"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"@zbuduj-yay"* ]]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
    [ ! -e "$ATRAPA_GIT_KATALOG/wywolania" ]
}

@test "import_pomocnik_aur: bez whiptail PKGBUILD na ekranie, zgodę daje się w pytaniu makepkg" {
    przygotuj_aur
    export IMPORT_WHIPTAIL=brak-whiptail-w-atrapie
    run --separate-stderr import_pomocnik_aur "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = yay ]
    [[ "$stderr" == *"pkgname=yay-bin"* ]]
    [ "$(cat "$ATRAPA_MAKEPKG_KATALOG/wywolania")" = "-D $ROBOCZY/yay-bin -si --needed" ]
}

@test "import_pomocnik_aur: nieudane pobranie PKGBUILD – kod 1, bez budowania" {
    przygotuj_aur
    touch "$ATRAPA_GIT_KATALOG/blad"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY" "$BATS_TEST_TMPDIR/zbuduj"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"nie udało się zbudować yay"* ]]
    [ ! -e "$ATRAPA_MAKEPKG_KATALOG/wywolania" ]
}

@test "import_pomocnik_aur: nieudana budowa – kod 1 z komunikatem" {
    przygotuj_aur
    touch "$ATRAPA_MAKEPKG_KATALOG/blad"
    run --separate-stderr import_pomocnik_aur "$ROBOCZY" "$BATS_TEST_TMPDIR/zbuduj"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"nie udało się zbudować yay"* ]]
}

@test "import_instaluj_aur: jedna transakcja pomocnikiem tylko dla paczek z AUR, stan zainstalowany" {
    przygotuj_aur
    export IMPORT_POMOCNICY_AUR="yay paru"
    run --separate-stderr import_instaluj_aur "$ZRODLA" "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_YAY_KATALOG/wywolania")" = 'yay -S --needed --aur aurowa usunieta' ]
    diff <(printf '%s\n' "$output") <(sed -E \
        's/^(aurowa|usunieta)\tAUR\tinstaluj\t/\1\tAUR\tzainstalowany\t/' "$ZRODLA")
}

@test "import_instaluj_aur: z plikiem odpowiedzi pomocnik dostaje --noconfirm" {
    przygotuj_aur
    export IMPORT_POMOCNICY_AUR="yay paru"
    printf 'aurowa\tAUR\tinstaluj\t-\n' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_aur "$BATS_TEST_TMPDIR/zrodla" "$ROBOCZY" "$BATS_TEST_TMPDIR/zbuduj"
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_YAY_KATALOG/wywolania")" = 'yay -S --needed --aur --noconfirm aurowa' ]
}

@test "import_instaluj_aur: błąd transakcji – paczka po paczce, nieudana z komunikatem pomocnika" {
    przygotuj_aur
    export IMPORT_POMOCNICY_AUR="yay paru"
    printf '%s\n' $'aurowa\tAUR\tinstaluj\t-' $'usunieta\tAUR\tinstaluj\t-' >"$BATS_TEST_TMPDIR/zrodla"
    printf 'usunieta\tcould not find all required packages\n' >"$ATRAPA_YAY_KATALOG/S-bledy"
    run --separate-stderr import_instaluj_aur "$BATS_TEST_TMPDIR/zrodla" "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ATRAPA_YAY_KATALOG/wywolania")" -eq 3 ]
    [ "$output" = "$(printf '%s\n' $'aurowa\tAUR\tzainstalowany\t-' \
        $'usunieta\tAUR\tnieudany\t-> error: could not find all required packages')" ]
}

@test "import_instaluj_aur: bez paczek z AUR nie szuka pomocnika, źródła bez zmian" {
    przygotuj_aur
    printf '%s\n' $'htop\textra\tzainstalowany\t-' $'moja\tplik\tinstaluj\tmoja.pkg' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_aur "$BATS_TEST_TMPDIR/zrodla" "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = "$(cat "$BATS_TEST_TMPDIR/zrodla")" ]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
}

@test "import_instaluj_aur: bez pomocnika paczki z AUR trafiają do nieudanych" {
    przygotuj_aur
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    printf '%s\n' $'aurowa\tAUR\tinstaluj\t-' $'htop\textra\tzainstalowany\t-' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_aur "$BATS_TEST_TMPDIR/zrodla" "$ROBOCZY"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' $'aurowa\tAUR\tnieudany\tbrak pomocnika AUR (yay albo paru)' \
        $'htop\textra\tzainstalowany\t-')" ]
    [ ! -e "$ATRAPA_YAY_KATALOG/wywolania" ]
}

# --- import_instaluj_flatpak: Flatpaki z dodaniem brakującego źródła (pkt 11 planu) ---

# Dwa Flatpaki użytkownika z flathub i jeden systemowy; paczka z repo bez zmian.
przygotuj_flatpaki() {
    printf '%s\n' $'com.brave.Browser\tflatpak\tinstaluj\tflathub/user' \
        $'org.kde.kdenlive\tflatpak\tinstaluj\tflathub/user' \
        $'org.gimp.GIMP\tflatpak\tinstaluj\tflathub/system' \
        $'htop\textra\tzainstalowany\t-' >"$BATS_TEST_TMPDIR/zrodla"
}

@test "import_instaluj_flatpak: źródła już są – po jednym install z rodzajem instalacji, stan zainstalowany" {
    przygotuj_flatpaki
    printf '%s\n' $'flathub\thttps://dl.flathub.org/repo/\tuser' $'flathub\thttps://dl.flathub.org/repo/\tsystem' \
        >"$ATRAPA_FLATPAK_KATALOG/zdalne"
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(grep -v '^remotes ' "$ATRAPA_FLATPAK_KATALOG/wywolania")" = "$(printf '%s\n' \
        'install --user flathub com.brave.Browser' 'install --user flathub org.kde.kdenlive' \
        'install --system flathub org.gimp.GIMP')" ]
    [ "$output" = "$(printf '%s\n' $'com.brave.Browser\tflatpak\tzainstalowany\tflathub/user' \
        $'org.kde.kdenlive\tflatpak\tzainstalowany\tflathub/user' \
        $'org.gimp.GIMP\tflatpak\tzainstalowany\tflathub/system' $'htop\textra\tzainstalowany\t-')" ]
}

@test "import_instaluj_flatpak: brakujące źródło dodaje raz, z adresem z eksportu; z --noconfirm install -y" {
    przygotuj_flatpaki
    printf 'flathub\thttps://dl.flathub.org/repo/\tsystem\n' >"$ATRAPA_FLATPAK_KATALOG/zdalne"
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT" --noconfirm
    [ "$status" -eq 0 ]
    [ "$(grep -v '^remotes ' "$ATRAPA_FLATPAK_KATALOG/wywolania")" = "$(printf '%s\n' \
        'remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/' \
        'install --user -y flathub com.brave.Browser' 'install --user -y flathub org.kde.kdenlive' \
        'install --system -y flathub org.gimp.GIMP')" ]
    [[ "$output" == *$'org.kde.kdenlive\tflatpak\tzainstalowany\tflathub/user'* ]]
}

@test "import_instaluj_flatpak: nieudane dodanie źródła – jego Flatpaki nieudane z komunikatem, reszta dalej" {
    przygotuj_flatpaki
    printf 'flathub\thttps://dl.flathub.org/repo/\tsystem\n' >"$ATRAPA_FLATPAK_KATALOG/zdalne"
    touch "$ATRAPA_FLATPAK_KATALOG/remote-add-blad"
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(grep -c '^remote-add ' "$ATRAPA_FLATPAK_KATALOG/wywolania")" -eq 1 ]
    [[ "$output" == *$'com.brave.Browser\tflatpak\tnieudany\tnie udało się dodać źródła flathub (user): error: Unable to load summary from remote flathub: Could not resolve hostname'* ]]
    [[ "$output" == *$'org.kde.kdenlive\tflatpak\tnieudany\tnie udało się dodać źródła flathub (user)'* ]]
    [[ "$output" == *$'org.gimp.GIMP\tflatpak\tzainstalowany\tflathub/system'* ]]
    run ! grep -q '^install --user' "$ATRAPA_FLATPAK_KATALOG/wywolania"
}

@test "import_instaluj_flatpak: źródła brak w eksporcie albo nieznane – nieudany z uwagą, bez remote-add" {
    printf '%s\n' $'com.example.App\tflatpak\tinstaluj\tinne/user' $'com.example.Bez\tflatpak\tinstaluj\t-' \
        >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' \
        $'com.example.App\tflatpak\tnieudany\tbrak adresu źródła inne (user) w eksporcie' \
        $'com.example.Bez\tflatpak\tnieudany\tnieznane źródło Flatpaka')" ]
    run ! grep -q '^remote-add \|^install ' "$ATRAPA_FLATPAK_KATALOG/wywolania"
}

@test "import_instaluj_flatpak: błąd instalacji jednego – nieudany z komunikatem flatpaka" {
    przygotuj_flatpaki
    printf '%s\n' $'flathub\thttps://dl.flathub.org/repo/\tuser' $'flathub\thttps://dl.flathub.org/repo/\tsystem' \
        >"$ATRAPA_FLATPAK_KATALOG/zdalne"
    printf 'org.kde.kdenlive\tNo remote refs found for org.kde.kdenlive\n' >"$ATRAPA_FLATPAK_KATALOG/install-bledy"
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'org.kde.kdenlive\tflatpak\tnieudany\terror: No remote refs found for org.kde.kdenlive'* ]]
    [[ "$output" == *$'com.brave.Browser\tflatpak\tzainstalowany\t'* ]]
}

@test "import_instaluj_flatpak: bez programu flatpak – Flatpaki nieudane z podpowiedzią" {
    przygotuj_flatpaki
    export ZRODLA_FLATPAK=brak-flatpak
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'com.brave.Browser\tflatpak\tnieudany\tbrak programu flatpak: zainstaluj paczkę flatpak i uruchom import ponownie'* ]]
    [[ "$output" == *$'htop\textra\tzainstalowany\t-'* ]]
}

@test "import_instaluj_flatpak: bez Flatpaków nie woła flatpaka, źródła bez zmian" {
    printf '%s\n' $'htop\textra\tinstaluj\t-' $'firefox\t-\tjuz_jest\t-' >"$BATS_TEST_TMPDIR/zrodla"
    run --separate-stderr import_instaluj_flatpak "$BATS_TEST_TMPDIR/zrodla" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = "$(cat "$BATS_TEST_TMPDIR/zrodla")" ]
    [ ! -e "$ATRAPA_FLATPAK_KATALOG/wywolania" ]
}

# --- lista końcowa: dane Flatpaka na nowym systemie (pkt 9, 12 planu) ---

@test "import_raport: zamieniony Flatpak z istniejącym ~/.var/app/<id> – ostrzeżenie na końcu listy" {
    mkdir -p "$HOME/.var/app/com.usebottles.bottles"
    printf '%s\n' $'com.usebottles.bottles\tflatpak\tzamieniony\tbottles\tflathub/user' \
        $'bottles\textra\tzainstalowany\tzamiennik za com.usebottles.bottles' \
        $'com.obs.Studio\tflatpak\tzamieniony\tobs-studio\tflathub/user' \
        $'obs-studio\textra\tzainstalowany\tzamiennik za com.obs.Studio' >"$BATS_TEST_TMPDIR/zrodla"
    run import_raport "$EKSPORT" <"$BATS_TEST_TMPDIR/zrodla"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'Dane Flatpaka na tym systemie (1) – paczka ich nie użyje, przenieś je ręcznie:\n  ~/.var/app/com.usebottles.bottles → bottles' ]]
}
