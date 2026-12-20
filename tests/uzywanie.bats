#!/usr/bin/env bats
# Testy lib/uzywanie.sh: zbieranie faktów o używaniu z bazy KDE, historii, plików .desktop,
# autostartu, skrótów, pacmana i flatpaka (na atrapach) oraz rozpoznawanie paczek systemowych.

bats_require_minimum_version 1.5.0

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib uzywanie
    przygotuj_przyklad_uzywania

    WYNIK="$BATS_TEST_TMPDIR/wynik"
    mkdir -p "$WYNIK"
}

@test "zbieranie: fakty z całego przykładowego systemu" {
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    diff "$WYNIK/fakty" - <<'EOF'
desktop	alacritty	Alacritty.desktop	System	1
desktop	com.brave.Browser	com.brave.Browser.desktop	Internet	1
desktop	dolphin	org.kde.dolphin.desktop	System	1
desktop	floorp	floorp.desktop	Internet	1
desktop	gwenview	org.kde.gwenview.desktop	Grafika	1
desktop	kcalc	org.kde.kcalc.desktop	Narzędzia	0
desktop	syncthing	syncthing-start.desktop	Internet	0
kde	floorp	floorp.desktop	3	1787000300
kde	gwenview	org.kde.gwenview.desktop	3	1787000600
paczka	alacritty	jawna
paczka	com.brave.Browser	flatpak
paczka	dolphin	zaleznosc
paczka	floorp	jawna
paczka	git	jawna
paczka	gwenview	jawna
paczka	htop	jawna
paczka	kcalc	jawna
paczka	kio-extras	zaleznosc
paczka	linux	jawna
paczka	linux-firmware	zaleznosc
paczka	pipewire	jawna
paczka	plasma-desktop	jawna
paczka	syncthing	jawna
pewny	alacritty	skrót Meta+Return
pewny	syncthing	autostart
pulpit	plasma-desktop
systemowa	linux
systemowa	linux-firmware
terminal	com.brave.Browser	1	1787001000
terminal	git	2	1787000900
terminal	htop	1	-
EOF
}

@test "zbieranie: dwie komendy jednej paczki z tymi samymi liczbami sumują się w terminalu" {
    printf '#!/bin/sh\n' >"$BIN/htopx"
    chmod +x "$BIN/htopx"
    printf '%s\thtop 1-1\n' "$BIN/htopx" >>"$ATRAPA_PACMAN_KATALOG/wlasciciele"
    printf 'htopx\n' >>"$HOME/.bash_history"
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    run grep $'^terminal\thtop\t' "$WYNIK/fakty"
    [ "$output" = $'terminal\thtop\t2\t-' ]
}

@test "zbieranie: do wglądu najstarsze zdarzenie KDE, agenci bez .desktop i komendy bez programu" {
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    diff "$WYNIK/do_wgladu" - <<'EOF'
kde_od	1785000000
agent	/usr/lib/xdg-desktop-portal-kde	1
nieznane	mojafunkcja	1
EOF
}

@test "zbieranie: aplikacja webowa z ~/.local nie trafia do faktów" {
    run uzywanie_zbierz "$WYNIK"
    run ! grep -i webapp "$WYNIK/fakty" "$WYNIK/do_wgladu"
}

@test "zbieranie: bez grupy plasma (inny pulpit) zbieranie się udaje, bez faktów pulpit" {
    rm "$ATRAPA_PACMAN_KATALOG/Qqg-plasma"
    run --separate-stderr uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    [ -z "$stderr" ]
    run ! grep -q '^pulpit' "$WYNIK/fakty"
}

@test "zbieranie: bez bazy KDE i bez flatpaka zbieranie się udaje, kde_od to -" {
    rm -r "$HOME/.local/share/kactivitymanagerd"
    rm "$ATRAPA_FLATPAK_KATALOG/lista"
    printf '' >"$ATRAPA_FLATPAK_KATALOG/lista"
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    [ "$(head -1 "$WYNIK/do_wgladu")" = "$(printf 'kde_od\t-')" ]
    run ! grep -q '^kde' "$WYNIK/fakty"
}

@test "paczki systemowe: jądra, firmware, mikrokod, bootloadery, sterowniki GPU, base, systemd, dystrybucja" {
    local p
    for p in linux linux-lts linux-zen linux-zen-headers linux-firmware sof-firmware amd-ucode \
        intel-ucode grub efibootmgr refind limine os-prober mkinitcpio dracut nvidia nvidia-open \
        nvidia-utils lib32-nvidia-utils mesa lib32-mesa vulkan-radeon lib32-vulkan-intel \
        xf86-video-amdgpu base base-devel systemd systemd-sysvcompat eos-hooks \
        endeavouros-keyring cachyos-settings; do
        uzywanie_systemowa "$p" || {
            echo "nie rozpoznano: $p"
            false
        }
    done
}

@test "paczki systemowe: zwykłe programy nie są systemowe" {
    local p
    for p in firefox git mesa-utils systemsettings linuxqq pipewire grub-customizer base64 htop; do
        run ! uzywanie_systemowa "$p"
    done
}

@test "zbieranie: wpis autostartu bez systemowego .desktop przypisany do paczki po Exec=" {
    printf '[Desktop Entry]\nType=Application\nName=monitor\nExec=env X=1 htop -d 10\n' \
        >"$HOME/.config/autostart/moj-monitor.desktop"
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    grep -qx "$(printf 'pewny\thtop\tautostart')" "$WYNIK/fakty"
}

@test "zbieranie: wpis autostartu z programem spoza paczek jest pomijany" {
    printf '[Desktop Entry]\nType=Application\nName=x\nExec=/home/ja/bin/skrypt\n' \
        >"$HOME/.config/autostart/skrypt.desktop"
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    [ "$(grep -c '^pewny' "$WYNIK/fakty")" -eq 2 ]
}

@test "zbieranie: ścieżki z historii (własne skrypty, katalogi) nie trafiają do komend bez programu" {
    printf -- '- cmd: ./zbuduj --szybko\n  when: 1787002000\n- cmd: .config/alacritty/\n  when: 1787002100\n' \
        >>"$HOME/.local/share/fish/fish_history"
    run uzywanie_zbierz "$WYNIK"
    [ "$status" -eq 0 ]
    run ! grep -e zbuduj -e '\.config' "$WYNIK/do_wgladu"
}
