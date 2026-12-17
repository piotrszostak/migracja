# shellcheck shell=bash
# Źródła paczek przy eksporcie: surowe listy pacmana i flatpaka, Flatpaki i ich zdalne źródła,
# sprawdzanie AUR przez API (curl) i pliki paczek spoza repo z pamięci podręcznej pacmana.
# Wczytanie pliku tylko definiuje funkcje.
#
# Zmienne (do testów i nietypowych systemów):
#   ZRODLA_FLATPAK     – nazwa komendy flatpak (domyślnie flatpak)
#   ZRODLA_AUR_PARTIA  – ile nazw w jednym zapytaniu do AUR (domyślnie 100)

ZRODLA_AUR_ADRES='https://aur.archlinux.org/rpc/v5/info'

# _zrodla_jest_flatpak
# Kod 0, gdy komenda flatpak (ZRODLA_FLATPAK) jest dostępna.
_zrodla_jest_flatpak() {
    command -v "${ZRODLA_FLATPAK:-flatpak}" >/dev/null 2>&1
}

# zrodla_surowe KATALOG
# Zapisuje nieobrobione listy (zabezpieczenie na wypadek błędu w rankingu lub wyborze):
#   KATALOG/pacman-Q.txt      – `pacman -Q` (`<paczka> <wersja>`)
#   KATALOG/pacman-Qqe.txt    – `pacman -Qqe` (jawnie zainstalowane)
#   KATALOG/pacman-Qqm.txt    – `pacman -Qqm` (spoza repo; pusty, gdy takich nie ma)
#   KATALOG/flatpak-list.txt  – `flatpak list --columns=application,version,branch,installation,origin`
#                               (aplikacje i runtime'y); bez komendy flatpak pliku nie ma.
# Błąd pacmana lub flatpaka przerywa funkcję z kodem ≠ 0.
zrodla_surowe() {
    local katalog="$1" kod=0
    mkdir -p "$katalog"
    pacman -Q >"$katalog/pacman-Q.txt" || return
    pacman -Qqe >"$katalog/pacman-Qqe.txt" || return
    # Prawdziwy pacman kończy się kodem 1, gdy nie ma żadnej paczki spoza repo.
    pacman -Qqm >"$katalog/pacman-Qqm.txt" || kod=$?
    [ "$kod" -le 1 ] || return "$kod"
    if _zrodla_jest_flatpak; then
        "${ZRODLA_FLATPAK:-flatpak}" list --columns=application,version,branch,installation,origin \
            >"$katalog/flatpak-list.txt" || return
    fi
}

# zrodla_flatpaki
# Wyjście: `<identyfikator>\t<system|user>\t<zdalne źródło>` dla każdej aplikacji Flatpaka
# (bez runtime'ów), w kolejności z flatpaka. Instalacja inna niż `user` liczy się jako system.
# Bez komendy flatpak: puste wyjście, kod 0.
zrodla_flatpaki() {
    _zrodla_jest_flatpak || return 0
    local lista
    lista="$("${ZRODLA_FLATPAK:-flatpak}" list --app --columns=application,installation,origin)" || return
    [ -n "$lista" ] || return 0
    awk -F '\t' 'NF && $1 != "" {
        print $1 "\t" (($2 == "user") ? "user" : "system") "\t" $3
    }' <<<"$lista"
}

# zrodla_flatpak_zdalne
# Wyjście: `<nazwa>\t<adres>\t<system|user>` dla każdego zdalnego źródła Flatpaka. Pole opcji
# flatpaka ma słowa po przecinku (np. `user,no-gpg-verify`): `user`, gdy jest wśród nich,
# inaczej `system`. Bez komendy flatpak: puste wyjście, kod 0.
zrodla_flatpak_zdalne() {
    _zrodla_jest_flatpak || return 0
    local lista
    lista="$("${ZRODLA_FLATPAK:-flatpak}" remotes --columns=name,url,options)" || return
    [ -n "$lista" ] || return 0
    awk -F '\t' 'NF && $1 != "" {
        rodzaj = "system"
        ile = split($3, opcje, ",")
        for (i = 1; i <= ile; i++) {
            gsub(/^[ \t]+|[ \t]+$/, "", opcje[i])
            if (opcje[i] == "user") rodzaj = "user"
        }
        print $1 "\t" $2 "\t" rodzaj
    }' <<<"$lista"
}

