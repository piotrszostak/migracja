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

_SKROTY_LIB="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=lib/desktop.sh
source "$_SKROTY_LIB/desktop.sh"
# shellcheck source=lib/pacman.sh
source "$_SKROTY_LIB/pacman.sh"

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

# _skroty_nazwa PLIK SEKCJA – Name= z [SEKCJI] w języku z LC_ALL/LC_MESSAGES/LANG
# (Name[pl_PL], potem Name[pl]), a bez tłumaczenia zwykłe Name=. Kod 1, gdy nie ma żadnego.
_skroty_nazwa() {
    local jezyk="${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}"
    jezyk="${jezyk%%.*}"
    jezyk="${jezyk%%@*}"
    case "$jezyk" in
        "" | C | POSIX) ;;
        *)
            desktop_pole "$1" "$2" "Name[$jezyk]" && return 0
            if [ "${jezyk%%_*}" != "$jezyk" ]; then
                desktop_pole "$1" "$2" "Name[${jezyk%%_*}]" && return 0
            fi
            ;;
    esac
    desktop_pole "$1" "$2" Name
}

# _skroty_znajdz PLIK.desktop
# Jak desktop_znajdz, ale gdy pliku nie ma w menu, szuka też w ${MIGRACJA_ROOT:-}/usr/share/
# kglobalaccel: tam Plasma 6 trzyma pliki skrótów swoich części (np. org.kde.krunner.desktop).
_skroty_znajdz() {
    local kod=0 globalny="${MIGRACJA_ROOT:-}/usr/share/kglobalaccel/$1"
    desktop_znajdz "$1" || kod=$?
    [ "$kod" -ne 0 ] || return 0
    if [ -f "$globalny" ]; then
        printf 'system\t%s\t%s\n' "$globalny" "$globalny"
        return 0
    fi
    return "$kod"
}

# _skroty_programy < wiersze skroty_czytaj
# Wyjście dla każdego wiersza "uslugi" (format pośredni dla skroty_zmiany):
#   <rodzaj> <plik.desktop> <nazwa> <akcja> <nazwa akcji> <obecne> <domyślne> <właściciel>
#   rodzaj: program, brak_programu albo wlasny; właściciel: ścieżka systemowa pliku .desktop
#   (do zamiany na paczkę), identyfikator Flatpaka albo -.
_skroty_programy() {
    local rodzaj plik akcja obecne znaleziony kod zrodlo czytany systemowy nazwa opis domyslne wlasciciel
    while IFS=$'\t' read -r rodzaj plik akcja obecne; do
        [ "$rodzaj" = uslugi ] || continue
        kod=0
        znaleziony="$(_skroty_znajdz "$plik")" || kod=$?
        if [ "$kod" -ne 0 ]; then
            rodzaj=brak_programu
            [ "$kod" -ne 2 ] || rodzaj=wlasny
            printf '%s\t%s\t-\t%s\t-\t%s\t-\t-\n' "$rodzaj" "$plik" "$akcja" "$obecne"
            continue
        fi
        IFS=$'\t' read -r zrodlo czytany systemowy <<<"$znaleziony"
        nazwa="$(_skroty_nazwa "$czytany" "Desktop Entry")" || nazwa=-
        opis=-
        if [ "$akcja" != _launch ]; then
            opis="$(_skroty_nazwa "$czytany" "Desktop Action $akcja")" || opis=-
        fi
        domyslne="$(desktop_skrot_domyslny "$czytany" "$akcja" |
            awk 'length($0) { printf "%s%s", (n++ ? "\037" : ""), $0 }')"
        case "$zrodlo" in
            flatpak-*) wlasciciel="${plik%.desktop}" ;;
            *) wlasciciel="$systemowy" ;;
        esac
        printf 'program\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$plik" "$nazwa" "$akcja" "$opis" \
            "$obecne" "$domyslne" "$wlasciciel"
    done
}

