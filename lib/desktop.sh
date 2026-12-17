# shellcheck shell=bash
# Czytanie plików .desktop (menu programów), szukanie ich w katalogach systemowych,
# Flatpaka i użytkownika oraz wpisy autostartu. Wczytanie pliku tylko definiuje funkcje.

# desktop_pole PLIK SEKCJA KLUCZ
# Wypisuje wartość KLUCZA z [SEKCJI] (np. "Desktop Entry", "Desktop Action nowe-okno").
# Pomija klucze zlokalizowane (Name[pl]=), komentarze i spacje wokół "=".
# Kod 1 i pusto, gdy klucza (albo pliku) nie ma.
desktop_pole() {
    local plik="$1" sekcja="$2" klucz="$3"
    [ -r "$plik" ] || return 1
    awk -v sekcja="[$sekcja]" -v klucz="$klucz" '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*\[/ { sub(/[[:space:]]+$/, ""); w_sekcji = ($0 == sekcja); next }
        w_sekcji {
            poz = index($0, "=")
            if (poz == 0) next
            k = substr($0, 1, poz - 1); gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
            if (k != klucz) next
            w = substr($0, poz + 1); gsub(/^[[:space:]]+|[[:space:]]+$/, "", w)
            print w; znaleziony = 1; exit
        }
        END { exit !znaleziony }
    ' "$plik"
}

# desktop_znajdz NAZWA.desktop
# Szuka pliku w kolejności: system, flatpak-system, flatpak-uzytkownik.
# Wypisuje: <źródło>\t<ścieżka do czytania>\t<ścieżka systemowa>.
# Ścieżka do czytania to plik z ~/.local/share/applications, gdy go nadpisuje.
# Kod 2, gdy plik jest tylko u użytkownika (własny program); kod 1, gdy nie ma go nigdzie.
desktop_znajdz() {
    local nazwa="$1" zrodlo katalog czytany
    local uzytkownika="$HOME/.local/share/applications/$nazwa"
    for zrodlo in system flatpak-system flatpak-uzytkownik; do
        case "$zrodlo" in
            system) katalog="${MIGRACJA_ROOT:-}/usr/share/applications" ;;
            flatpak-system) katalog="${MIGRACJA_ROOT:-}/var/lib/flatpak/exports/share/applications" ;;
            flatpak-uzytkownik) katalog="$HOME/.local/share/flatpak/exports/share/applications" ;;
        esac
        if [ -f "$katalog/$nazwa" ]; then
            czytany="$katalog/$nazwa"
            # Nadpisanie przez użytkownika: menu pokazuje jego plik, paczka zostaje systemowa.
            [ -f "$uzytkownika" ] && czytany="$uzytkownika"
            printf '%s\t%s\t%s\n' "$zrodlo" "$czytany" "$katalog/$nazwa"
            return 0
        fi
    done
    # Tylko u użytkownika = własny program (poza zakresem narzędzia).
    [ -f "$uzytkownika" ] && return 2
    return 1
}

# desktop_widoczny PLIK
# Kod 0, gdy program jest pokazany w menu (bez NoDisplay=true i bez Hidden=true), inaczej 1.
desktop_widoczny() {
    local plik="$1"
    [ "$(desktop_pole "$plik" "Desktop Entry" NoDisplay || true)" = true ] && return 1
    [ "$(desktop_pole "$plik" "Desktop Entry" Hidden || true)" = true ] && return 1
    return 0
}

# desktop_kategoria PLIK
# Wypisuje polską nazwę pierwszej kategorii głównej z Categories= (dodatkowe, np. Qt, KDE,
# WebBrowser, są pomijane). Bez kategorii głównej wypisuje "Inne".
desktop_kategoria() {
    local kategorie
    kategorie="$(desktop_pole "$1" "Desktop Entry" Categories || true)"
    awk -v lista="$kategorie" 'BEGIN {
        m["Network"] = "Internet"; m["Game"] = "Gry"; m["Office"] = "Biuro"
        m["Graphics"] = "Grafika"; m["AudioVideo"] = "Multimedia"; m["Audio"] = "Multimedia"
        m["Video"] = "Multimedia"; m["Development"] = "Programowanie"; m["Science"] = "Nauka"
        m["Education"] = "Edukacja"; m["Settings"] = "Ustawienia"; m["System"] = "System"
        m["Utility"] = "Narzędzia"
        n = split(lista, k, ";")
        for (i = 1; i <= n; i++) if (k[i] in m) { print m[k[i]]; exit }
        print "Inne"
    }'
}

# desktop_skrot_domyslny PLIK AKCJA
# Wypisuje domyślne klawisze z X-KDE-Shortcuts= po jednym w linii: dla AKCJI "_launch"
# z [Desktop Entry], dla innej z [Desktop Action AKCJA]. Brak pola → pusto, kod 0.
desktop_skrot_domyslny() {
    local plik="$1" akcja="$2" sekcja="Desktop Entry" klawisze
    [ "$akcja" = _launch ] || sekcja="Desktop Action $akcja"
    klawisze="$(desktop_pole "$plik" "$sekcja" X-KDE-Shortcuts || true)"
    [ -n "$klawisze" ] || return 0
    printf '%s\n' "$klawisze" | tr ',' '\n'
}

# autostart_wpisy [KATALOG]
# Wypisuje nazwy włączonych plików .desktop z KATALOGU (domyślnie ~/.config/autostart),
# po jednej w linii, posortowane. Pomija Hidden=true i X-GNOME-Autostart-enabled=false.
# Brak katalogu → pusto, kod 0.
autostart_wpisy() {
    local katalog="${1:-$HOME/.config/autostart}" plik
    [ -d "$katalog" ] || return 0
    for plik in "$katalog"/*.desktop; do
        [ -f "$plik" ] || continue
        [ "$(desktop_pole "$plik" "Desktop Entry" Hidden || true)" = true ] && continue
        [ "$(desktop_pole "$plik" "Desktop Entry" X-GNOME-Autostart-enabled || true)" = false ] && continue
        printf '%s\n' "${plik##*/}"
    done | LC_ALL=C sort
}

# desktop_flatpak_id NAZWA.desktop
# Wypisuje identyfikator aplikacji Flatpaka (nazwa pliku bez .desktop).
# Kod 1 i pusto, gdy plik nie pochodzi z katalogów Flatpaka.
desktop_flatpak_id() {
    local zrodlo
    zrodlo="$(desktop_znajdz "$1" | cut -f1)" || true
    case "$zrodlo" in
        flatpak-*) printf "%s\n" "${1%.desktop}" ;;
        *) return 1 ;;
    esac
}
