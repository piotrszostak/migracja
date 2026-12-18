# shellcheck shell=bash
# Wybór programów do przeniesienia (pkt 6 planu): listy z checkboxami w whiptail, jedna na
# kategorię, plus „Bez śladów użycia”; tryb bez okienek z pliku odpowiedzi. Wczytanie pliku
# tylko definiuje funkcje.

# wybor_pozycje < ranking
# Wejście: wyjście ranking_licz (lib/ranking.sh).
# Wyjście: <lista> <id> <opis> <ON|OFF>, pola rozdzielone tabulatorem.
#   lista: kategoria w kolejności z raportu (lib/raport.sh), nieznane kategorie dalej
#     w kolejności wejścia; na końcu „Bez śladów użycia”. Pusta kategoria nie daje listy.
#   W liście: najpierw używane (ON), potem nieużywane (OFF), każde w kolejności wejścia;
#     „Bez śladów użycia” wszystkie ON, alfabetycznie. Systemowe i części pulpitu Plasma pominięte.
#   opis: data ostatniego użycia RRRR-MM-DD (strefa z TZ) albo „brak”,
#     dalej „ [flatpak]” dla Flatpaka i „ · <powód>”, gdy powód różny od „-”.
wybor_pozycje() {
    awk -F '\t' '
        BEGIN {
            n = split("Internet Gry Biuro Grafika Multimedia Programowanie Nauka Edukacja Ustawienia System Narzędzia Inne Terminal", kol, " ")
            for (i = 1; i <= n; i++) pozycja[kol[i]] = i
            nkat = n
        }
        function opis(    o) {
            o = ($8 ~ /^[0-9]+$/) ? strftime("%Y-%m-%d", $8) : "brak"
            if ($4 == "flatpak") o = o " [flatpak]"
            if ($9 != "-") o = o " · " $9
            return o
        }
        $1 == "bez_sladow" { bez[++nbez] = $3; bezop[$3] = opis(); next }
        $1 == "uzywany" || $1 == "nieuzywany" {
            k = $2
            if (!(k in pozycja)) { kol[++nkat] = k; pozycja[k] = nkat }
            linia = k "\t" $3 "\t" opis() "\t" (($1 == "uzywany") ? "ON" : "OFF")
            if ($1 == "uzywany") uz[k, ++nu[k]] = linia
            else nie[k, ++nn[k]] = linia
        }
        END {
            for (i = 1; i <= nkat; i++) {
                k = kol[i]
                for (j = 1; j <= nu[k]; j++) print uz[k, j]
                for (j = 1; j <= nn[k]; j++) print nie[k, j]
            }
            # Sortowanie przez wstawianie: list „bez śladów” jest kilkadziesiąt pozycji.
            for (i = 2; i <= nbez; i++) {
                s = bez[i]
                for (j = i - 1; j >= 1 && bez[j] > s; j--) bez[j + 1] = bez[j]
                bez[j + 1] = s
            }
            for (i = 1; i <= nbez; i++) print "Bez śladów użycia\t" bez[i] "\t" bezop[bez[i]] "\tON"
        }
    '
}

