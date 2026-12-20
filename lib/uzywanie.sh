# shellcheck shell=bash
# Zbieranie faktów o używaniu programów (wejście rankingu z lib/ranking.sh) z bazy KDE,
# historii terminala, plików .desktop, autostartu, skrótów, pacmana i flatpaka.
# Wczytanie pliku tylko definiuje funkcje (i wczytuje definicje parserów, z których korzysta).

_UZYWANIE_LIB="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=lib/desktop.sh
source "$_UZYWANIE_LIB/desktop.sh"
# shellcheck source=lib/historia.sh
source "$_UZYWANIE_LIB/historia.sh"
# shellcheck source=lib/kde.sh
source "$_UZYWANIE_LIB/kde.sh"
# shellcheck source=lib/pacman.sh
source "$_UZYWANIE_LIB/pacman.sh"
# shellcheck source=lib/skroty.sh
source "$_UZYWANIE_LIB/skroty.sh"

# Paczki systemowe (pkt 2 planu): jądra z nagłówkami, firmware, mikrokod, bootloadery,
# initramfs, sterowniki GPU, base/base-devel, systemd i paczki dystrybucji.
_UZYWANIE_SYSTEMOWE='^(linux(-(lts|zen|hardened|rt|rt-lts|cachyos[a-z0-9-]*))?(-headers)?|.+-firmware|.+-ucode|grub|efibootmgr|refind|limine|os-prober|syslinux|mkinitcpio|dracut|(lib32-)?nvidia(-[a-z0-9]+)*|(lib32-)?mesa|(lib32-)?vulkan-(radeon|intel|nouveau|swrast|virtio)|(lib32-)?amdvlk|xf86-video-.+|base|base-devel|systemd(-.+)?|eos-.+|endeavouros-.+|cachyos-.+)$'

# uzywanie_systemowa NAZWA – kod 0, gdy paczka jest systemowa.
uzywanie_systemowa() {
    [[ $1 =~ $_UZYWANIE_SYSTEMOWE ]]
}

# uzywanie_zbierz KATALOG
# Zapisuje w KATALOGU:
#   fakty      – wejście ranking_licz (format opisany w lib/ranking.sh), posortowane (LC_ALL=C)
#   do_wgladu  – wejście raport_tekst: kde_od, agent, nieznane (format w lib/raport.sh)
# Pliki .desktop tylko w ~/.local/share/applications (własne programy) są pomijane, tak samo
# komendy z historii, których plik nie należy do żadnej paczki (własne skrypty), oraz polecenia
# wbudowane basha (cd, echo).
uzywanie_zbierz() {
    local wy="$1" tymcz
    local baza="$HOME/.local/share/kactivitymanagerd/resources/database"
    local skroty="$HOME/.config/kglobalshortcutsrc"
    tymcz="$(mktemp -d "$wy/.zbieranie.XXXXXX")"

    _uzywanie_paczki >"$tymcz/paczki"
    _uzywanie_mapa_desktop >"$tymcz/mapa"
    {
        cat "$tymcz/paczki"
        awk -F '\t' '$3 != "flatpak" { print $2 }' "$tymcz/paczki" | while IFS= read -r p; do
            if uzywanie_systemowa "$p"; then printf 'systemowa\t%s\n' "$p"; fi
        done
        _uzywanie_pulpit
        _uzywanie_desktop_fakty <"$tymcz/mapa"
        kde_zlicz "$baza" >"$tymcz/kde"
        # Plik .desktop spoza mapy (własny program, odinstalowany) jest pomijany.
        awk -F '\t' -v OFS='\t' 'FNR == NR { id[$1] = $2; next }
            $1 != "pominiete" && ($1 in id) { print "kde", id[$1], $1, $2, $3 }' "$tymcz/mapa" "$tymcz/kde"
        _uzywanie_autostart "$tymcz/mapa"
        if [ -f "$skroty" ]; then
            skroty_uslugi_przypisane "$skroty" | awk -F '\t' -v OFS='\t' '
                FNR == NR { id[$1] = $2; next }
                ($1 in id) { gsub(/\037/, ", ", $2); print "pewny", id[$1], "skrót " $2 }' "$tymcz/mapa" -
        fi
        # Komendy jednej paczki sumowane tu: identyczne linie zgubiłby sort -u.
        _uzywanie_terminal "$tymcz" | awk -F '\t' -v OFS='\t' '
            { ile[$2] += $3; if (!($2 in ost) || ($4 ~ /^[0-9]+$/ && (ost[$2] == "-" || $4 + 0 > ost[$2] + 0))) ost[$2] = $4 }
            END { for (id in ile) print "terminal", id, ile[id], ost[id] }'
    } | LC_ALL=C sort -u >"$wy/fakty"

    {
        kde_zdarzenia "$baza" | awk -F '\t' '
            $3 ~ /^[0-9]+$/ && (m == "" || $3 + 0 < m + 0) { m = $3 }
            END { printf "kde_od\t%s\n", (m == "" ? "-" : m) }'
        awk -F '\t' -v OFS='\t' '$1 == "pominiete" { print "agent", $2, $3 }' "$tymcz/kde"
        cat "$tymcz/nieznane"
    } >"$wy/do_wgladu"
    rm -r "$tymcz"
}

