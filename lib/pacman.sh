# shellcheck shell=bash
# Funkcje o pacmanie: repozytoria z pacman.conf, repo paczek z `pacman -Sl`, właściciele plików.
# Wczytanie pliku tylko definiuje funkcje.

# Wspólny parser pacman.conf dla awk: zmienna `sekcja` to nazwa bieżącej sekcji
# ("" przed pierwszą), `klucz` i `wartosc` to para z linii `Klucz = wartość`.
# Linie zaczynające się od `#` (także `#[multilib]` i jego `#Include`) są pomijane,
# komentarz w linii jest obcinany, spacje wokół nawiasów i `=` nie mają znaczenia.
# shellcheck disable=SC2016 # to program awk, $ nie jest rozwijane przez basha
_PACMAN_AWK_PARSER='
    {
        linia = $0
        sub(/#.*/, "", linia)
        gsub(/^[ \t]+|[ \t]+$/, "", linia)
        klucz = ""; wartosc = ""; nowa_sekcja = 0
        if (linia == "") next
        if (linia ~ /^\[.*\]$/) {
            sekcja = substr(linia, 2, length(linia) - 2)
            gsub(/^[ \t]+|[ \t]+$/, "", sekcja)
            nowa_sekcja = 1
        } else if (index(linia, "=") > 0) {
            klucz = substr(linia, 1, index(linia, "=") - 1)
            wartosc = substr(linia, index(linia, "=") + 1)
            gsub(/^[ \t]+|[ \t]+$/, "", klucz)
            gsub(/^[ \t]+|[ \t]+$/, "", wartosc)
        }
    }
'

# pacman_repozytoria [PLIK_CONF]
# Wejście: pacman.conf (domyślnie ${MIGRACJA_ROOT:-}/etc/pacman.conf).
# Wyjście: nazwy włączonych repozytoriów w kolejności z pliku, po jednej w linii.
pacman_repozytoria() {
    local plik="${1:-${MIGRACJA_ROOT:-}/etc/pacman.conf}"
    awk "$_PACMAN_AWK_PARSER"'
        nowa_sekcja && sekcja != "options" && !(sekcja in byla) {
            byla[sekcja] = 1
            print sekcja
        }
    ' "$plik"
}

# pacman_repo_dystrybucji NAZWA
# Kod 0, gdy NAZWA to repo dystrybucji. Kryterium (tylko po nazwie, nie po Include):
# endeavouros, cachyos i cachyos-* (np. cachyos-v3, cachyos-core-v3). Takie repo ma
# każda instalacja danej dystrybucji, więc nie trzeba go przenosić jako dodatkowe.
pacman_repo_dystrybucji() {
    case "$1" in
        endeavouros | cachyos | cachyos-*) return 0 ;;
        *) return 1 ;;
    esac
}

# pacman_repozytoria_dodatkowe [PLIK_CONF]
# Wejście: pacman.conf (domyślnie ${MIGRACJA_ROOT:-}/etc/pacman.conf).
# Wyjście: `<repo>\t<adres>` dla włączonych repo spoza core/extra/multilib i spoza repo
# dystrybucji (pacman_repo_dystrybucji). Adres to pierwszy `Server`, a bez niego pierwszy
# `Include` (ścieżka pliku mirrorlist); bez obu `-`.
pacman_repozytoria_dodatkowe() {
    local plik="${1:-${MIGRACJA_ROOT:-}/etc/pacman.conf}"
    local repo adres sekcje
    # Najpierw do zmiennej, żeby błąd awk (np. brak pliku) przerwał funkcję.
    sekcje="$(awk "$_PACMAN_AWK_PARSER"'
        nowa_sekcja && sekcja != "options" && sekcja != "core" && sekcja != "extra" \
            && sekcja != "multilib" && !(sekcja in serwer) {
            kolejnosc[++ile] = sekcja; serwer[sekcja] = ""; include[sekcja] = ""
        }
        klucz == "Server" && (sekcja in serwer) && serwer[sekcja] == "" { serwer[sekcja] = wartosc }
        klucz == "Include" && (sekcja in include) && include[sekcja] == "" { include[sekcja] = wartosc }
        END {
            for (i = 1; i <= ile; i++) {
                s = kolejnosc[i]
                adres = serwer[s] != "" ? serwer[s] : (include[s] != "" ? include[s] : "-")
                print s "\t" adres
            }
        }
    ' "$plik")" || return
    [ -n "$sekcje" ] || return 0
    while IFS=$'\t' read -r repo adres; do
        pacman_repo_dystrybucji "$repo" && continue
        printf '%s\t%s\n' "$repo" "$adres"
    done <<<"$sekcje"
}