# _zrodla_aur_zapytaj NAZWA...
# Jedno zbiorcze zapytanie do API AUR o podane nazwy. Wyjście: nazwy, które AUR zna.
# Kod 2 przy błędzie sieci albo odpowiedzi z błędem.
_zrodla_aur_zapytaj() {
    local adres="$ZRODLA_AUR_ADRES" znak='?' nazwa odpowiedz
    for nazwa in "$@"; do
        # Nazwy paczek mają tylko [a-z0-9@._+-]; `+` w zapytaniu znaczyłby spację.
        nazwa="${nazwa//+/%2B}"
        nazwa="${nazwa//@/%40}"
        adres+="${znak}arg[]=$nazwa"
        znak='&'
    done
    # -g: nawiasy w `arg[]` są dosłowne, nie wzorcem curla.
    if ! odpowiedz="$(curl -fsS -g "$adres")"; then
        echo "zrodla_aur: AUR nieosiągalny (curl zawiódł)" >&2
        return 2
    fi
    if [[ "$odpowiedz" == *'"type":"error"'* ]]; then
        echo "zrodla_aur: AUR zwrócił błąd: $odpowiedz" >&2
        return 2
    fi
    { grep -o '"Name":"[^"]*"' <<<"$odpowiedz" || true; } | awk -F '"' '{ print $4 }'
}