# skroty_zmiany [PLIK] – zmienione skróty do zapisu w eksporcie (pkt 14 planu); domyślnie
# $HOME/.config/kglobalshortcutsrc.
# Wyjście (pola rozdzielone tabulatorem):
#   <rodzaj> <komponent> <grupa> <akcja> <opis> <obecne> <domyślne> <dodane> <odebrane> <paczka>
#   rodzaj: zwykly; krohnkite (komponent kwin, akcja od „Krohnkite”); program (sekcja [services]);
#     brak_programu (pliku .desktop nie ma); wlasny (plik tylko w ~/.local/share/applications).
#   Dla programów: komponent = plik .desktop, grupa = Name= (w języku systemu), opis = nazwa akcji
#     innej niż _launch, paczka = paczka albo Flatpak z plikiem .desktop. Domyślne z X-KDE-Shortcuts=.
#   Klawisze rozdzielone \x1f; dodane w kolejności obecnych, odebrane w kolejności domyślnych.
#   Pole bez wartości: -. Kolejność: zwykłe skróty jak w pliku, potem programy jak w pliku.
#   Program bez różnicy (zbiory równe) jest pominięty; brak_programu i wlasny tylko z klawiszem.
skroty_zmiany() {
    local plik="${1:-$HOME/.config/kglobalshortcutsrc}" wiersze posrednie wlasciciele
    wiersze="$(skroty_czytaj "$plik")" || return
    posrednie="$(
        _skroty_parsuj zmienione "$plik" | awk -F'\t' -v OFS='\t' '{
            rodzaj = ($2 == "kwin" && $4 ~ /^Krohnkite/) ? "krohnkite" : "zwykly"
            print rodzaj, $2, $3, $4, ($7 == "" ? "-" : $7), $5, $6, "-"
        }'
        _skroty_programy <<<"$wiersze"
    )" || return
    wlasciciele="$(awk -F'\t' '$1 == "program" && $8 ~ /^\// { print $8 }' <<<"$posrednie" |
        pacman_wlasciciele)" || return
    awk -F'\t' -v OFS='\t' '
        # Wejście: klawisze rozdzielone \x1f (puste i none = brak). Wyjście: tablica t, liczba.
        function klawisze(s, t,    n, i, k, u) {
            n = split(s, u, "\037"); k = 0
            for (i = 1; i <= n; i++) if (u[i] != "" && u[i] != "none") t[++k] = u[i]
            return k
        }
        # Klawisze z a, których nie ma w b, w kolejności a; połączone \x1f.
        function roznica(a, b,    ta, tb, na, nb, i, j, w, jest) {
            na = klawisze(a, ta); nb = klawisze(b, tb); w = ""
            for (i = 1; i <= na; i++) {
                jest = 0
                for (j = 1; j <= nb; j++) if (ta[i] == tb[j]) jest = 1
                if (!jest) w = (w == "" ? "" : w "\037") ta[i]
            }
            return w
        }
        function albo_kreska(s) { return (s == "" || s == "none") ? "-" : s }
        FNR == NR { if ($2 != "-") paczka[$1] = $2; next }
        $0 == "" { next }
        {
            dodane = roznica($6, $7); odebrane = roznica($7, $6)
            if ($1 == "program" && dodane == "" && odebrane == "") next
            if ($1 == "brak_programu" || $1 == "wlasny") {
                if (albo_kreska($6) == "-") next
                dodane = ""; odebrane = ""
            }
            p = $8
            if (p ~ /^\//) p = (p in paczka) ? paczka[p] : "-"
            print $1, $2, $3, $4, $5, albo_kreska($6), albo_kreska($7), albo_kreska(dodane),
                albo_kreska(odebrane), p
        }
    ' <(printf '%s\n' "$wlasciciele") <(printf '%s\n' "$posrednie")
}

