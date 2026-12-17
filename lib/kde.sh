# shellcheck shell=bash
# Odczyt bazy KDE (kactivitymanagerd) i przypisanie zdarzeń do plików .desktop.
# Wczytanie pliku tylko definiuje funkcje. Bazę otwieramy wyłącznie do odczytu (mode=ro).

# Buduje URI SQLite tylko do odczytu dla ścieżki; koduje znaki, które URI by zinterpretował.
# Wejście: ścieżka pliku. Wyjście: file:<ścieżka>?mode=ro
_kde_uri_ro() {
    local sciezka="$1"
    sciezka="${sciezka//%/%25}"
    sciezka="${sciezka//\?/%3F}"
    sciezka="${sciezka//#/%23}"
    printf 'file:%s?mode=ro\n' "$sciezka"
}

# Wykonuje zapytanie na bazie tylko do odczytu, bez ~/.sqliterc, kolumny rozdzielone tabulatorem.
# Wejście: BAZA ZAPYTANIE. Wyjście: wiersze wyniku.
_kde_sql() {
    sqlite3 -init /dev/null -batch -noheader -separator $'\t' "$(_kde_uri_ro "$1")" "$2"
}

# Wypisuje zdarzenia z bazy KDE, posortowane.
# Wejście: BAZA (ścieżka do pliku database). Wyjście: wiersze
#   uruchomienie\t<plik>.desktop\t<start>   – zasób applications:<plik>.desktop
#   plik\t<initiatingAgent>\t<start>        – każdy inny zasób
#   wynik\t<plik>.desktop\t-                – applications:* z sumą cachedScore > 0 i bez zdarzeń
# Brak pliku albo bazy bez tabeli ResourceEvent: nic, kod 0.
kde_zdarzenia() {
    local baza="$1" tabele zapytanie
    [[ -f $baza ]] || return 0
    tabele=$(_kde_sql "$baza" "SELECT name FROM sqlite_master WHERE type='table'")
    grep -qx 'ResourceEvent' <<<"$tabele" || return 0

    zapytanie="SELECT CASE WHEN substr(targettedResource, 1, 13) = 'applications:'
                    THEN 'uruchomienie' ELSE 'plik' END AS rodzaj,
                CASE WHEN substr(targettedResource, 1, 13) = 'applications:'
                    THEN substr(targettedResource, 14) ELSE initiatingAgent END AS nazwa,
                start
            FROM ResourceEvent"
    if grep -qx 'ResourceScoreCache' <<<"$tabele"; then
        zapytanie+=" UNION ALL
            SELECT 'wynik', substr(zasob, 14), '-'
            FROM (SELECT targettedResource AS zasob, sum(cachedScore) AS suma
                  FROM ResourceScoreCache
                  WHERE substr(targettedResource, 1, 13) = 'applications:'
                  GROUP BY targettedResource)
            WHERE suma > 0
              AND zasob NOT IN (SELECT targettedResource FROM ResourceEvent
                                WHERE targettedResource IS NOT NULL)"
    fi
    _kde_sql "$baza" "$zapytanie ORDER BY 1, 2, 3"
}

# Łączy formy nazwy agenta: zdejmuje przedrostek org.kde. (org.kde.gwenview → gwenview).
# Wejście: NAZWA. Wyjście: nazwa bez przedrostka, inne nazwy bez zmian.
kde_nazwa_agenta() {
    printf '%s\n' "${1#org.kde.}"
}

# Katalogi z plikami .desktop programów, w kolejności szukania.
# Wyjście: po jednej ścieżce w wierszu.
_kde_katalogi_desktop() {
    printf '%s\n' "${MIGRACJA_ROOT:-}/usr/share/applications" \
        "${MIGRACJA_ROOT:-}/var/lib/flatpak/exports/share/applications" \
        "$HOME/.local/share/flatpak/exports/share/applications"
}

