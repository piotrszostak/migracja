#!/usr/bin/env bats
# Testy skryptu bin/migracja: tryb eksport na przykładowym systemie z atrap.

bats_require_minimum_version 1.5.0

load helper

setup() {
    przygotuj_atrapy
    przygotuj_przyklad_uzywania
    export TZ=UTC LC_ALL=C.UTF-8
    EKSPORT="$BATS_TEST_TMPDIR/eksport"
    ODPOWIEDZI="$BATS_TEST_TMPDIR/odpowiedzi"
    printf '# wybór do testów\nfloorp\ngwenview\n  htop  \ncom.brave.Browser\n' >"$ODPOWIEDZI"
}

@test "eksport: raport w terminalu i ten sam w pliku raport.txt" {
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ -f "$EKSPORT/raport.txt" ]
    diff <(printf '%s\n' "$output") "$EKSPORT/raport.txt"
}

@test "eksport: ranking na przykładzie – używane, nieużywane, bez śladów, systemowe" {
    run "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    diff - "$EKSPORT/raport.txt" <<'EOF2'
RAPORT UŻYWANIA PROGRAMÓW
Dane KDE (uruchomienia i otwarte pliki) od 2026-07-25.
Terminal: liczba różnych linii historii fish i bash (przybliżenie).
Wynik (0–2) służy tylko do kolejności: KDE i terminal, każde względem lidera.

== Internet ==
Używane (2):
   1. floorp                     wynik 1.00  KDE 3     terminal 0     ostatnio 2026-08-17
   2. syncthing                  wynik 0.00  KDE 0     terminal 0     ostatnio brak  · na pewno: autostart
Nieużywane (1):
   -  com.brave.Browser [flatpak] KDE 0     terminal 1     ostatnio 2026-08-17

== Grafika ==
Używane (1):
   1. gwenview                   wynik 1.00  KDE 3     terminal 0     ostatnio 2026-08-17

== System ==
Używane (1):
   1. alacritty                  wynik 0.00  KDE 0     terminal 0     ostatnio brak  · na pewno: skrót Meta+Return

== Terminal ==
Używane (1):
   1. git                        wynik 1.00  KDE 0     terminal 2     ostatnio 2026-08-17

== Bez śladów użycia (3, domyślnie zaznaczone) ==
htop, kcalc, pipewire

== Paczki systemowe, pominięte (1) ==
linux

== Środowisko pulpitu Plasma, pominięte (1) ==
Na nowym systemie z Plasmą już będą. W nawiasie ostatnie użycie.
plasma-desktop

== Do wglądu ==
Programy z bazy KDE bez pliku .desktop (pominięte):
   /usr/lib/xdg-desktop-portal-kde (1)
Komendy z historii bez programu (np. funkcje fisha):
   mojafunkcja (1)

== Skróty KDE i Krohnkite ==
Zmienione skróty do ustawienia ręcznie: 1 (lista w pliku skroty-do-ustawienia.txt).
Skróty do programów, których już nie ma (pominięte):
   rofi.desktop: Meta+R
Krohnkite: nie znaleziono.
EOF2
}

@test "eksport: skróty KDE i Krohnkite w katalogu eksportu" {
    cp -R "$PRZYKLADY/krohnkite/dom/." "$HOME/"
    printf '\n[services][WebApp-poczta.desktop]\n_launch=Meta+P\n' >>"$HOME/.config/kglobalshortcutsrc"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"skroty-do-ustawienia.txt"* ]]
    T=$'\t'
    diff - "$EKSPORT/skroty.tsv" <<EOF2
