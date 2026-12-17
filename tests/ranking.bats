#!/usr/bin/env bats
# Testy lib/ranking.sh: wynik używania, kategorie, nieużywane, „bez śladów użycia”.
# Wejście rankingu to fakty spisane ręcznie, więc wartości oczekiwane liczymy na kartce.

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib ranking
}

# Zamienia spacje na tabulatory (fakty i oczekiwania piszemy czytelnie, bez spacji w polach
# poza ostatnim polem powodu, który zapisujemy z podkreśleniem zamiast spacji).
tab() { sed 's/ /\t/g; s/_SP_/ /g'; }

fakty_przyklad() {
    tab <<'EOF'
paczka floorp jawna
paczka firefox jawna
paczka dolphin zaleznosc
paczka gwenview jawna
paczka alacritty jawna
paczka syncthing jawna
paczka pipewire jawna
paczka git jawna
paczka htop jawna
paczka kcalc jawna
paczka linux jawna
paczka kio-extras zaleznosc
paczka com.brave.Browser flatpak
systemowa linux
desktop floorp floorp.desktop Internet 1
desktop firefox firefox.desktop Internet 1
desktop dolphin org.kde.dolphin.desktop System 1
desktop gwenview org.kde.gwenview.desktop Grafika 1
desktop alacritty Alacritty.desktop System 1
desktop syncthing syncthing-start.desktop System 0
desktop syncthing syncthing-ui.desktop Internet 1
desktop kcalc org.kde.kcalc.desktop Narzędzia 1
desktop com.brave.Browser com.brave.Browser.desktop Internet 1
kde floorp floorp.desktop 50 1787000500
kde firefox firefox.desktop 1 1787000100
kde dolphin org.kde.dolphin.desktop 10 1787000300
kde gwenview org.kde.gwenview.desktop 20 1787000400
kde com.brave.Browser com.brave.Browser.desktop 1 1786000000
kde nieznany nieznany.desktop 99 1787009999
terminal git 50 1787000900
terminal htop 1 1787000000
terminal floorp 2 1787000600
terminal floorp 1 -
pewny alacritty skrót_SP_Meta+Return
pewny syncthing autostart
EOF
}

@test "ranking: statusy, kategorie, wyniki i ostatnie użycie na przykładzie" {
    run ranking_licz < <(fakty_przyklad)
    [ "$status" -eq 0 ]
    oczekiwane="$(
        tab <<'EOF'
bez_sladow - htop jawna 0.00 0 1 1787000000 -
systemowa - linux jawna 0.00 0 0 - -
bez_sladow - pipewire jawna 0.00 0 0 - -
uzywany Grafika gwenview jawna 0.40 20 0 1787000400 -
uzywany Internet floorp jawna 1.06 50 3 1787000600 -
nieuzywany Internet com.brave.Browser flatpak 0.02 1 0 1786000000 -
nieuzywany Internet firefox jawna 0.02 1 0 1787000100 -
uzywany Internet syncthing jawna 0.00 0 0 - autostart
nieuzywany Narzędzia kcalc jawna 0.00 0 0 - -
uzywany System dolphin zaleznosc 0.20 10 0 1787000300 -
uzywany System alacritty jawna 0.00 0 0 - skrót_SP_Meta+Return
uzywany Terminal git jawna 1.00 0 50 1787000900 -
EOF
    )"
    diff <(printf '%s\n' "$output") <(printf '%s\n' "$oczekiwane")
}

@test "ranking: zależność bez śladów użycia nie trafia do wyniku" {
    run ranking_licz < <(fakty_przyklad)
    [[ "$output" != *kio-extras* ]]
}

@test "ranking: fakty o paczce, której nie ma na liście zainstalowanych, są pomijane" {
    run ranking_licz < <(fakty_przyklad)
    [[ "$output" != *nieznany* ]]
}

@test "ranking: próg 5% lidera kategorii w KDE i bezwzględny próg 2 linii w terminalu" {
    run ranking_licz < <(
        tab <<'EOF'
paczka lider jawna
paczka piec jawna
paczka cztery jawna
paczka dwa jawna
paczka termin jawna
desktop lider a.desktop Biuro 1
desktop piec b.desktop Biuro 1
desktop cztery c.desktop Biuro 1
desktop dwa d.desktop Biuro 1
desktop termin e.desktop Biuro 1
kde lider a.desktop 100 10
kde piec b.desktop 5 10
kde cztery c.desktop 4 10
kde dwa d.desktop 2 10
terminal termin 2 10
EOF
    )
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | cut -f1,3 | sort)" = "$(printf '%s\t%s\n' \
        nieuzywany cztery nieuzywany dwa uzywany lider uzywany piec uzywany termin | sort)" ]
}

