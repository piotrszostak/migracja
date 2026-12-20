# shellcheck shell=bash
# Pulpit nowego systemu przy imporcie (pkt 18 planu): rozpoznanie, komunikat na starcie i część
# KDE na końcu (Krohnkite, lista skrótów albo ściąga dla menedżera okien). Przy eksporcie: używane
# części Plasmy do pulpit.tsv. Wczytanie pliku tylko definiuje funkcje.

_PULPIT_LIB="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=lib/skroty.sh
source "$_PULPIT_LIB/skroty.sh"
# shellcheck source=lib/krohnkite.sh
source "$_PULPIT_LIB/krohnkite.sh"
# shellcheck source=lib/zrodla.sh
source "$_PULPIT_LIB/zrodla.sh"
# shellcheck source=lib/import.sh
source "$_PULPIT_LIB/import.sh"

# pulpit_uzywane < wyjście ranking_licz
# Wyjście: <id>\t<ostatnie> dla części pulpitu Plasma (status pulpit) ze śladami użycia (KDE albo
# terminal) albo z powodem „na pewno używany”, w kolejności rankingu.
pulpit_uzywane() {
    awk -F '\t' -v OFS='\t' '$1 == "pulpit" && ($6 + $7 > 0 || $9 != "-") { print $3, $8 }'
}