# skroty_lista < wyjście skroty_zmiany albo skroty_oznacz (linie od „#” pomijane)
# Wyjście: lista skrótów do ręcznego ustawienia dla człowieka (pkt 15 planu): nagłówek, grupy
# „Zwykłe skróty”, „Skróty programów”, „Skróty Krohnkite”, „Odebrane klawisze” (puste pominięte),
# każda pozycja z polem „[ ] ”, a pod listą instrukcja. Odebrane klawisze: wpisy bez dodanych
# klawiszy (poza Krohnkite). Wpisy brak_programu i wlasny nie trafiają na listę. Uwaga
# z jedenastego pola (skroty_oznacz) w nawiasie na końcu pozycji.
# Bez pozycji: „Brak zmienionych skrótów.” bez instrukcji.
skroty_lista() {
    local lista
    lista="$(awk -F'\t' '
        function pokaz(s) { gsub(/\037/, ", ", s); return s }
        # Klawisze z a bez tych z b (pola z „-” = brak), w kolejności a, do pokazania.
        function bez(a, b,    ta, tb, na, nb, i, j, w, jest) {
            na = (a == "-") ? 0 : split(a, ta, "\037"); nb = (b == "-") ? 0 : split(b, tb, "\037")
            w = ""
            for (i = 1; i <= na; i++) {
                jest = 0
                for (j = 1; j <= nb; j++) if (ta[i] == tb[j]) jest = 1
                if (!jest) w = (w == "" ? "" : w ", ") ta[i]
            }
            return w
        }
        function zostaw(domyslne, odebrane,    z) {
            z = bez(domyslne, odebrane)
            return (z == "") ? "" : " (zostaw " z ")"
        }
        /^#/ { next }
        $1 != "zwykly" && $1 != "krohnkite" && $1 != "program" { next }
        {
            uwaga = (NF >= 11 && $11 != "-") ? " (" $11 ")" : ""
            if ($1 == "program")
                etykieta = "Program " ($3 != "-" ? $3 : $2) ($5 != "-" ? " › " $5 : "")
            else
                etykieta = $3 " › " ($5 != "-" ? $5 : $4)
            if ($1 != "krohnkite" && $8 == "-" && $9 != "-") {
                g = 4; co = "usuń " pokaz($9) zostaw($7, $9)
            } else if ($1 == "program") {
                g = 2; co = "dodaj " pokaz($8) ($9 != "-" ? ", usuń " pokaz($9) : "") zostaw($7, $9)
            } else {
                g = ($1 == "zwykly") ? 1 : 3
                co = "ustaw " pokaz($6) " (domyślnie: " ($7 == "-" ? "brak" : pokaz($7)) ")"
            }
            poz[g] = poz[g] "[ ] " etykieta " — " co uwaga "\n"
        }
        END {
            tytul[1] = "Zwykłe skróty"; tytul[2] = "Skróty programów"
            tytul[3] = "Skróty Krohnkite"; tytul[4] = "Odebrane klawisze"
            for (g = 1; g <= 4; g++) if (g in poz) printf "\n%s\n%s", tytul[g], poz[g]
        }
    ')" || return
    echo "Skróty klawiszowe do ustawienia ręcznie"
    if [ -z "$lista" ]; then
        printf '\nBrak zmienionych skrótów.\n'
        return 0
    fi
    printf '%s\n' "$lista"
    cat <<'KONIEC'

Jak ustawić
Nazwy w Ustawieniach systemowych po polsku, w nawiasie po angielsku.
1. Otwórz edytor skrótów komendą: systemsettings kcm_keys
   (albo Ustawienia systemowe → Klawiatura → Skróty; Keyboard → Shortcuts).
2. Zwykły skrót: wpisz opis akcji w wyszukiwarkę, wybierz akcję, dodaj własny skrót
   i naciśnij klawisz. Odebrany klawisz: usuń skrót domyślny.
3. Skrót programu: wyszukaj program po nazwie. Gdy go nie ma na liście:
   „Dodaj nowy → Aplikacja” (Add New → Application), wybierz program i ustaw klawisz.
4. Gdy klawisz jest zajęty, KDE zapyta, czy odebrać go innej akcji.
5. Krohnkite: najpierw zainstaluj go i włącz (Zarządzanie oknami → Skrypty KWin;
   Window Management → KWin Scripts). Jego skróty pojawią się dopiero wtedy, w grupie KWin,
   pod hasłem „Krohnkite”.
6. Zmiany zapisuje przycisk „Zastosuj” („Apply”).
KONIEC
}