# pacman_repo_paczek PLIK_CONF [PLIK_LISTY] < wyjście `pacman -Sl`
# Wejście: linie `<repo> <paczka> <wersja> [installed...]`; opcjonalnie plik z nazwami
# paczek (po jednej w linii) – wtedy tylko te paczki.
# Wyjście: `<paczka>\t<repo1,repo2,...>` – wszystkie repo z paczką o tej nazwie w kolejności
# repozytoriów z PLIK_CONF (repo nieobecne w pliku na końcu, w kolejności z wejścia),
# posortowane po nazwie paczki (LC_ALL=C).
pacman_repo_paczek() {
    local plik_conf="$1" plik_listy="${2:-}" kolejnosc
    kolejnosc="$(pacman_repozytoria "$plik_conf")" || return
    if [ -n "$plik_listy" ] && [ ! -r "$plik_listy" ]; then
        echo "pacman_repo_paczek: nie mogę czytać $plik_listy" >&2
        return 1
    fi
    awk -v kolejnosc="$kolejnosc" -v plik_listy="$plik_listy" '
        BEGIN {
            ile_repo = split(kolejnosc, repo, "\n")
            for (i = 1; i <= ile_repo; i++) pozycja[repo[i]] = i
            if (plik_listy != "") {
                filtr = 1
                while ((getline nazwa < plik_listy) > 0) {
                    gsub(/^[ \t]+|[ \t]+$/, "", nazwa)
                    if (nazwa != "") chcemy[nazwa] = 1
                }
            }
        }
        NF >= 2 {
            r = $1; p = $2
            if (filtr && !(p in chcemy)) next
            if (!(r in pozycja)) pozycja[r] = ++ile_repo
            if ((p SUBSEP r) in jest) next
            jest[p, r] = 1
            n = ++ile[p]; lista[p, n] = r
            # Wstawianie w miejsce zgodne z kolejnością repozytoriów.
            while (n > 1 && pozycja[lista[p, n - 1]] > pozycja[r]) {
                lista[p, n] = lista[p, n - 1]; n--
            }
            lista[p, n] = r
        }
        END {
            for (p in ile) {
                wiersz = lista[p, 1]
                for (i = 2; i <= ile[p]; i++) wiersz = wiersz "," lista[p, i]
                print p "\t" wiersz
            }
        }
    ' | LC_ALL=C sort -t $'\t' -k1,1
}

# pacman_wlasciciele < ścieżki plików (po jednej w linii; puste linie pomijane)
# Woła `pacman -Qo` raz dla wszystkich ścieżek (z LC_ALL=C, żeby komunikaty były po angielsku).
# Wyjście: `<ścieżka>\t<paczka>` w kolejności wejścia; plik bez właściciela (albo nieistniejący)
# → `<ścieżka>\t-`. pacman kończy się kodem ≠ 0, gdy któraś ścieżka nie ma właściciela –
# to nie jest błąd funkcji. Błąd zwraca tylko, gdy nie da się uruchomić pacmana.
pacman_wlasciciele() {
    local -a sciezki=()
    local sciezka wynik kod=0
    while IFS= read -r sciezka; do
        if [ -n "$sciezka" ]; then
            sciezki+=("$sciezka")
        fi
    done
    [ "${#sciezki[@]}" -gt 0 ] || return 0
    wynik="$(LC_ALL=C pacman -Qo -- "${sciezki[@]}" 2>/dev/null)" || kod=$?
    if [ "$kod" -eq 126 ] || [ "$kod" -eq 127 ]; then
        echo "pacman_wlasciciele: nie da się uruchomić pacman (kod $kod)" >&2
        return 1
    fi
    # Linia pacmana: `<ścieżka> is owned by <paczka> <wersja>`. Katalog pacman wypisuje
    # z końcowym `/`, więc dopasowanie jest też bez niego. Pierwszy właściciel wygrywa.
    printf '%s\n' "${sciezki[@]}" | awk -v wynik="$wynik" '
        function bez_ukosnika(s) { sub(/\/+$/, "", s); return s }
        BEGIN {
            ile = split(wynik, linie, "\n")
            for (i = 1; i <= ile; i++) {
                if (match(linie[i], / is owned by [^ ]+ [^ ]+$/)) {
                    s = bez_ukosnika(substr(linie[i], 1, RSTART - 1))
                    split(substr(linie[i], RSTART + 13), czesci, " ")
                    if (!(s in wlasciciel)) wlasciciel[s] = czesci[1]
                }
            }
        }
        {
            s = bez_ukosnika($0)
            print $0 "\t" ((s in wlasciciel) ? wlasciciel[s] : "-")
        }
    '
}