# rodzaj${T}komponent${T}grupa${T}akcja${T}opis${T}obecne${T}domyslne${T}dodane${T}odebrane${T}paczka
program${T}Alacritty.desktop${T}Alacritty${T}_launch${T}-${T}Meta+Return${T}-${T}Meta+Return${T}-${T}alacritty
brak_programu${T}rofi.desktop${T}-${T}_launch${T}-${T}Meta+R${T}-${T}-${T}-${T}-
wlasny${T}WebApp-poczta.desktop${T}-${T}_launch${T}-${T}Meta+P${T}-${T}-${T}-${T}-
EOF2
    grep -qxF "[ ] Program Alacritty — dodaj Meta+Return" "$EKSPORT/skroty-do-ustawienia.txt"
    grep -qF "systemsettings kcm_keys" "$EKSPORT/skroty-do-ustawienia.txt"
    [ "$(cat "$EKSPORT/krohnkite-wersja")" = 0.9.8.5 ]
    [ "$(head -1 "$EKSPORT/krohnkite.tsv")" = "# klucz${T}wartosc" ]
    grep -qxF "screenGapBottom${T}8" "$EKSPORT/krohnkite.tsv"
    [ "$(grep -vc '^#' "$EKSPORT/krohnkite.tsv")" -eq 4 ]
    grep -qxF "Krohnkite: wersja 0.9.8.5, ustawień do przeniesienia: 4." "$EKSPORT/raport.txt"
    grep -qxF "Skróty do własnych programów (poza zakresem, pominięte):" "$EKSPORT/raport.txt"
    grep -qxF "   WebApp-poczta.desktop: Meta+P" "$EKSPORT/raport.txt"
    run ! grep -q "rofi" "$EKSPORT/skroty-do-ustawienia.txt"
}

@test "eksport: bez pliku skrótów i Krohnkite – pusta lista i informacja w raporcie" {
    rm "$HOME/.config/kglobalshortcutsrc"
    printf '[Script-krohnkite]\nscreenGapTop=4\n' >"$HOME/.config/kwinrc"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(grep -vc '^#' "$EKSPORT/skroty.tsv")" -eq 0 ]
    grep -qxF "Brak zmienionych skrótów." "$EKSPORT/skroty-do-ustawienia.txt"
    [ "$(cat "$EKSPORT/krohnkite-wersja")" = - ]
    grep -qxF "Brak pliku skrótów KDE (~/.config/kglobalshortcutsrc): skróty nie zostały zapisane." "$EKSPORT/raport.txt"
    grep -qxF "Krohnkite: nie znaleziono skryptu; ustawienia z kwinrc zapisane: 1." "$EKSPORT/raport.txt"
}

@test "eksport: bez katalogu docelowego kończy się podpowiedzią i kodem 2" {
    run "$KATALOG_PROJEKTU/bin/migracja" eksport
    [ "$status" -eq 2 ]
    [[ "$output" == *"Użycie:"* ]]
}

@test "eksport: odmawia pracy jako root" {
    mkdir -p "$BATS_TEST_TMPDIR/udawany-root"
    # shellcheck disable=SC2016 # treść skryptu, $1 i $@ mają się nie rozwijać
    printf '#!/bin/sh\n[ "$1" = -u ] && echo 0 || exec /usr/bin/id "$@"\n' >"$BATS_TEST_TMPDIR/udawany-root/id"
    chmod +x "$BATS_TEST_TMPDIR/udawany-root/id"
    PATH="$BATS_TEST_TMPDIR/udawany-root:$PATH" run "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"root"* ]]
    [ ! -e "$EKSPORT" ]
}

