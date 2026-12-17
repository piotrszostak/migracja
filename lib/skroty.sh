# shellcheck shell=bash
# Parsowanie pliku skrótów KDE (~/.config/kglobalshortcutsrc). Tylko odczyt.
# Wczytanie pliku definiuje funkcje i nic nie wykonuje.
#
# Format zapisu (sprawdzony na prawdziwym pliku, Plasma 6):
# - KConfig escapuje wartość: "\\" = "\", "\t" (dwa znaki) = tabulator, "\s" = spacja itd.
# - Wartość zwykłego skrótu to lista "obecne,domyślne,opis"; przecinek wewnątrz elementu
#   jest zapisany jako "\," (w pliku, po escapowaniu KConfig, widać "\\,"),
#   np. Meta+, → "Meta+\\,"; Meta+\ → "Meta+\\\\".
# - Kilka klawiszy w jednym elemencie rozdziela tabulator.

# Wspólne funkcje awk: odescapowanie KConfig, podział listy, łączenie klawiszy znakiem \x1f.
_SKROTY_AWK_WSPOLNE='
    # Wejście: surowa wartość z pliku. Wyjście: tekst po odescapowaniu KConfig.
    function odescapuj(s,    w, i, c, n) {
        w = ""
        for (i = 1; i <= length(s); i++) {
            c = substr(s, i, 1)
            if (c != "\\" || i == length(s)) { w = w c; continue }
            n = substr(s, ++i, 1)
            if (n == "\\") w = w "\\"
            else if (n == "t") w = w "\t"
            else if (n == "n") w = w "\n"
            else if (n == "r") w = w "\r"
            else if (n == "s") w = w " "
            else if (n == ";") w = w ";"
            else w = w "\\" n
        }
        return w
    }
    # Wejście: tekst listy KConfig. Wyjście: elementy w tablicy el, zwraca ich liczbę.
    # Przecinek rozdziela elementy, "\x" to dosłowny znak x.
    function podziel_liste(s, el,    k, i, c) {
        k = 1; el[k] = ""
        for (i = 1; i <= length(s); i++) {
            c = substr(s, i, 1)
            if (c == "\\" && i < length(s)) { el[k] = el[k] substr(s, ++i, 1); continue }
            if (c == ",") { el[++k] = ""; continue }
            el[k] = el[k] c
        }
        return k
    }
    # Wejście: klawisze rozdzielone tabulatorem. Wyjście: klawisze rozdzielone znakiem \x1f (nie "|", bo Meta+| to klawisz)
    # (puste pozycje pominięte; brak klawiszy zostaje pustym tekstem).
    function polacz_klawisze(s,    t, n, i, w) {
        n = split(s, t, "\t"); w = ""
        for (i = 1; i <= n; i++) if (t[i] != "") w = (w == "" ? "" : w "\037") t[i]
        return w
    }
'

# skroty_czytaj [PLIK] – domyślnie $HOME/.config/kglobalshortcutsrc.
# Wyjście (pola rozdzielone tabulatorem, kolejność jak w pliku):
#   zwykly <komponent> <nazwa grupy> <akcja> <obecne> <domyślne> <opis>
#   uslugi <plik.desktop> <akcja> <obecne>
# Klawisze w jednym polu rozdzielone znakiem \x1f (separator jednostek ASCII). W "zwykly" brak klawiszy (puste pole lub none) = "none";
# w "uslugi" puste zostaje puste, a none zostaje none (krok 6 je rozróżnia).
# Znak "|" bywa klawiszem (Meta+|), dlatego nie służy za separator.
skroty_czytaj() {
    _skroty_parsuj wszystkie "$@"
}