# Szuka pliku .desktop programu: <nazwa>.desktop, potem org.kde.<nazwa>.desktop,
# potem plik, którego Exec= z [Desktop Entry] ma pierwsze słowo o basename równym nazwie.
# Wejście: NAZWA. Wyjście: sama nazwa pliku .desktop; bez dopasowania nic i kod 1.
kde_agent_na_desktop() {
    local nazwa="$1" katalog kandydat
    local -a katalogi pliki
    [[ -n $nazwa ]] || return 1
    mapfile -t katalogi < <(_kde_katalogi_desktop)

    if [[ $nazwa != */* ]]; then
        for kandydat in "$nazwa.desktop" "org.kde.$nazwa.desktop"; do
            for katalog in "${katalogi[@]}"; do
                if [[ -f $katalog/$kandydat ]]; then
                    printf '%s\n' "$kandydat"
                    return 0
                fi
            done
        done
    fi

    for katalog in "${katalogi[@]}"; do
        pliki=("$katalog"/*.desktop)
        [[ -f ${pliki[0]} ]] || continue
        kandydat=$(awk -v nazwa="$nazwa" '
            FNR == 1 { sekcja = "" }
            /^\[/ { sekcja = $0; next }
            sekcja == "[Desktop Entry]" && /^Exec[ \t]*=/ {
                komenda = $0
                sub(/^Exec[ \t]*=[ \t]*/, "", komenda)
                split(komenda, slowa, /[ \t]+/)
                program = slowa[1]
                gsub(/"/, "", program)
                sub(/.*\//, "", program)
                if (program == nazwa) {
                    plik = FILENAME
                    sub(/.*\//, "", plik)
                    print plik
                    exit
                }
                nextfile
            }' "${pliki[@]}")
        if [[ -n $kandydat ]]; then
            printf '%s\n' "$kandydat"
            return 0
        fi
    done
    return 1
}

# Zlicza użycie programów z bazy KDE: uruchomienia, otwarte pliki (agent → .desktop)
# i wyniki bez zdarzeń (każdy jako 1 zdarzenie).
# Wejście: BAZA. Wyjście, posortowane:
#   <plik.desktop>\t<liczba zdarzeń>\t<najnowszy start albo ->
#   pominiete\t<agent po kde_nazwa_agenta>\t<liczba>   – agenci bez pliku .desktop
# Pusta albo brakująca baza: nic, kod 0.
kde_zlicz() {
    local zdarzenia agent wspolna desktop mapa=""
    zdarzenia=$(kde_zdarzenia "$1")
    [[ -n $zdarzenia ]] || return 0

    # Mapa agent → wspólna nazwa → plik .desktop (pusty, gdy brak dopasowania).
    while IFS= read -r agent; do
        wspolna=$(kde_nazwa_agenta "$agent")
        desktop=$(kde_agent_na_desktop "$wspolna") || desktop=""
        mapa+="$agent"$'\t'"$wspolna"$'\t'"$desktop"$'\n'
    done < <(awk -F'\t' '$1 == "plik" { print $2 }' <<<"$zdarzenia" | sort -u)

    MAPA="$mapa" awk -F'\t' '
        BEGIN {
            OFS = "\t"
            n = split(ENVIRON["MAPA"], wiersze, "\n")
            for (i = 1; i <= n; i++) {
                if (wiersze[i] == "") continue
                split(wiersze[i], pola, "\t")
                wspolna[pola[1]] = pola[2]
                desktop[pola[1]] = pola[3]
            }
        }
        $1 == "plik" && desktop[$2] == "" { pominiete[wspolna[$2]]++; next }
        {
            plik = ($1 == "plik") ? desktop[$2] : $2
            liczba[plik]++
            if ($3 != "-" && (!(plik in najnowszy) || $3 + 0 > najnowszy[plik] + 0))
                najnowszy[plik] = $3
        }
        END {
            for (plik in liczba)
                print plik, liczba[plik], ((plik in najnowszy) ? najnowszy[plik] : "-") | "LC_ALL=C sort"
            close("LC_ALL=C sort")
            for (agent in pominiete)
                print "pominiete", agent, pominiete[agent] | "LC_ALL=C sort"
        }' <<<"$zdarzenia"
}