@test "eksport: katalog eksportu w formacie z README" {
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(cat "$EKSPORT/wersja")" = 1 ]
    diff - <(grep -v '^#' "$EKSPORT/wybor.txt") <<'EOF2'
floorp
com.brave.Browser
gwenview
htop
EOF2
    # Repo w kolejności z pacman.conf; Flatpak i paczka spoza repo bez repo; bez systemowych.
    grep -qP '^uzywany\tInternet\tfloorp\tjawna\t.*\textra,chaotic-aur$' "$EKSPORT/programy.tsv"
    grep -qP '^bez_sladow\t-\thtop\tjawna\t.*\t-$' "$EKSPORT/programy.tsv"
    grep -qP '\tcom\.brave\.Browser\tflatpak\t.*\t-$' "$EKSPORT/programy.tsv"
    run ! grep -qP '\tlinux\t' "$EKSPORT/programy.tsv"
    run ! grep -qP '\tplasma-desktop\t' "$EKSPORT/programy.tsv"
    # pulpit.tsv: tylko używane części Plasmy; plasma-desktop w przykładzie nie ma śladów użycia.
    [ "$(cat "$EKSPORT/pulpit.tsv")" = "$(printf '# id\tostatnie')" ]
    # uslugi.tsv: systemowe włączone wbrew domyślnemu ustawieniu i usługi użytkownika.
    [ "$(head -1 "$EKSPORT/uslugi.tsv")" = "$(printf '# zakres\tusluga')" ]
    grep -qxP 'system\tbluetooth\.service' "$EKSPORT/uslugi.tsv"
    grep -qxP 'uzytkownik\tsyncthing\.service' "$EKSPORT/uslugi.tsv"
    run ! grep -q 'systemd-timesyncd' "$EKSPORT/uslugi.tsv"
    [ "$(head -1 "$EKSPORT/programy.tsv")" = "$(printf '# status\tkategoria\tid\ttyp\twynik\tkde\tterminal\tostatnie\tpowod\trepo')" ]
    grep -qxP 'com\.brave\.Browser\tsystem\tflathub' "$EKSPORT/flatpaki.tsv"
    grep -qxP 'flathub\thttps://dl\.flathub\.org/repo/\tsystem' "$EKSPORT/zrodla-flatpak.tsv"
    # shellcheck disable=SC2016 # $repo i $arch to dosłowny tekst z pacman.conf
    grep -qxP 'chaotic-aur\thttps://cdn-mirror\.chaotic\.cx/\$repo/\$arch' "$EKSPORT/repozytoria-dodatkowe.tsv"
    # htop: spoza repo, wybrany, nie ma go w AUR → plik z pamięci podręcznej (bez .sig).
    grep -qxP 'htop\t1-1\tbrak_zrodla\thtop-1-1-x86_64\.pkg\.tar\.zst\t7' "$EKSPORT/spoza-repo.tsv"
    [ "$(ls "$EKSPORT/paczki")" = htop-1-1-x86_64.pkg.tar.zst ]
    for plik in pacman-Q.txt pacman-Qqe.txt pacman-Qqm.txt flatpak-list.txt; do
        [ -s "$EKSPORT/surowe/$plik" ]
    done
    run ! compgen -G "$EKSPORT/.robocze.*"
}

@test "eksport: wybór w okienkach whiptail, jedno okno na listę" {
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    echo floorp >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.1"
    printf 'htop\npipewire\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.5"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 0 ]
    # Internet, Grafika, System, Terminal, Bez śladów użycia
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 5 ]
    diff - <(grep -v '^#' "$EKSPORT/wybor.txt") <<'EOF2'
floorp
htop
pipewire
EOF2
}