# _skroty_parsuj TRYB [PLIK] – wspólny parser; TRYB: wszystkie | zmienione
# (zmienione = tylko wiersze "zwykly", w których obecne ≠ domyślne jako zbiory klawiszy).
# Zbiory porównywane są przed złączeniem klawiszy w jedno pole.
_skroty_parsuj() {
    local tryb="$1"
    local plik="${2:-$HOME/.config/kglobalshortcutsrc}"
    if [[ ! -r "$plik" ]]; then
        echo "skroty: nie ma pliku skrótów: $plik" >&2
        return 1
    fi
    # Dwa przejścia: pierwsze zbiera _k_friendly_name (bywa po akcjach), drugie wypisuje.
    awk -v tryb="$tryb" "$_SKROTY_AWK_WSPOLNE"'
        function albo_none(s) { s = polacz_klawisze(s); return (s == "") ? "none" : s }
        # Wejście: dwie listy klawiszy rozdzielone tabulatorem. Wyjście: 1, gdy zbiory równe
        # (kolejność bez znaczenia; puste i none = brak klawiszy).
        function rowne_zbiory(a, b,    ta, tb, za, zb, na, nb, i, k) {
            na = split(a, ta, "\t"); nb = split(b, tb, "\t")
            for (i = 1; i <= na; i++) if (ta[i] != "" && ta[i] != "none") za[ta[i]] = 1
            for (i = 1; i <= nb; i++) if (tb[i] != "" && tb[i] != "none") zb[tb[i]] = 1
            for (k in za) if (!(k in zb)) return 0
            for (k in zb) if (!(k in za)) return 0
            return 1
        }
        FNR == 1 { przejscie++ }
        /^[[:space:]]*($|#)/ { next }
        /^\[/ { sekcja = substr($0, 2, length($0) - 2); next }
        {
            p = index($0, "=")
            akcja = substr($0, 1, p - 1)
            wartosc = odescapuj(substr($0, p + 1))
            if (akcja == "_k_friendly_name") { if (przejscie == 1) grupa[sekcja] = wartosc; next }
            if (przejscie == 1) next
            if (sekcja ~ /^services\]\[/) {
                # Skrót programu: sama lista klawiszy, bez pola domyślnego i opisu.
                if (tryb == "wszystkie")
                    printf "uslugi\t%s\t%s\t%s\n", substr(sekcja, 11), akcja, polacz_klawisze(wartosc)
                next
            }
            if (index(sekcja, "][")) next
            n = podziel_liste(wartosc, pola)
            if (tryb == "zmienione" && rowne_zbiory(pola[1], pola[2])) next
            opis = pola[3]
            for (i = 4; i <= n; i++) opis = opis "," pola[i]
            nazwa = (sekcja in grupa) ? grupa[sekcja] : sekcja
            printf "zwykly\t%s\t%s\t%s\t%s\t%s\t%s\n", sekcja, nazwa, akcja,
                albo_none(pola[1]), albo_none(pola[2]), opis
        }
    ' "$plik" "$plik"
}

# skroty_uslugi_przypisane [PLIK] – programy z przypisanym skrótem („na pewno używany”).
# Wyjście: <plik.desktop> TAB <klawisze rozdzielone \x1f>, kolejność jak w pliku;
# tylko wartości niepuste i różne od none, klawisze wszystkich akcji pliku połączone.
skroty_uslugi_przypisane() {
    local wiersze
    wiersze="$(skroty_czytaj "$@")" || return
    awk -F'\t' '
        $1 == "uslugi" && $4 != "" && $4 != "none" {
            if (!($2 in klawisze)) kolejnosc[++n] = $2
            klawisze[$2] = ($2 in klawisze) ? klawisze[$2] "\037" $4 : $4
        }
        END { for (i = 1; i <= n; i++) printf "%s\t%s\n", kolejnosc[i], klawisze[kolejnosc[i]] }
    ' <<<"$wiersze"
}

# skroty_zmienione_zwykle [PLIK] – zmienione skróty zwykłych sekcji.
# Wyjście: wiersze "zwykly" w formacie skroty_czytaj, w których obecne ≠ domyślne
# jako zbiory klawiszy (kolejność bez znaczenia), także obecne none przy domyślnym niepustym.
skroty_zmienione_zwykle() {
    _skroty_parsuj zmienione "$@"
}