@test "ranking: jedno zdarzenie w KDE to nieużywany nawet u lidera kategorii" {
    run ranking_licz < <(
        tab <<'EOF'
paczka sam jawna
desktop sam a.desktop Biuro 1
kde sam a.desktop 1 10
EOF
    )
    [ "$(printf '%s\n' "$output" | cut -f1)" = nieuzywany ]
}

@test "ranking: kategoria z najczęściej używanego pliku .desktop paczki" {
    run ranking_licz < <(
        tab <<'EOF'
paczka libreoffice-fresh jawna
desktop libreoffice-fresh libreoffice-base.desktop Biuro 1
desktop libreoffice-fresh libreoffice-draw.desktop Grafika 1
desktop libreoffice-fresh libreoffice-writer.desktop Biuro 1
kde libreoffice-fresh libreoffice-draw.desktop 7 10
kde libreoffice-fresh libreoffice-writer.desktop 3 20
EOF
    )
    [ "$output" = "$(tab <<<'uzywany Grafika libreoffice-fresh jawna 1.00 10 0 20 -')" ]
}

@test "ranking: bez użycia kategoria z pierwszego alfabetycznie widocznego pliku" {
    run ranking_licz < <(
        tab <<'EOF'
paczka pakiet jawna
desktop pakiet a-ukryty.desktop System 0
desktop pakiet c.desktop Gry 1
desktop pakiet b.desktop Biuro 1
EOF
    )
    [ "$output" = "$(tab <<<'nieuzywany Biuro pakiet jawna 0.00 0 0 - -')" ]
}

@test "ranking: paczka tylko z ukrytym .desktop i bez użycia jest bez śladów użycia" {
    run ranking_licz < <(
        tab <<'EOF'
paczka usluga jawna
desktop usluga usluga.desktop System 0
EOF
    )
    [ "$output" = "$(tab <<<'bez_sladow - usluga jawna 0.00 0 0 - -')" ]
}

@test "ranking: kilka powodów „na pewno używany” łączy przecinek" {
    run ranking_licz < <(
        tab <<'EOF'
paczka p jawna
desktop p p.desktop System 1
pewny p autostart
pewny p skrót_SP_Meta+S
EOF
    )
    [ "$(printf '%s\n' "$output" | cut -f9)" = "autostart, skrót Meta+S" ]
}

@test "ranking: bez danych KDE i historii nikt nie dzieli przez zero" {
    run ranking_licz < <(tab <<<'paczka p jawna')
    [ "$status" -eq 0 ]
    [ "$output" = "$(tab <<<'bez_sladow - p jawna 0.00 0 0 - -')" ]
}

@test "ranking: paczka systemowa jako zależność nie trafia do wyniku" {
    run ranking_licz < <(
        tab <<'EOF2'
paczka linux-firmware zaleznosc
systemowa linux-firmware
EOF2
    )
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "ranking: części pulpitu Plasma poza kategoriami, z użyciem, bez wpływu na wynik innych" {
    run ranking_licz < <(
        tab <<'EOF2'
paczka plasma-desktop jawna
paczka systemsettings zaleznosc
paczka kwin zaleznosc
paczka floorp jawna
pulpit plasma-desktop
pulpit systemsettings
pulpit kwin
desktop plasma-desktop org.kde.plasma.desktop Narzędzia 1
desktop systemsettings systemsettings.desktop Ustawienia 1
desktop floorp floorp.desktop Internet 1
kde systemsettings systemsettings.desktop 122 1787000700
kde floorp floorp.desktop 50 1787000500
EOF2
    )
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") <(
        tab <<'EOF2'
pulpit - plasma-desktop jawna 0.00 0 0 - -
pulpit - systemsettings zaleznosc 0.00 122 0 1787000700 -
uzywany Internet floorp jawna 1.00 50 0 1787000500 -
EOF2
    )
}

@test "ranking: tylko ukryte pliki .desktop – kategoria z pierwszego z nich, nie Terminal" {
    run ranking_licz < <(
        tab <<'EOF2'
paczka syncthing jawna
desktop syncthing syncthing-start.desktop Internet 0
desktop syncthing syncthing-ui.desktop System 0
pewny syncthing autostart
EOF2
    )
    [ "$output" = "$(tab <<<'uzywany Internet syncthing jawna 0.00 0 0 - autostart')" ]
}

@test "ranking: paczka bez widocznego .desktop poniżej progu jest bez śladów użycia, zależność wypada" {
    run ranking_licz < <(
        tab <<'EOF2'
paczka rsync jawna
paczka ncurses zaleznosc
paczka lider jawna
desktop lider a.desktop Terminal 1
terminal rsync 1 1787000000
terminal ncurses 1 1787000000
terminal lider 9 1787000000
EOF2
    )
    [ "$(printf '%s\n' "$output" | cut -f1,3)" = "$(printf 'bez_sladow\trsync\nuzywany\tlider')" ]
}
