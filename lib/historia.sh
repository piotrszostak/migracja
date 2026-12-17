# shellcheck shell=bash
# Historia terminala (fish, bash): które programy są uruchamiane z terminala.
# Wczytanie pliku tylko definiuje funkcje i stałą z kodem awk.

# Kod awk: funkcja slowo(linia) zwraca słowo liczone jako program albo "".
# Pomija przedrostki (sudo, doas, env, time, nohup, exec, command, nice) z ich
# opcjami oraz przypisania ZMIENNA=wartość; "flatpak run ID" daje "flatpak:ID".
HISTORIA_AWK_SLOWO='
# Czy przedrostek P ma opcję O, która bierze osobny argument.
function _z_argumentem(p, o) {
    if (p == "sudo") return o ~ /^-[ugChpUrtDT]$/
    if (p == "doas") return o ~ /^-[uC]$/
    if (p == "env")  return o ~ /^-[uC]$/
    if (p == "nice") return o == "-n"
    if (p == "time") return o ~ /^-[fo]$/
    if (p == "exec") return o == "-a"
    return 0
}
function slowo(linia,    t, n, i, s, p) {
    n = split(linia, t, /[ \t]+/)
    i = 1
    while (i <= n && t[i] == "") i++
    p = ""
    for (; i <= n; i++) {
        s = t[i]
        if (s == "") continue
        # Opcje bieżącego przedrostka (do "--").
        if (p != "" && s ~ /^-/) {
            if (s == "--") { p = "-"; continue }
            if (p != "-" && _z_argumentem(p, s)) i++
            continue
        }
        # Przypisanie ZMIENNA=wartość (na początku albo po env).
        if (s ~ /^[A-Za-z_][A-Za-z0-9_]*=/) continue
        if (s ~ /^(sudo|doas|env|time|nohup|exec|command|nice)$/) { p = s; continue }
        sub(/[;&|]+$/, "", s)
        if (s == "flatpak" && t[i + 1] == "run") {
            for (i += 2; i <= n; i++)
                if (t[i] != "" && t[i] !~ /^-/) return "flatpak:" t[i]
            return ""
        }
        return s
    }
    return ""
}
'

# Wejście: LINIA komendy. Wyjście: słowo liczone jako program; kod 1, gdy go brak.
historia_pierwsze_slowo() {
    local slowo
    slowo=$(printf '%s\n' "$1" | awk "$HISTORIA_AWK_SLOWO"'{ print slowo($0) }')
    [ -n "$slowo" ] || return 1
    printf '%s\n' "$slowo"
}

# Wejście: PLIK historii fisha (wpisy "- cmd: ..." i "  when: N").
# Wyjście: "<słowo>\t<when>" na każdy wpis ze słowem (pierwsza linia komendy,
# po odkodowaniu \\ i \n). Brak pliku: pusto, kod 0.
historia_fish() {
    [ -f "$1" ] || return 0
    awk "$HISTORIA_AWK_SLOWO"'
        # Odkodowuje zapis fisha i zwraca pierwszą linię komendy.
        function pierwsza_linia(z,    w, i, c, d) {
            w = ""
            for (i = 1; i <= length(z); i++) {
                c = substr(z, i, 1)
                if (c == "\\" && i < length(z)) {
                    d = substr(z, ++i, 1)
                    if (d == "n") return w
                    w = w (d == "\\" ? "\\" : "\\" d)
                } else w = w c
            }
            return w
        }
        function wypisz(   s) {
            if (!jest) return
            s = slowo(pierwsza_linia(cmd))
            if (s != "") printf "%s\t%s\n", s, (when == "" ? "-" : when)
            jest = 0
        }
        /^- cmd: / { wypisz(); cmd = substr($0, 8); when = ""; jest = 1; next }
        /^  when: / { when = substr($0, 9) }
        END { wypisz() }
    ' "$1"
}

# Wejście: PLIK historii basha. Wyjście: "<słowo>\t-" na każdą różną linię
# (bez znaczników czasu "#<liczba>" i linii bez słowa). Brak pliku: pusto, kod 0.
historia_bash() {
    [ -f "$1" ] || return 0
    awk "$HISTORIA_AWK_SLOWO"'
        /^#[0-9]+$/ || widziane[$0]++ { next }
        { s = slowo($0); if (s != "") printf "%s\t-\n", s }
    ' "$1"
}

# Wejście (stdin): linie "<słowo>\t<when albo ->" z historia_fish/historia_bash.
# Wyjście: "<słowo>\t<liczba linii>\t<najnowszy when albo ->", posortowane po słowie.
historia_zlicz() {
    awk -F '\t' '
        NF >= 2 {
            ile[$1]++
            if ($2 ~ /^[0-9]+$/ && (!($1 in naj) || $2 + 0 > naj[$1] + 0)) naj[$1] = $2
        }
        END { for (s in ile) printf "%s\t%d\t%s\n", s, ile[s], ((s in naj) ? naj[s] : "-") }
    ' | LC_ALL=C sort -t "$(printf '\t')" -k1,1
}

# Wejście: SŁOWO z historia_zlicz. Wyjście: ścieżka pliku wykonywalnego z
# "command -v", "flatpak:ID" bez zmian, a w pozostałych przypadkach "nieznane".
historia_rozpoznaj() {
    local sciezka
    case "$1" in
        flatpak:*)
            printf '%s\n' "$1"
            return 0
            ;;
    esac
    sciezka=$(command -v -- "$1" 2>/dev/null) || sciezka=""
    case "$sciezka" in
        */*)
            if [ -f "$sciezka" ] && [ -x "$sciezka" ]; then
                printf '%s\n' "$sciezka"
                return 0
            fi
            ;;
    esac
    printf 'nieznane\n'
}
