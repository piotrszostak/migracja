# shellcheck shell=bash
# Krohnkite (skrypt KWin do kafelkowania): wersja i ustawienia przy eksporcie (pkt 14 planu)
# oraz import ustawień (pkt 16). Wczytanie pliku tylko definiuje funkcje.

_KROHNKITE_LIB="$(dirname "${BASH_SOURCE[0]}")"
# Z lib/skroty.sh bierzemy awk-ową funkcję odescapuj (zapis KConfig), żeby nie mieć jej drugiej kopii.
# shellcheck source=lib/skroty.sh
source "$_KROHNKITE_LIB/skroty.sh"

# krohnkite_wersja
# Wypisuje wersję (KPlugin.Version z metadata.json) zainstalowanego Krohnkite: najpierw
# ~/.local/share/kwin/scripts/krohnkite, potem ${MIGRACJA_ROOT:-}/usr/share/kwin/scripts/krohnkite.
# Bez Krohnkite (albo bez pola Version): kod 1 i pusto.
krohnkite_wersja() {
    local katalog
    for katalog in "$HOME/.local/share/kwin/scripts/krohnkite" \
        "${MIGRACJA_ROOT:-}/usr/share/kwin/scripts/krohnkite"; do
        [ -f "$katalog/metadata.json" ] || continue
        # Pierwsze pole "Version" w pliku; w metadata.json skryptów KWin jest tylko w KPlugin.
        awk '
            match($0, /"Version"[[:space:]]*:[[:space:]]*"[^"]*"/) {
                w = substr($0, RSTART, RLENGTH); sub(/^"Version"[[:space:]]*:[[:space:]]*"/, "", w)
                sub(/"$/, "", w); print w; znaleziona = 1; exit
            }
            END { exit !znaleziona }
        ' "$katalog/metadata.json"
        return
    done
    return 1
}

# krohnkite_ustawienia [KWINRC] – domyślnie $HOME/.config/kwinrc.
# Wyjście: <klucz>\t<wartość> dla każdego wpisu sekcji [Script-krohnkite], w kolejności z pliku;
# wartość w zapisie KConfig z pliku (z escapowaniem, np. \s, \t), żeby import odtworzył ją
# dokładnie. Komentarze, puste linie i podsekcje ([Script-krohnkite][$i]) pominięte.
# Brak pliku albo sekcji: pusto, kod 0.
krohnkite_ustawienia() {
    local plik="${1:-$HOME/.config/kwinrc}"
    [ -f "$plik" ] || return 0
    awk '
        /^[[:space:]]*($|#)/ { next }
        /^\[/ { w_sekcji = ($0 == "[Script-krohnkite]"); next }
        w_sekcji && (p = index($0, "=")) { printf "%s\t%s\n", substr($0, 1, p - 1), substr($0, p + 1) }
    ' "$plik"
}

# _krohnkite_katalog – katalog zainstalowanego Krohnkite (z metadata.json, a gdy go nie ma, sam
# katalog); kod 1 i pusto, gdy go nie ma.
_krohnkite_katalog() {
    local katalog
    for katalog in "$HOME/.local/share/kwin/scripts/krohnkite" \
        "${MIGRACJA_ROOT:-}/usr/share/kwin/scripts/krohnkite"; do
        [ -f "$katalog/metadata.json" ] || continue
        printf '%s\n' "$katalog"
        return 0
    done
    for katalog in "$HOME/.local/share/kwin/scripts/krohnkite" \
        "${MIGRACJA_ROOT:-}/usr/share/kwin/scripts/krohnkite"; do
        [ -d "$katalog" ] || continue
        printf '%s\n' "$katalog"
        return 0
    done
    return 1
}

# krohnkite_gotowy [KWINRC] – domyślnie $HOME/.config/kwinrc.
# Kod 0, gdy Krohnkite jest zainstalowany (katalog skryptu) i włączony (krohnkiteEnabled=true
# w sekcji [Plugins] kwinrc); inaczej kod 1. Nic nie wypisuje.
krohnkite_gotowy() {
    local kwinrc="${1:-$HOME/.config/kwinrc}"
    _krohnkite_katalog >/dev/null || return 1
    [ -f "$kwinrc" ] || return 1
    awk '
        /^\[/ { w_sekcji = ($0 == "[Plugins]"); next }
        w_sekcji && $0 == "krohnkiteEnabled=true" { znaleziona = 1 }
        END { exit !znaleziona }
    ' "$kwinrc"
}

# _krohnkite_odescapuj WARTOŚĆ – wypisuje wartość po odescapowaniu KConfig (bez końcowego \n).
# Wartość idzie przez stdin, bo `awk -v` sam interpretuje ukośniki.
_krohnkite_odescapuj() {
    printf '%s\n' "$1" | awk "$_SKROTY_AWK_WSPOLNE"'
        NR == 1 { printf "%s", odescapuj($0) }
    '
}

# _krohnkite_znane_klucze KATALOG – nazwy wpisów <entry name="…"> z contents/config/main.xml,
# po jednej w linii, w kolejności z pliku. Brak pliku: pusto.
_krohnkite_znane_klucze() {
    local xml="$1/contents/config/main.xml"
    [ -f "$xml" ] || return 0
    awk '
        {
            while (match($0, /<entry[[:space:]]+name="[^"]*"/)) {
                n = substr($0, RSTART, RLENGTH)
                sub(/^<entry[[:space:]]+name="/, "", n); sub(/"$/, "", n)
                print n
                $0 = substr($0, RSTART + RLENGTH)
            }
        }
    ' "$xml"
}

# _krohnkite_przeladuj_kwin – KWin czyta kwinrc od nowa: busctl, zapasowo gdbus. Kod 1, gdy oba
# zawiodą (zwykle brak sesji Plasmy).
_krohnkite_przeladuj_kwin() {
    if command -v busctl >/dev/null 2>&1 &&
        busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1; then
        return 0
    fi
    if command -v gdbus >/dev/null 2>&1 &&
        gdbus call --session --dest org.kde.KWin --object-path /KWin \
            --method org.kde.KWin.reconfigure >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# krohnkite_import KATALOG_EKSPORTU [--na-sucho]
# Czyta z eksportu krohnkite-wersja i krohnkite.tsv (wartości w zapisie KConfig, parsowane, nie
# wczytywane), wypisuje sekcję raportu i (bez --na-sucho) zapisuje ustawienia do kwinrc przez
# kwriteconfig6 po kopii kwinrc, potem przeładowuje KWin.
# Kody: 0 w przypadkach oczekiwanych (także gdy KWin się nie przeładował); 1 przy błędzie
# kwriteconfig6 (komunikat na stderr).
krohnkite_import() {
    local katalog_eksportu="$1" na_sucho=0
    [ "${2:-}" != "--na-sucho" ] || na_sucho=1
    local kwinrc="$HOME/.config/kwinrc"

    # Ustawienia z eksportu: klucze i surowe wartości (w kolejności z pliku).
    local -a klucze=() wartosci=()
    local klucz wartosc stara_wersja="" nowa_wersja="" katalog=""
    if [ -f "$katalog_eksportu/krohnkite.tsv" ]; then
        while IFS=$'\t' read -r klucz wartosc || [ -n "$klucz" ]; do
            case "$klucz" in '' | '#'*) continue ;; esac
            klucze+=("$klucz")
            wartosci+=("$wartosc")
        done <"$katalog_eksportu/krohnkite.tsv"
    fi
    [ "${#klucze[@]}" -gt 0 ] || return 0

    if [ -f "$katalog_eksportu/krohnkite-wersja" ]; then
        read -r stara_wersja <"$katalog_eksportu/krohnkite-wersja" || true
    fi
    case "$stara_wersja" in '' | '-') stara_wersja="nieznana" ;; esac

    local i
    echo "== Krohnkite =="
    if ! krohnkite_gotowy "$kwinrc"; then
        echo "Krohnkite nie jest zainstalowany albo włączony: zainstaluj i włącz Krohnkite, potem uruchom import ponownie."
        echo "Wersja na starym systemie: $stara_wersja"
        echo "Ustawienia do przeniesienia:"
        for i in "${!klucze[@]}"; do
            printf '  %s = %s\n' "${klucze[$i]}" "$(_krohnkite_odescapuj "${wartosci[$i]}")"
        done
        return 0
    fi

    nowa_wersja="$(krohnkite_wersja)" || nowa_wersja="nieznana"
    if [ "$stara_wersja" = "$nowa_wersja" ]; then
        echo "Wersja: $nowa_wersja"
    else
        echo "Wersja: stara $stara_wersja, zainstalowana $nowa_wersja"
    fi

    # Znane klucze zainstalowanej wersji i obecne (surowe) wartości w kwinrc; ostatni wpis wygrywa.
    local -A znane=() obecne=()
    katalog="$(_krohnkite_katalog)"
    while IFS= read -r klucz; do
        [ -z "$klucz" ] || znane["$klucz"]=1
    done < <(_krohnkite_znane_klucze "$katalog")
    while IFS=$'\t' read -r klucz wartosc; do
        obecne["$klucz"]="$wartosc"
    done < <(krohnkite_ustawienia "$kwinrc")

    local -a ustawione=() nieznane=() do_ustawienia=()
    for i in "${!klucze[@]}"; do
        klucz="${klucze[$i]}"
        if [ -z "${znane[$klucz]:-}" ]; then
            nieznane+=("$i")
        elif [ -n "${obecne[$klucz]+x}" ] && [ "${obecne[$klucz]}" = "${wartosci[$i]}" ]; then
            ustawione+=("$i")
        else
            do_ustawienia+=("$i")
        fi
    done

    if [ "${#ustawione[@]}" -gt 0 ]; then
        echo "Już ustawione (${#ustawione[@]}):"
        for i in "${ustawione[@]}"; do
            printf '  %s = %s\n' "${klucze[$i]}" "$(_krohnkite_odescapuj "${wartosci[$i]}")"
        done
    fi
    if [ "${#nieznane[@]}" -gt 0 ]; then
        echo "Nieznane w tej wersji, pominięte (${#nieznane[@]}):"
        for i in "${nieznane[@]}"; do
            printf '  %s = %s\n' "${klucze[$i]}" "$(_krohnkite_odescapuj "${wartosci[$i]}")"
        done
    fi
    if [ "${#do_ustawienia[@]}" -gt 0 ]; then
        if [ "$na_sucho" -eq 1 ]; then
            echo "Zostałyby ustawione (${#do_ustawienia[@]}):"
        else
            echo "Do ustawienia (${#do_ustawienia[@]}):"
        fi
        local stara
        for i in "${do_ustawienia[@]}"; do
            klucz="${klucze[$i]}"
            if [ -n "${obecne[$klucz]+x}" ]; then
                stara="$(_krohnkite_odescapuj "${obecne[$klucz]}")"
            else
                stara="brak"
            fi
            printf '  %s: %s -> %s\n' "$klucz" "$stara" "$(_krohnkite_odescapuj "${wartosci[$i]}")"
        done
    else
        echo "Nic do ustawienia."
    fi

    [ "$na_sucho" -eq 0 ] && [ "${#do_ustawienia[@]}" -gt 0 ] || return 0

    # Kopia kwinrc (raz dziennie: istniejącej nie nadpisujemy), potem zapis klucz po kluczu.
    local kopia
    kopia="$kwinrc.bak-$(date +%F)"
    if [ -f "$kwinrc" ] && [ ! -e "$kopia" ]; then
        cp -p "$kwinrc" "$kopia"
        echo "Kopia kwinrc: $kopia"
    fi
    for i in "${do_ustawienia[@]}"; do
        # kwriteconfig6 sam escapuje, więc dostaje wartość po odescapowaniu.
        if ! kwriteconfig6 --file "$kwinrc" --group Script-krohnkite --key "${klucze[$i]}" \
            "$(_krohnkite_odescapuj "${wartosci[$i]}")"; then
            echo "Krohnkite: kwriteconfig6 nie zapisał ustawienia ${klucze[$i]}." >&2
            return 1
        fi
    done
    echo "Ustawiono ${#do_ustawienia[@]}."
    if _krohnkite_przeladuj_kwin; then
        echo "KWin przeładowany."
    else
        echo "KWin nie został przeładowany (brak sesji Plasmy?): ustawienia wczyta następne logowanie."
    fi
}