# pulpit_rozpoznaj
# Wyjście, jedna linia: `plasma` (zainstalowany plasma-desktop), `inny\t<nazwy>` (sesje logowania
# z ${MIGRACJA_ROOT:-}/usr/share/{wayland-sessions,xsessions}, Name= bez tłumaczeń, bez powtórzeń,
# alfabetycznie, po „, ”) albo `brak`.
pulpit_rozpoznaj() {
    if pacman -Q plasma-desktop >/dev/null 2>&1; then
        echo plasma
        return 0
    fi
    local plik nazwy
    nazwy="$(
        for plik in "${MIGRACJA_ROOT:-}"/usr/share/wayland-sessions/*.desktop \
            "${MIGRACJA_ROOT:-}"/usr/share/xsessions/*.desktop; do
            [ -f "$plik" ] || continue
            desktop_pole "$plik" "Desktop Entry" Name
        done | LC_ALL=C sort -fu | awk 'NF { w = (w == "" ? "" : w ", ") $0 } END { print w }'
    )"
    if [ -n "$nazwy" ]; then
        printf 'inny\t%s\n' "$nazwy"
    else
        echo brak
    fi
}

# pulpit_sprawdz RODZAJ NAZWY [PLIK_ODPOWIEDZI]
# Komunikat na starcie importu (stderr) o tym, co rozpoznano i co będzie dalej. RODZAJ i NAZWY jak
# z pulpit_rozpoznaj. Plasma i inny pulpit: kod 0. Brak: okno tak/nie z poleceniem „najpierw
# zainstaluj pulpit albo menedżer okien”, „Kontynuuj” (kod 0) albo „Przerwij” (kod 1). Z PLIK_ODPOWIEDZI
# bez okna: linia `@kontynuuj-bez-pulpitu` to kod 0, jej brak – kod 1 z podpowiedzią. Bez
# whiptail (IMPORT_WHIPTAIL): ostrzeżenie, kod 0.
pulpit_sprawdz() {
    local rodzaj="$1" nazwy="$2" odpowiedzi="${3:-}"
    local polecenie="Nie rozpoznano pulpitu ani menedżera okien: najpierw zainstaluj pulpit albo menedżer okien, potem uruchom import."
    case "$rodzaj" in
        plasma)
            echo "Pulpit nowego systemu: KDE Plasma. Ustawienia Krohnkite i lista skrótów do ustawienia – na końcu importu." >&2
            return 0
            ;;
        inny)
            echo "Pulpit nowego systemu: $nazwy (nie Plasma). Programy zainstaluję jak zwykle. Krohnkite pominięty: to dodatek do KWin, menedżera okien Plasmy. Zmienione skróty dostaniesz na końcu jako ściągę do przeniesienia ręcznie." >&2
            return 0
            ;;
    esac
    if [ -n "$odpowiedzi" ]; then
        _import_jest_odpowiedz "$odpowiedzi" @kontynuuj-bez-pulpitu && return 0
        printf 'migracja: %s\nŻeby kontynuować bez tego, dopisz do pliku odpowiedzi linię @kontynuuj-bez-pulpitu.\n' \
            "$polecenie" >&2
        return 1
    fi
    if ! command -v "${IMPORT_WHIPTAIL:-whiptail}" >/dev/null; then
        printf 'migracja: brak programu whiptail; %s Kontynuuję.\n' "$polecenie" >&2
        return 0
    fi
    if ! whiptail --title "Nie rozpoznano pulpitu" --yes-button "Kontynuuj" --no-button "Przerwij" --yesno \
        "$polecenie

Możesz też kontynuować: programy się zainstalują, a ustawienia Krohnkite i skróty zostaną tylko wypisane." 12 76; then
        printf 'Import przerwany. %s\n' "$polecenie" >&2
        return 1
    fi
}

# pulpit_przypomnienie KATALOG_EKSPORTU NAZWY
# Wyjście: części Plasmy używane na starym systemie (pulpit.tsv, linie „#” pomijane) z datą
# ostatniego użycia, z poleceniem poszukania zamienników na pulpicie NAZWY. Bez pliku albo
# bez wpisów: pusto.
pulpit_przypomnienie() {
    local plik="$1/pulpit.tsv"
    [ -f "$plik" ] || return 0
    awk -F '\t' -v nazwy="$2" '
        function data(t) { return (t ~ /^[0-9]+$/) ? strftime("%Y-%m-%d", t) : "brak" }
        /^#/ || NF == 0 { next }
        { poz = poz "  " $1 " (ostatnio " data($2) ")\n" }
        END {
            if (poz == "") exit
            print "\n== Części Plasmy używane na starym systemie =="
            print "Na " nazwy " ich nie ma; poszukaj zamienników:"
            printf "%s", poz
        }
    ' "$plik"
}

# pulpit_kde KATALOG_EKSPORTU RODZAJ NAZWY [--na-sucho]
# Część KDE na końcu importu (stdout). Inny pulpit: zdanie o pominięciu Krohnkite, ściąga
# skrótów (także do KATALOG_EKSPORTU/skroty-sciaga.txt, ścieżka na stderr) i przypomnienie
# o częściach Plasmy. Plasma albo brak: import ustawień Krohnkite (krohnkite_import) i lista
# skrótów z oznaczeniami „najpierw zainstaluj”. Eksport bez skroty.tsv (sprzed kroku 6):
# komunikat. Błąd zapisu ustawień Krohnkite przerywa z kodem ≠ 0.
pulpit_kde() {
    local katalog="$1" rodzaj="$2" nazwy="$3" na_sucho="${4:-}" gotowy=nie
    if [ "$rodzaj" = inny ]; then
        printf '\n== Skróty i Krohnkite ==\nKrohnkite pominięty: to dodatek do KWin (Plasma), a tu jest %s.\n' "$nazwy"
        if [ -f "$katalog/skroty.tsv" ]; then
            skroty_sciaga <"$katalog/skroty.tsv" >"$katalog/skroty-sciaga.txt"
            printf '\n'
            cat "$katalog/skroty-sciaga.txt"
            echo "Ściąga skrótów zapisana: $katalog/skroty-sciaga.txt" >&2
        else
            echo "Eksport nie ma zapisanych skrótów (starszy eksport)."
        fi
        pulpit_przypomnienie "$katalog" "$nazwy"
        return 0
    fi
    if [ -f "$katalog/krohnkite.tsv" ]; then
        printf '\n'
        # Błąd zapisu jest już na stderr; lista skrótów i dalsze części importu mają się wypisać.
        krohnkite_import "$katalog" ${na_sucho:+"$na_sucho"} || true
    fi
    printf '\n'
    if [ ! -f "$katalog/skroty.tsv" ]; then
        echo "Eksport nie ma zapisanych skrótów (starszy eksport)."
        return 0
    fi
    krohnkite_gotowy && gotowy=tak
    skroty_oznacz "$gotowy" <"$katalog/skroty.tsv" | skroty_lista
}