# Wyjście: linie „pulpit” – zainstalowane paczki z grupy plasma (części pulpitu KDE Plasma).
_uzywanie_pulpit() {
    local paczki
    # Kod 1 i „group not found”: Plasmy nie ma (inny pulpit albo menedżer okien).
    paczki="$(pacman -Qqg plasma 2>/dev/null)" || [ "$?" -eq 1 ]
    [ -z "$paczki" ] || printf '%s\n' "$paczki" | awk '{ print "pulpit\t" $0 }'
}

# Wyjście: linie „paczka” – jawne i zależności z pacmana oraz Flatpaki (gdy jest flatpak).
_uzywanie_paczki() {
    pacman -Qqe | awk '{ print "paczka\t" $0 "\tjawna" }'
    # pacman -Qqd kończy się kodem 1, gdy nie ma żadnej zależności.
    { pacman -Qqd || true; } | awk '{ print "paczka\t" $0 "\tzaleznosc" }'
    if command -v flatpak >/dev/null 2>&1; then
        flatpak list --app --columns=application | awk 'NF { print "paczka\t" $1 "\tflatpak" }'
    fi
}

# Wyjście: <plik.desktop>\t<id paczki albo Flatpaka>\t<ścieżka do czytania> dla każdego pliku
# z katalogów systemowych i Flatpaka, którego właściciel jest znany.
_uzywanie_mapa_desktop() {
    local katalog plik nazwa zrodlo czytany systemowy
    local -A widziane=()
    local -a systemowe=() czytane=()
    while IFS= read -r katalog; do
        for plik in "$katalog"/*.desktop; do
            [ -f "$plik" ] || continue
            nazwa="${plik##*/}"
            [ -z "${widziane[$nazwa]:-}" ] || continue
            widziane[$nazwa]=1
            IFS=$'\t' read -r zrodlo czytany systemowy < <(desktop_znajdz "$nazwa")
            case "$zrodlo" in
                flatpak-*) printf '%s\t%s\t%s\n' "$nazwa" "${nazwa%.desktop}" "$czytany" ;;
                *)
                    systemowe+=("$systemowy")
                    czytane+=("$czytany")
                    ;;
            esac
        done
    done < <(_kde_katalogi_desktop)
    [ "${#systemowe[@]}" -gt 0 ] || return 0
    printf '%s\n' "${systemowe[@]}" | pacman_wlasciciele |
        paste - <(printf '%s\n' "${czytane[@]}") |
        awk -F '\t' -v OFS='\t' '$2 != "-" { n = $1; sub(/.*\//, "", n); print n, $2, $3 }'
}