# wybor_whiptail PLIK_POZYCJI [TEKST]
# PLIK_POZYCJI: wyjście wybor_pozycje. TEKST: objaśnienie nad listą (domyślnie to z eksportu).
# Dla każdej listy jedno okno `whiptail --checklist` z tytułem „<lista> (<nr>/<liczba list>)”.
# Rozmiar: wysokość = pozycje + 10, najwyżej wiersze terminala - 2, najmniej 12; wysokość
# listy = wysokość - 10; szerokość = najdłuższe id+opis + 20, najmniej 60, najwyżej
# kolumny terminala - 4. Terminal z `tput lines/cols`, gdy tput nie działa – 24x80.
# Wyjście: wybrane id, po jednym w linii, w kolejności list (dopiero po ostatnim oknie).
# Anulowanie okna (kod whiptail różny od 0): komunikat na stderr, kod 1 i nic na stdout.
wybor_whiptail() {
    local plik="$1" tekst wiersze kolumny liczba nr=0 lista wybrane=""
    local -a listy
    tekst="${2:-Zaznaczone = przenieść na nowy system. Spacja zaznacza i odznacza, Enter zatwierdza.
Data = ostatnie użycie (brak = nie wiadomo).}"
    wiersze="$(tput lines 2>/dev/null)" || wiersze=""
    kolumny="$(tput cols 2>/dev/null)" || kolumny=""
    [[ "$wiersze" =~ ^[0-9]+$ ]] || wiersze=24
    [[ "$kolumny" =~ ^[0-9]+$ ]] || kolumny=80

    mapfile -t listy < <(awk -F '\t' '!widziane[$1]++ { print $1 }' "$plik")
    liczba="${#listy[@]}"
    for lista in "${listy[@]}"; do
        nr=$((nr + 1))
        local -a elementy=()
        local id opis stan najdluzszy=0 wysokosc szerokosc wynik
        while IFS=$'\t' read -r _ id opis stan; do
            elementy+=("$id" "$opis" "$stan")
            [ $((${#id} + ${#opis})) -le "$najdluzszy" ] || najdluzszy=$((${#id} + ${#opis}))
        done < <(awk -F '\t' -v l="$lista" '$1 == l' "$plik")

        wysokosc=$((${#elementy[@]} / 3 + 10))
        [ "$wysokosc" -le $((wiersze - 2)) ] || wysokosc=$((wiersze - 2))
        [ "$wysokosc" -ge 12 ] || wysokosc=12
        szerokosc=$((najdluzszy + 20))
        [ "$szerokosc" -ge 60 ] || szerokosc=60
        [ "$szerokosc" -le $((kolumny - 4)) ] || szerokosc=$((kolumny - 4))

        # whiptail rysuje na stdout, a wynik pisze na stderr: zamiana deskryptorów.
        if ! wynik="$(whiptail --title "$lista ($nr/$liczba)" --separate-output --checklist "$tekst" \
            "$wysokosc" "$szerokosc" $((wysokosc - 10)) "${elementy[@]}" 3>&1 1>&2 2>&3)"; then
            echo "Wybór anulowany (lista: $lista)." >&2
            return 1
        fi
        [ -z "$wynik" ] || wybrane+="$wynik"$'\n'
    done
    printf "%s" "$wybrane"
}

# wybor_z_odpowiedzi PLIK_POZYCJI PLIK_ODPOWIEDZI
# PLIK_POZYCJI: wyjście wybor_pozycje.
# PLIK_ODPOWIEDZI: zapisany wybór, jedno id w linii; puste linie i linie od „#” pomijane,
#   spacje i tabulatory na brzegach obcinane. Linie od „@” to polecenia dla innych kroków
#   (np. @kontynuuj-bez-repo w imporcie) – też pomijane.
# Wyjście: wybrane id istniejące w pozycjach, w kolejności pozycji, bez powtórzeń.
# Id spoza pozycji: ostrzeżenie na stderr (każde raz), bez błędu. Brak pliku: kod 1.
wybor_z_odpowiedzi() {
    local pozycje="$1" odpowiedzi="$2" plik
    for plik in "$pozycje" "$odpowiedzi"; do
        if [ ! -f "$plik" ]; then
            echo "Brak pliku: $plik" >&2
            return 1
        fi
    done
    awk -F '\t' '
        FNR == NR { if (!($2 in jest)) { jest[$2] = 1; kol[++n] = $2 }; next }
        {
            id = $0
            sub(/^[ \t]+/, "", id); sub(/[ \t]+$/, "", id)
            if (id == "" || id ~ /^[#@]/) next
            if (id in jest) wybrane[id] = 1
            else if (!(id in ostrzezone)) {
                ostrzezone[id] = 1
                print "Ostrzeżenie: „" id "” nie ma na listach wyboru, pomijam." > "/dev/stderr"
            }
        }
        END { for (i = 1; i <= n; i++) if (kol[i] in wybrane) print kol[i] }
    ' "$pozycje" "$odpowiedzi"
}

# wybor_wymagaj_whiptail
# Gdy brak whiptail: komunikat na stderr i `sudo pacman -S --needed libnewt`; gdy dalej
# brak – komunikat i kod 1. Gdy whiptail jest – nic.
wybor_wymagaj_whiptail() {
    command -v whiptail >/dev/null && return 0
    echo "Brakuje programu whiptail: doinstalowuję paczkę libnewt (sudo pacman -S --needed libnewt)." >&2
    sudo pacman -S --needed libnewt || true
    if ! command -v whiptail >/dev/null; then
        echo "Nadal brak programu whiptail po instalacji libnewt; zainstaluj libnewt i uruchom ponownie." >&2
        return 1
    fi
}
