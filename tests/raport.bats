#!/usr/bin/env bats
# Testy lib/raport.sh: tekst raportu używania z wyniku rankingu i danych do wglądu.

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib raport
    export TZ=UTC LC_ALL=C.UTF-8
}

tab() { sed 's/ /\t/g; s/_SP_/ /g'; }

ranking_przyklad() {
    tab <<'EOF'
systemowa - linux jawna 0.00 0 0 - -
pulpit - plasma-desktop jawna 0.00 0 0 - -
pulpit - spectacle jawna 0.00 3 0 1787000500 -
bez_sladow - cups jawna 0.00 0 0 - -
bez_sladow - pipewire jawna 0.00 0 0 - -
uzywany Internet floorp jawna 1.06 50 3 1787000500 -
nieuzywany Internet com.brave.Browser flatpak 0.02 1 0 1787000100 -
uzywany Internet syncthing jawna 0.00 0 0 - autostart
uzywany Terminal git jawna 1.00 0 50 1787000900 -
uzywany System alacritty jawna 0.00 0 0 - skrót_SP_Meta+Return
EOF
}

meta_przyklad() {
    tab <<'EOF'
kde_od 1780000000
agent /usr/lib/xdg-desktop-portal-kde 12
nieznane mojafunkcja 3
EOF
}

@test "raport: kategorie w stałej kolejności, używane, nieużywane, bez śladów, systemowe, do wglądu" {
    run raport_tekst <(ranking_przyklad) <(meta_przyklad)
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") - <<'EOF'
RAPORT UŻYWANIA PROGRAMÓW
Dane KDE (uruchomienia i otwarte pliki) od 2026-05-28.
Terminal: liczba różnych linii historii fish i bash (przybliżenie).
Wynik (0–2) służy tylko do kolejności: KDE i terminal, każde względem lidera.

== Internet ==
Używane (2):
   1. floorp                     wynik 1.06  KDE 50    terminal 3     ostatnio 2026-08-17
   2. syncthing                  wynik 0.00  KDE 0     terminal 0     ostatnio brak  · na pewno: autostart
Nieużywane (1):
   -  com.brave.Browser [flatpak] KDE 1     terminal 0     ostatnio 2026-08-17

== System ==
Używane (1):
   1. alacritty                  wynik 0.00  KDE 0     terminal 0     ostatnio brak  · na pewno: skrót Meta+Return

== Terminal ==
Używane (1):
   1. git                        wynik 1.00  KDE 0     terminal 50    ostatnio 2026-08-17

== Bez śladów użycia (2, domyślnie zaznaczone) ==
cups, pipewire

== Paczki systemowe, pominięte (1) ==
linux

== Środowisko pulpitu Plasma, pominięte (2) ==
Na nowym systemie z Plasmą już będą. W nawiasie ostatnie użycie.
plasma-desktop, spectacle (2026-08-17)

== Do wglądu ==
Programy z bazy KDE bez pliku .desktop (pominięte):
   /usr/lib/xdg-desktop-portal-kde (12)
Komendy z historii bez programu (np. funkcje fisha):
   mojafunkcja (3)
EOF
}

@test "raport: pokazuje najwyżej 10 używanych w kategorii i mówi, ile jest dalej" {
    run raport_tekst <(for i in 01 02 03 04 05 06 07 08 09 10 11 12; do
        printf 'uzywany\tGry\tgra%s\tjawna\t0.50\t5\t0\t-\t-\n' "$i"
    done) <(printf 'kde_od\t1780000000\n')
    [ "$status" -eq 0 ]
    [[ "$output" == *"Używane (12):"* ]]
    [[ "$output" == *" 10. gra10 "* ]]
    [[ "$output" != *gra11* ]]
    [[ "$output" == *"… i jeszcze 2 (będą na liście wyboru)"* ]]
}

@test "raport: pusta baza KDE nie przerywa raportu i jest opisana" {
    run raport_tekst <(printf 'uzywany\tTerminal\tgit\tjawna\t1.00\t0\t5\t-\t-\n') <(printf 'kde_od\t-\n')
    [ "$status" -eq 0 ]
    [[ "$output" == *"Baza KDE jest pusta albo jej nie ma"* ]]
    [[ "$output" == *"1. git"* ]]
}

@test "raport: długa lista bez śladów użycia jest łamana na linie do 78 znaków" {
    run raport_tekst <(for i in $(seq -w 1 40); do
        printf 'bez_sladow\t-\tpaczka-numer-%s\tjawna\t0.00\t0\t0\t-\t-\n' "$i"
    done) <(printf 'kde_od\t-\n')
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | grep -c 'paczka-numer-')" -gt 1 ]
    [ "$(printf '%s\n' "$output" | awk 'length($0) > 78' | wc -l)" -eq 0 ]
    [ "$(printf '%s\n' "$output" | grep -o 'paczka-numer-[0-9]*' | wc -l)" -eq 40 ]
}