@test "eksport: okna whiptail w UTF-8 także bez ustawionego języka w terminalu" {
    # Bez UTF-8 whiptail pokazuje „ś” i „ć” jako krzaczki „<9B>”, „<87>”.
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    local jezyk
    for jezyk in brak C; do
        rm -f "${ATRAPA_WHIPTAIL_KATALOG:?}"/*
        if [ "$jezyk" = brak ]; then
            run --separate-stderr env -u LC_ALL -u LC_CTYPE -u LANG "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
        else
            run --separate-stderr env -u LC_CTYPE -u LANG LC_ALL=C "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
        fi
        [ "$status" -eq 0 ]
        [ "$(cat "$ATRAPA_WHIPTAIL_KATALOG/znaki.1")" = UTF-8 ]
    done
}

@test "eksport: okna whiptail czarno-białe, własne NEWT_COLORS użytkownika wygrywa" {
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    run --separate-stderr env -u NEWT_COLORS "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -q 'listbox=black,white' "$ATRAPA_WHIPTAIL_KATALOG/kolory.1"
    grep -q 'actlistbox=white,black' "$ATRAPA_WHIPTAIL_KATALOG/kolory.1"

    rm -f "${ATRAPA_WHIPTAIL_KATALOG:?}"/*
    run --separate-stderr env NEWT_COLORS='root=red,red' "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(cat "$ATRAPA_WHIPTAIL_KATALOG/kolory.1")" = 'root=red,red' ]
}

@test "eksport: anulowanie okna przerywa eksport bez zapisu wyboru" {
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.2"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"przerwany"* ]]
    [ ! -e "$EKSPORT/wybor.txt" ]
    [ ! -e "$EKSPORT/wersja" ]
}

@test "eksport: ponowny eksport do tego samego katalogu nadpisuje poprzedni" {
    "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT" >/dev/null 2>&1
    echo floorp >"$ODPOWIEDZI"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(grep -v '^#' "$EKSPORT/wybor.txt")" = floorp ]
    [ ! -e "$EKSPORT/paczki" ]
}

@test "eksport: odmawia zapisu do niepustego katalogu bez wcześniejszego eksportu" {
    mkdir -p "$EKSPORT"
    echo ważne >"$EKSPORT/notatki.txt"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"nie jest pusty"* ]]
    [ "$(ls "$EKSPORT")" = notatki.txt ]
}

@test "eksport: brak pliku odpowiedzi kończy się błędem przed zbieraniem danych" {
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$BATS_TEST_TMPDIR/nie-ma" "$EKSPORT"
    [ "$status" -eq 1 ]
    [ ! -e "$EKSPORT" ]
}

@test "eksport: przerwany zapis nie zostawia pliku wersja, a katalog da się użyć ponownie" {
    "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT" >/dev/null 2>&1
    rm "$ATRAPA_PACMAN_KATALOG/Q" # pacman -Q zawiedzie w trakcie zapisu
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -ne 0 ]
    [ ! -e "$EKSPORT/wersja" ]
    cp "$BATS_TEST_DIRNAME/fixtures/uzywanie/pacman/Q" "$ATRAPA_PACMAN_KATALOG/Q"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" eksport --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(cat "$EKSPORT/wersja")" = 1 ]
}

# --- import ---

przygotuj_nowy_system() {
    local nowy="$PRZYKLADY/import/nowy"
    cp -R "$PRZYKLADY/import/eksport" "$EKSPORT"
    rm -rf "$MIGRACJA_ROOT" "$ATRAPA_PACMAN_KATALOG" "$ATRAPA_FLATPAK_KATALOG" "$ATRAPA_CURL_KATALOG"
    mkdir -p "$MIGRACJA_ROOT"
    cp -R "$nowy/system/." "$MIGRACJA_ROOT/"
    cp -R "$nowy/pacman" "$ATRAPA_PACMAN_KATALOG"
    cp -R "$nowy/flatpak" "$ATRAPA_FLATPAK_KATALOG"
    cp -R "$nowy/curl" "$ATRAPA_CURL_KATALOG"
    # Nowy system z Plasmą: rozpoznanie pulpitu nie otwiera okna.
    printf 'plasma-desktop 6.2-1\n' >>"$ATRAPA_PACMAN_KATALOG/Q"
    # Okno 1 – brak repozytorium: atrapa bez odpowiedzi to „Kontynuuj bez nich”.
    # Okno 2 – wybór źródła: odpowiedź jak wybór domyślny (zamienniki z repo).
    export ATRAPA_WHIPTAIL_KATALOG="$BATS_TEST_TMPDIR/atrapa-whiptail"
    mkdir -p "$ATRAPA_WHIPTAIL_KATALOG"
    printf 'floorp\nbottles\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.2"
}

@test "import --na-sucho: okno wyboru źródła, wybrany oryginał w raporcie zamiast zamiennika" {
    przygotuj_nowy_system
    printf 'floorp-bin\nbottles\n' >"$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.2"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qx 'Wybór źródła (1/1)' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.2"
    [[ "$output" == *"[AUR]              floorp-bin"* ]]
    [[ "$output" == *$'Odznaczone (1) – nie będą instalowane:\n  floorp\n'* ]]
}

@test "import --na-sucho: brak repozytorium – okno przed wyborem źródła, po „Kontynuuj” paczki w raporcie" {
    przygotuj_nowy_system
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qx -- '--yesno' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -q 'multilib: steam' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    [[ "$output" == *$'Brak repozytorium (2)'*$'\n  steam (multilib)\n'* ]]
}

@test "import --na-sucho: „Przerwij” w oknie brak repozytorium – kod 1, bez okna wyboru źródła i raportu" {
    przygotuj_nowy_system
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 1 ]
    [[ "$stderr" == *"uruchom import ponownie"* ]]
}

@test "import --na-sucho --odpowiedzi: wybór źródła z pliku, bez okna" {
    przygotuj_nowy_system
    printf '@kontynuuj-bez-repo\nfloorp\ncom.usebottles.bottles\n' >"$ODPOWIEDZI"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ ! -e "$ATRAPA_WHIPTAIL_KATALOG/wywolania" ]
    [[ "$output" == *"[flatpak]          com.usebottles.bottles (flathub/user)"* ]]
    [[ "$stderr" != *"Ostrzeżenie"* ]]
}

@test "import --na-sucho --odpowiedzi: bez @kontynuuj-bez-repo przy braku repozytorium – kod 1, bez raportu" {
    przygotuj_nowy_system
    printf 'floorp\n' >"$ODPOWIEDZI"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"@kontynuuj-bez-repo"* ]]
}

@test "import --na-sucho --odpowiedzi: brak pliku odpowiedzi kończy się błędem przed sprawdzaniem źródeł" {
    przygotuj_nowy_system
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho --odpowiedzi "$BATS_TEST_TMPDIR/brak" "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"brak pliku odpowiedzi"* ]]
    [ ! -e "$ATRAPA_PACMAN_KATALOG/wywolania" ]
}

@test "import --na-sucho: anulowane okno wyboru źródła przerywa bez raportu" {
    przygotuj_nowy_system
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.2"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 2 ]
}

@test "import --na-sucho: wypisuje, co i skąd zostałoby zainstalowane, niczego nie instaluje" {
    przygotuj_nowy_system
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Do zainstalowania (10):"* ]]
    [[ "$output" == *"[extra]            obsidian"* ]]
    run ! grep -q -- '^-S ' "$ATRAPA_PACMAN_KATALOG/wywolania"
}

@test "import: katalog, który nie jest eksportem, kończy się komunikatem" {
    mkdir -p "$EKSPORT"
    run "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"nie jest gotowym eksportem"* ]]
}

przygotuj_sudo() {
    export ATRAPA_SUDO_KATALOG="$BATS_TEST_TMPDIR/atrapa-sudo" ATRAPA_YAY_KATALOG="$BATS_TEST_TMPDIR/atrapa-aur"
    mkdir -p "$ATRAPA_SUDO_KATALOG" "$ATRAPA_YAY_KATALOG"
}

@test "import --odpowiedzi: aktualizacja, repo jedną transakcją, AUR, plik, Flatpak, raport po instalacji" {
    przygotuj_nowy_system
    przygotuj_sudo
    printf '@aktualizuj\n@kontynuuj-bez-repo\nfloorp\nbottles\n' >"$ODPOWIEDZI"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$(sed -n 1p "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -Syu --noconfirm' ]
    [ "$(sed -n 2p "$ATRAPA_SUDO_KATALOG/wywolania")" = \
        'pacman -S --needed --noconfirm extra/obsidian chaotic-aur/brave-bin cachyos-extra-v3/btop extra/htop extra/floorp extra/bottles' ]
    [ "$(sed -n 3p "$ATRAPA_SUDO_KATALOG/wywolania")" = \
        "pacman -U --needed --noconfirm $EKSPORT/paczki/moja-1.0-1-x86_64.pkg.tar.zst" ]
    [ "$(wc -l <"$ATRAPA_SUDO_KATALOG/wywolania")" -eq 3 ]
    [ "$(cat "$ATRAPA_YAY_KATALOG/wywolania")" = 'yay -S --needed --aur --noconfirm aurowa usunieta' ]
    grep -qx 'remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/' "$ATRAPA_FLATPAK_KATALOG/wywolania"
    grep -qx 'install --user -y flathub com.brave.Browser' "$ATRAPA_FLATPAK_KATALOG/wywolania"
    [[ "$output" == *"Zainstalowane (10):"* ]]
    [[ "$output" == *"[plik]             moja"* ]]
    [[ "$output" == *"[flatpak]          com.brave.Browser (flathub/user)"* ]]
    [[ "$output" != *"Nie zainstalowano"* ]]
    [[ "$output" != *"Do zainstalowania"* ]]
    [[ "$stderr" == *"Import zakończony."* ]]
    [[ "$stderr" != *"Próba bez instalowania"* ]]
    run ! grep -q -- '--dbpath' "$ATRAPA_PACMAN_KATALOG/wywolania"
}

@test "import: okna aktualizacja, brak repozytorium, wybór źródła; pacman pyta sam" {
    przygotuj_nowy_system
    przygotuj_sudo
    mv "$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.2" "$ATRAPA_WHIPTAIL_KATALOG/odpowiedz.3"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qx 'Aktualizacja systemu' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qx 'Brak repozytorium' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.2"
    grep -qx 'Wybór źródła (1/1)' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.3"
    [ "$(sed -n 1p "$ATRAPA_SUDO_KATALOG/wywolania")" = 'pacman -Syu' ]
    [[ "$(sed -n 2p "$ATRAPA_SUDO_KATALOG/wywolania")" == 'pacman -S --needed extra/obsidian '* ]]
}

@test "import: „Przerwij” w oknie aktualizacji – kod 1, bez sprawdzania źródeł i instalacji" {
    przygotuj_nowy_system
    przygotuj_sudo
    touch "$ATRAPA_WHIPTAIL_KATALOG/anuluj.1"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import "$EKSPORT"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(wc -l <"$ATRAPA_WHIPTAIL_KATALOG/wywolania")" -eq 1 ]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
    # Pacman zapytany tylko o pulpit (rozpoznanie przed aktualizacją), bez sprawdzania źródeł.
    [ "$(cat "$ATRAPA_PACMAN_KATALOG/wywolania")" = "-Q plasma-desktop" ]
}

# --- import: pulpit nowego systemu i część KDE (pkt 15, 16, 18 planu) ---

# Eksport ze skrótem programu i Krohnkite (bez ustawień Krohnkite) oraz z używaną częścią Plasmy.
dodaj_kde_do_eksportu() {
    {
        printf '# rodzaj\tkomponent\tgrupa\takcja\topis\tobecne\tdomyslne\tdodane\todebrane\tpaczka\n'
        printf 'program\tAlacritty.desktop\tAlacritty\t_launch\t-\tMeta+Return\t-\tMeta+Return\t-\talacritty\n'
        printf 'krohnkite\tkwin\tKWin\tKrohnkiteFocusDown\tKrohnkite: Focus Down\tMeta+J\t-\tMeta+J\t-\t-\n'
    } >"$EKSPORT/skroty.tsv"
    printf -- '-\n' >"$EKSPORT/krohnkite-wersja"
    printf '# klucz\twartosc\n' >"$EKSPORT/krohnkite.tsv"
    printf '# id\tostatnie\nspectacle\t1765000000\n' >"$EKSPORT/pulpit.tsv"
}

@test "import --na-sucho na Plasmie: komunikat o pulpicie, na końcu lista skrótów z oznaczeniami" {
    przygotuj_nowy_system
    dodaj_kde_do_eksportu
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"Pulpit nowego systemu: KDE Plasma"* ]]
    [[ "$output" == *"Do zainstalowania (10):"*"Skróty klawiszowe do ustawienia ręcznie"* ]]
    grep -qxF '[ ] Program Alacritty — dodaj Meta+Return (najpierw zainstaluj alacritty)' <<<"$output"
    [[ "$output" == *"(najpierw zainstaluj i włącz Krohnkite)"* ]]
    [ ! -e "$EKSPORT/skroty-sciaga.txt" ]
}

@test "import --na-sucho na menedżerze okien: bez okna, bez Krohnkite, ściąga w pliku i części Plasmy" {
    przygotuj_nowy_system
    dodaj_kde_do_eksportu
    sed -i '/^plasma-desktop /d' "$ATRAPA_PACMAN_KATALOG/Q"
    mkdir -p "$MIGRACJA_ROOT/usr/share/wayland-sessions"
    printf '[Desktop Entry]\nName=Niri\n' >"$MIGRACJA_ROOT/usr/share/wayland-sessions/niri.desktop"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"Pulpit nowego systemu: Niri"* ]]
    run ! grep -qx 'Nie rozpoznano pulpitu' "$ATRAPA_WHIPTAIL_KATALOG/argumenty.1"
    grep -qxF 'Meta+Return — uruchom Alacritty (alacritty)' "$EKSPORT/skroty-sciaga.txt"
}

@test "import --na-sucho na menedżerze okien: raport z ściągą i przypomnieniem o spectacle" {
    przygotuj_nowy_system
    dodaj_kde_do_eksportu
    sed -i '/^plasma-desktop /d' "$ATRAPA_PACMAN_KATALOG/Q"
    mkdir -p "$MIGRACJA_ROOT/usr/share/wayland-sessions"
    printf '[Desktop Entry]\nName=Niri\n' >"$MIGRACJA_ROOT/usr/share/wayland-sessions/niri.desktop"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [[ "$output" == *"Krohnkite pominięty"* ]]
    [[ "$output" == *"  spectacle (ostatnio 2025-12-06)"* ]]
    [[ "$output" != *"zainstaluj i włącz Krohnkite"* ]]
}

@test "import --na-sucho: na końcu usługi do włączenia ręcznie, żadna nie jest włączana" {
    przygotuj_nowy_system
    dodaj_kde_do_eksportu
    printf '# zakres\tusluga\nsystem\tbluetooth.service\nuzytkownik\tsyncthing.service\n' >"$EKSPORT/uslugi.tsv"
    printf 'bluetooth.service\tdisabled\n' >"$ATRAPA_SYSTEMCTL_KATALOG/stany-system"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Skróty klawiszowe"*"== Usługi =="*"  sudo systemctl enable --now bluetooth.service"* ]]
    grep -qxF '  syncthing.service (użytkownika)' <<<"$output"
    run ! grep -v -e ' is-enabled ' "$ATRAPA_SYSTEMCTL_KATALOG/wywolania"
}

@test "import --na-sucho: eksport bez uslugi.tsv (starszy) – komunikat zamiast listy usług" {
    przygotuj_nowy_system
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Eksport nie ma zapisanych usług (starszy eksport)."* ]]
}

@test "import --odpowiedzi bez pulpitu i bez @kontynuuj-bez-pulpitu – kod 1 przed aktualizacją" {
    przygotuj_nowy_system
    przygotuj_sudo
    sed -i '/^plasma-desktop /d' "$ATRAPA_PACMAN_KATALOG/Q"
    printf '@aktualizuj\n@kontynuuj-bez-repo\n' >"$ODPOWIEDZI"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --odpowiedzi "$ODPOWIEDZI" "$EKSPORT"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"@kontynuuj-bez-pulpitu"* ]]
    [ ! -e "$ATRAPA_SUDO_KATALOG/wywolania" ]
}

@test "import --na-sucho: świeża baza w katalogu tymczasowym, systemowa nietknięta, sprzątanie" {
    przygotuj_nowy_system
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    mkdir -p "$TMPDIR"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -q -- "^-Sy --disable-sandbox --dbpath $TMPDIR/" "$ATRAPA_PACMAN_KATALOG/wywolania"
    grep -q -- "^-Sl --dbpath $TMPDIR/" "$ATRAPA_PACMAN_KATALOG/wywolania"
    run ! grep -qx -- '-Sy' "$ATRAPA_PACMAN_KATALOG/wywolania"
    [ -z "$(ls -A "$TMPDIR")" ]
}

@test "import --na-sucho: bez świeżej bazy działa na systemowej z ostrzeżeniem" {
    przygotuj_nowy_system
    touch "$ATRAPA_PACMAN_KATALOG/Sy-blad"
    run --separate-stderr "$KATALOG_PROJEKTU/bin/migracja" import --na-sucho "$EKSPORT"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"systemow"* ]]
    grep -qx -- '-Sl' "$ATRAPA_PACMAN_KATALOG/wywolania"
    [[ "$output" == *"Do zainstalowania (10):"* ]]
}