# skroty_oznacz KROHNKITE_GOTOWY < wyjście skroty_zmiany
# KROHNKITE_GOTOWY: tak albo nie. Wyjście: te same wiersze z jedenastym polem – uwagą do listy
# na nowym systemie (pkt 15 planu): „najpierw zainstaluj <paczka>” przy programie, którego pliku
# .desktop tu nie ma (bez znanej paczki: „najpierw zainstaluj program”); „najpierw zainstaluj
# i włącz Krohnkite” przy skrótach Krohnkite, gdy KROHNKITE_GOTOWY to nie; inaczej „-”.
# Linie od „#” bez zmian, puste pominięte.
skroty_oznacz() {
    local gotowy="$1" wiersze plik brakujace=""
    wiersze="$(cat)"
    while IFS= read -r plik; do
        _skroty_znajdz "$plik" >/dev/null || brakujace+="$plik"$'\n'
    done < <(awk -F'\t' '$1 == "program" { print $2 }' <<<"$wiersze")
    awk -F'\t' -v OFS='\t' -v gotowy="$gotowy" -v brakujace="$brakujace" '
        BEGIN { n = split(brakujace, t, "\n"); for (i = 1; i <= n; i++) if (t[i] != "") brak[t[i]] = 1 }
        NF == 0 { next }
        /^#/ { print; next }
        {
            u = "-"
            if ($1 == "program" && ($2 in brak)) u = "najpierw zainstaluj " ($10 != "-" ? $10 : "program")
            else if ($1 == "krohnkite" && gotowy != "tak") u = "najpierw zainstaluj i włącz Krohnkite"
            print $0, u
        }
    ' <<<"$wiersze"
}

# skroty_sciaga < wyjście skroty_zmiany (linie od „#” pomijane)
# Wyjście: ściąga dla menedżera okien albo innego pulpitu (pkt 18 planu): grupy „Programy”
# i „Akcje” (zwykłe i Krohnkite) z obecnymi klawiszami „klawisze — co robi”, bez instrukcji
# Ustawień systemowych KDE. Pomija wpisy bez obecnych klawiszy (odebrane), brak_programu
# i wlasny. Bez pozycji: „Brak zmienionych skrótów.”.
skroty_sciaga() {
    local lista
    lista="$(awk -F'\t' '
        function pokaz(s) { gsub(/\037/, ", ", s); return s }
        /^#/ || NF < 10 || $6 == "-" { next }
        $1 == "program" {
            nazwa = ($3 != "-") ? $3 : $2
            co = ($4 == "_launch") ? "uruchom " nazwa : nazwa " › " ($5 != "-" ? $5 : $4)
            p = p pokaz($6) " — " co ($10 != "-" ? " (" $10 ")" : "") "\n"
            next
        }
        $1 == "zwykly" { a = a pokaz($6) " — " $3 " › " ($5 != "-" ? $5 : $4) "\n"; next }
        $1 == "krohnkite" { a = a pokaz($6) " — " ($5 != "-" ? $5 : $4) "\n" }
        END {
            if (p != "") printf "\nProgramy\n%s", p
            if (a != "") printf "\nAkcje\n%s", a
        }
    ')" || return
    echo "Ściąga: skróty klawiszowe z KDE do przeniesienia do konfiguracji menedżera okien"
    if [ -z "$lista" ]; then
        printf '\nBrak zmienionych skrótów.\n'
        return 0
    fi
    printf '%s\n' "$lista"
    printf '\nMeta = klawisz Windows (Super). Wpisz te skróty w konfiguracji swojego menedżera okien,\nw jego składni.\n'
}