# Wejście: mapa z _uzywanie_mapa_desktop. Wyjście: linie „desktop” z kategorią i widocznością.
_uzywanie_desktop_fakty() {
    local nazwa id czytany kategoria widoczny
    while IFS=$'\t' read -r nazwa id czytany; do
        kategoria="$(desktop_kategoria "$czytany")"
        if desktop_widoczny "$czytany"; then widoczny=1; else widoczny=0; fi
        printf 'desktop\t%s\t%s\t%s\t%s\n' "$id" "$nazwa" "$kategoria" "$widoczny"
    done
}

# _uzywanie_terminal KATALOG_TYMCZASOWY
# Wyjście: linie „terminal” dla komend z historii fish i basha. Komendy bez programu zapisuje
# do KATALOG/nieznane jako linie „nieznane”.
_uzywanie_terminal() {
    local tymcz="$1" slowo ile ost rodzaj cel
    : >"$tymcz/nieznane"
    : >"$tymcz/sciezki"
    while IFS=$'\t' read -r slowo ile ost; do
        rodzaj="$(type -t -- "$slowo" 2>/dev/null)" || rodzaj=""
        case "$rodzaj" in builtin | keyword) continue ;; esac
        cel="$(historia_rozpoznaj "$slowo")"
        case "$cel" in
            nieznane)
                # Ścieżka (./skrypt, katalog w fish) to własny skrypt albo katalog, nie program.
                case "$slowo" in
                    */*) ;;
                    *) printf 'nieznane\t%s\t%s\n' "$slowo" "$ile" >>"$tymcz/nieznane" ;;
                esac
                ;;
            flatpak:*) printf 'terminal\t%s\t%s\t%s\n' "${cel#flatpak:}" "$ile" "$ost" ;;
            *) printf '%s\t%s\t%s\n' "$cel" "$ile" "$ost" >>"$tymcz/sciezki" ;;
        esac
    done < <({
        historia_fish "$HOME/.local/share/fish/fish_history"
        historia_bash "$HOME/.bash_history"
    } | historia_zlicz)
    [ -s "$tymcz/sciezki" ] || return 0
    cut -f1 "$tymcz/sciezki" | pacman_wlasciciele | paste - "$tymcz/sciezki" |
        awk -F '\t' -v OFS='\t' '$2 != "-" { print "terminal", $2, $4, $5 }'
}

# _uzywanie_autostart MAPA
# Wyjście: linie „pewny <id> autostart” dla włączonych wpisów ~/.config/autostart. Wpis o nazwie
# pliku z MAPY należy do jego paczki; inny (np. własny syncthing.desktop) – do paczki programu
# z pierwszego słowa Exec= (albo do Flatpaka przy „flatpak run”). Program spoza paczek: pomijany.
_uzywanie_autostart() {
    local mapa="$1" nazwa id wpis slowo cel
    local -a sciezki=()
    while IFS= read -r nazwa; do
        id="$(awk -F '\t' -v n="$nazwa" '$1 == n { print $2; exit }' "$mapa")"
        if [ -n "$id" ]; then
            printf 'pewny\t%s\tautostart\n' "$id"
            continue
        fi
        wpis="$(desktop_pole "$HOME/.config/autostart/$nazwa" "Desktop Entry" Exec || true)"
        slowo="$(historia_pierwsze_slowo "$wpis")" || continue
        cel="$(historia_rozpoznaj "$slowo")"
        case "$cel" in
            flatpak:*) printf 'pewny\t%s\tautostart\n' "${cel#flatpak:}" ;;
            /*) sciezki+=("$cel") ;;
        esac
    done < <(autostart_wpisy)
    [ "${#sciezki[@]}" -gt 0 ] || return 0
    printf '%s\n' "${sciezki[@]}" | pacman_wlasciciele |
        awk -F '\t' -v OFS='\t' '$2 != "-" { print "pewny", $2, "autostart" }'
}