# zrodla_aur < nazwy paczek (po jednej w linii; puste linie pomijane)
# Sprawdza w API AUR (rpc/v5/info), które paczki AUR zna; zapytania zbiorcze po
# ZRODLA_AUR_PARTIA nazw (domyślnie 100).
# Wyjście: nazwy znane AUR, po jednej w linii, w kolejności odpowiedzi.
# Kod 2 i komunikat na stderr, gdy AUR nieosiągalny. Puste wejście: bez zapytania, kod 0.
zrodla_aur() {
    local partia="${ZRODLA_AUR_PARTIA:-100}" nazwa
    local -a nazwy=()
    while IFS= read -r nazwa; do
        nazwa="${nazwa//[[:space:]]/}"
        [ -z "$nazwa" ] || nazwy+=("$nazwa")
    done
    local i
    for ((i = 0; i < ${#nazwy[@]}; i += partia)); do
        _zrodla_aur_zapytaj "${nazwy[@]:i:partia}" || return
    done
}

# _zrodla_katalogi_pamieci
# Wyjście: katalogi pamięci podręcznej pacmana (CacheDir z ${MIGRACJA_ROOT:-}/etc/pacman.conf,
# także kilka w jednej linii) z przedrostkiem ${MIGRACJA_ROOT:-}, po jednym w linii.
# Bez pliku albo bez CacheDir: ${MIGRACJA_ROOT:-}/var/cache/pacman/pkg.
_zrodla_katalogi_pamieci() {
    local conf="${MIGRACJA_ROOT:-}/etc/pacman.conf" katalogi="" katalog
    if [ -r "$conf" ]; then
        katalogi="$(awk "$_ZRODLA_AWK_CACHEDIR" "$conf")" || return
    fi
    [ -n "$katalogi" ] || katalogi=/var/cache/pacman/pkg
    while IFS= read -r katalog; do
        printf '%s\n' "${MIGRACJA_ROOT:-}${katalog%/}"
    done <<<"$katalogi"
}

# Program awk: wartości CacheDir z sekcji [options] pacman.conf, każda ścieżka w osobnej linii.
# shellcheck disable=SC2016 # to program awk, $ nie jest rozwijane przez basha
_ZRODLA_AWK_CACHEDIR='
    {
        linia = $0
        sub(/#.*/, "", linia)
        gsub(/^[ \t]+|[ \t]+$/, "", linia)
        if (linia ~ /^\[.*\]$/) { sekcja = linia; next }
        if (sekcja != "[options]" || index(linia, "=") == 0) next
        klucz = substr(linia, 1, index(linia, "=") - 1)
        gsub(/[ \t]+$/, "", klucz)
        if (klucz != "CacheDir") next
        ile = split(substr(linia, index(linia, "=") + 1), sciezki, /[ \t]+/)
        for (i = 1; i <= ile; i++) if (sciezki[i] != "") print sciezki[i]
    }
'

# _zrodla_plik_paczki NAZWA WERSJA KATALOGI
# Wyjście: ścieżka pierwszego pliku `<NAZWA>-<WERSJA>-<arch>.pkg.tar[.rozszerzenie]` (bez `.sig`)
# w katalogach (po jednym w linii); nic, gdy brak. Architektura to jeden człon bez `-`,
# więc `foo` nie łapie plików `foo-bar-...`.
_zrodla_plik_paczki() {
    local nazwa="$1" wersja="$2" katalogi="$3" katalog plik reszta
    while IFS= read -r katalog; do
        [ -d "$katalog" ] || continue
        for plik in "$katalog/$nazwa-$wersja-"*.pkg.tar*; do
            [ -f "$plik" ] || continue
            reszta="${plik#"$katalog/$nazwa-$wersja-"}"
            if [[ "$reszta" =~ ^[^-/]+\.pkg\.tar(\.[A-Za-z0-9]+)?$ ]]; then
                printf '%s\n' "$plik"
                return 0
            fi
        done
    done <<<"$katalogi"
}

# zrodla_spoza_repo KATALOG_PACZEK < nazwy paczek spoza repo (po jednej w linii)
# Status każdej paczki z AUR (zrodla_aur): `aur` albo `brak_zrodla`; gdy AUR nieosiągalny,
# `nieznane` i ostrzeżenie na stderr. Dla `brak_zrodla` i `nieznane` szuka w pamięci podręcznej
# pacmana pliku paczki w zainstalowanej wersji (`pacman -Q`) i kopiuje go do KATALOG_PACZEK
# (katalog powstaje dopiero, gdy jest co kopiować).
# Wyjście: `<nazwa>\t<wersja>\t<aur|brak_zrodla|nieznane>\t<nazwa pliku albo ->\t<rozmiar w
# bajtach albo ->`, posortowane po nazwie (LC_ALL=C). Paczka niezainstalowana ma wersję `-`.
zrodla_spoza_repo() {
    local katalog_paczek="$1" nazwa
    local -a nazwy=()
    while IFS= read -r nazwa; do
        nazwa="${nazwa//[[:space:]]/}"
        [ -z "$nazwa" ] || nazwy+=("$nazwa")
    done
    [ "${#nazwy[@]}" -gt 0 ] || return 0

    local znane kod=0 domyslny=brak_zrodla
    znane="$(printf '%s\n' "${nazwy[@]}" | zrodla_aur)" || kod=$?
    if [ "$kod" -eq 2 ]; then
        echo 'zrodla_spoza_repo: uwaga: nie sprawdzono AUR, status paczek: nieznane' >&2
        domyslny=nieznane
        znane=""
    elif [ "$kod" -ne 0 ]; then
        return "$kod"
    fi

    # pacman -Q kończy się kodem 1, gdy którejś paczki nie ma – to nie błąd funkcji.
    local wersje
    kod=0
    wersje="$(LC_ALL=C pacman -Q "${nazwy[@]}" 2>/dev/null)" || kod=$?
    if [ "$kod" -eq 126 ] || [ "$kod" -eq 127 ]; then
        echo "zrodla_spoza_repo: nie da się uruchomić pacman (kod $kod)" >&2
        return 1
    fi

    local katalogi
    katalogi="$(_zrodla_katalogi_pamieci)" || return
    local -A w_aur=() wersja_paczki=()
    local n w
    while IFS= read -r n; do
        [ -z "$n" ] || w_aur["$n"]=1
    done <<<"$znane"
    while read -r n w _; do
        [ -z "$n" ] || wersja_paczki["$n"]="$w"
    done <<<"$wersje"

    local status wersja plik nazwa_pliku rozmiar
    for nazwa in "${nazwy[@]}"; do
        wersja="${wersja_paczki[$nazwa]:--}"
        status="$domyslny"
        [ -z "${w_aur[$nazwa]:-}" ] || status=aur
        nazwa_pliku=- rozmiar=-
        if [ "$status" != aur ] && [ "$wersja" != - ]; then
            plik="$(_zrodla_plik_paczki "$nazwa" "$wersja" "$katalogi")"
            if [ -n "$plik" ]; then
                mkdir -p "$katalog_paczek"
                cp -- "$plik" "$katalog_paczek/" || return
                nazwa_pliku="${plik##*/}"
                rozmiar="$(wc -c <"$plik")"
                rozmiar="${rozmiar//[[:space:]]/}"
            fi
        fi
        printf '%s\t%s\t%s\t%s\t%s\n' "$nazwa" "$wersja" "$status" "$nazwa_pliku" "$rozmiar"
    done | LC_ALL=C sort -t $'\t' -k1,1 -u
}
