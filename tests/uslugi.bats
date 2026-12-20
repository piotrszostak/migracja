#!/usr/bin/env bats
# Testy usług do wglądu (pkt 17 planu): eksport usług włączonych ręcznie i lista po imporcie.

bats_require_minimum_version 1.5.0

load helper

setup() {
    przygotuj_atrapy
    wczytaj_lib uslugi
    export ATRAPA_SYSTEMCTL_KATALOG="$BATS_TEST_TMPDIR/systemctl"
    mkdir -p "$ATRAPA_SYSTEMCTL_KATALOG"
    cp "$PRZYKLADY/uslugi/lista-system" "$ATRAPA_SYSTEMCTL_KATALOG/"
    EKSPORT="$BATS_TEST_TMPDIR/eksport"
    mkdir -p "$EKSPORT"
}

# Usługa użytkownika włączona przez `systemctl --user enable`: dowiązanie w katalogu *.wants.
wlacz_uzytkownika() {
    local wants="$HOME/.config/systemd/user/$1.wants"
    mkdir -p "$wants"
    ln -s "/usr/lib/systemd/user/$2" "$wants/$2"
}

@test "uslugi_zbierz: systemowe tylko włączone wbrew domyślnemu ustawieniu, w kolejności systemctl" {
    run --separate-stderr uslugi_zbierz
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' \
        $'system\tcachyos-iw-set-regdomain.path' \
        $'system\tavahi-daemon.service' \
        $'system\tbluetooth.service' \
        $'system\tNetworkManager.service' \
        $'system\tnvidia-suspend.service' \
        $'system\tavahi-daemon.socket' \
        $'system\tfstrim.timer')" ]
    [ -z "$stderr" ]
}

@test "uslugi_zbierz: usługi użytkownika z dowiązań w ~/.config/systemd/user, bez powtórzeń" {
    : >"$ATRAPA_SYSTEMCTL_KATALOG/lista-system"
    wlacz_uzytkownika default.target syncthing.service
    wlacz_uzytkownika timers.target arch-update.timer
    wlacz_uzytkownika sockets.target arch-update.timer
    # Zwykły plik w katalogu .wants to nie włączenie przez systemctl.
    : >"$HOME/.config/systemd/user/default.target.wants/notatka"
    run uslugi_zbierz
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' $'uzytkownik\tarch-update.timer' $'uzytkownik\tsyncthing.service')" ]
}

@test "uslugi_zbierz: bez systemctl pomija usługi systemowe z komunikatem, użytkownika zostają" {
    wlacz_uzytkownika default.target syncthing.service
    USLUGI_SYSTEMCTL=brak-takiej-komendy run --separate-stderr uslugi_zbierz
    [ "$status" -eq 0 ]
    [ "$output" = $'uzytkownik\tsyncthing.service' ]
    [[ "$stderr" == *"brak programu systemctl"*"pomijam usługi systemowe"* ]]
}

@test "uslugi_zbierz: błąd systemctl przerywa, a nie daje pustej listy" {
    rm "$ATRAPA_SYSTEMCTL_KATALOG/lista-system"
    run uslugi_zbierz
    [ "$status" -ne 0 ]
}

@test "uslugi_import: do włączenia z komendami, brak na nowym systemie, liczba już włączonych" {
    printf '# zakres\tusluga\n' >"$EKSPORT/uslugi.tsv"
    printf '%s\n' $'system\tbluetooth.service' $'system\tNetworkManager.service' \
        $'system\tnvidia-suspend.service' $'system\tsshd.service' \
        $'uzytkownik\tsyncthing.service' $'uzytkownik\tarch-update.timer' >>"$EKSPORT/uslugi.tsv"
    printf '%s\n' $'bluetooth.service\tdisabled' $'NetworkManager.service\tenabled' \
        $'sshd.service\tmasked' >"$ATRAPA_SYSTEMCTL_KATALOG/stany-system"
    printf '%s\n' $'syncthing.service\tdisabled' >"$ATRAPA_SYSTEMCTL_KATALOG/stany-uzytkownik"
    run uslugi_import "$EKSPORT"
    [ "$status" -eq 0 ]
    diff - <(printf '%s\n' "$output") <<'EOF'

== Usługi ==
Usługi włączone ręcznie na starym systemie. Import ich nie włącza: sprawdź, które są potrzebne, i włącz sam:
  sudo systemctl enable --now bluetooth.service
  sudo systemctl enable --now sshd.service   (stan: masked, najpierw sudo systemctl unmask sshd.service)
  systemctl --user enable --now syncthing.service
Brak na nowym systemie (zainstaluj paczkę albo pomiń):
  nvidia-suspend.service
  arch-update.timer (użytkownika)
Już włączone: 1.
EOF
    # Atrapa odmawia każdego polecenia poza odczytem, więc nic nie zostało włączone.
    run ! grep -v -e ' is-enabled ' "$ATRAPA_SYSTEMCTL_KATALOG/wywolania"
}

@test "uslugi_import: systemctl bez wyjścia – stan nieznany, reszta listy się wypisuje" {
    printf '# zakres\tusluga\nsystem\tdziwna.service\nsystem\tbluetooth.service\n' >"$EKSPORT/uslugi.tsv"
    printf '%s\n' $'dziwna.service\t-' $'bluetooth.service\tdisabled' >"$ATRAPA_SYSTEMCTL_KATALOG/stany-system"
    run uslugi_import "$EKSPORT"
    [ "$status" -eq 0 ]
    grep -qxF '  sudo systemctl enable --now dziwna.service   (stan: nieznany)' <<<"$output"
    grep -qxF '  sudo systemctl enable --now bluetooth.service' <<<"$output"
}

@test "uslugi_import: wszystkie już włączone – jedno zdanie" {
    printf '# zakres\tusluga\nsystem\tbluetooth.service\n' >"$EKSPORT/uslugi.tsv"
    printf 'bluetooth.service\tenabled\n' >"$ATRAPA_SYSTEMCTL_KATALOG/stany-system"
    run uslugi_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = $'\n== Usługi ==\nWszystkie usługi włączone ręcznie na starym systemie (1) są już włączone.' ]
}

@test "uslugi_import: pusta lista – na starym systemie nie było usług włączonych ręcznie" {
    printf '# zakres\tusluga\n' >"$EKSPORT/uslugi.tsv"
    run uslugi_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = $'\n== Usługi ==\nNa starym systemie nie było usług włączonych ręcznie.' ]
}

@test "uslugi_import: eksport bez uslugi.tsv (starszy) – komunikat" {
    run uslugi_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = $'\n== Usługi ==\nEksport nie ma zapisanych usług (starszy eksport).' ]
}

@test "uslugi_import: bez systemctl pomija usługi z komunikatem" {
    printf '# zakres\tusluga\nsystem\tbluetooth.service\n' >"$EKSPORT/uslugi.tsv"
    USLUGI_SYSTEMCTL=brak-takiej-komendy run uslugi_import "$EKSPORT"
    [ "$status" -eq 0 ]
    [ "$output" = $'\n== Usługi ==\nBrak programu systemctl: pomijam usługi.' ]
}
