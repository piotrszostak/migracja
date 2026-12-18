# shellcheck shell=bash
# Import paczek (pkt 8–13 planu): odczyt katalogu eksportu i rozpoznanie, skąd instalować każdy
# wybrany program na nowym systemie. Wymaga lib/pacman.sh i lib/zrodla.sh. Wczytanie pliku tylko
# definiuje funkcje.

IMPORT_WERSJA_FORMATU=1

# import_sprawdz_eksport KATALOG
# Kod 0, gdy KATALOG to gotowy eksport w wersji, którą ten program czyta; inaczej komunikat na
# stderr i kod 1.
import_sprawdz_eksport() {
    local katalog="$1" wersja
    if [ ! -f "$katalog/wersja" ]; then
        echo "migracja: $katalog nie jest gotowym eksportem (brak pliku wersja)." >&2
        return 1
    fi
    wersja="$(head -n 1 "$katalog/wersja")"
    wersja="${wersja//[[:space:]]/}"
    if [ "$wersja" != "$IMPORT_WERSJA_FORMATU" ]; then
        echo "migracja: eksport jest w wersji ${wersja:-?}, a ten program czyta wersję $IMPORT_WERSJA_FORMATU; użyj nowszej wersji programu." >&2
        return 1
    fi
}

# import_baza_tymczasowa KATALOG
# Świeża baza repozytoriów do próby bez instalowania (pkt 13 planu), jak w `checkupdates`:
# KATALOG/baza z dowiązaniem `local` do ${MIGRACJA_ROOT:-}/var/lib/pacman/local i
# `fakeroot -- pacman -Sy --disable-sandbox --dbpath KATALOG/baza --logfile /dev/null`.
# `--disable-sandbox`: pod fakeroot pacman uważa się za roota i przy pobieraniu próbuje oddać
# katalog użytkownikowi `alpm` (DownloadUser), co pada („failed to chown temporary download
# directory”); skrypt działa jako zwykły użytkownik, więc i tak nie ma czego obniżać.
# Systemowa baza zostaje nietknięta. Wyjście: ścieżka bazy. Bez fakeroot (IMPORT_FAKEROOT, domyślnie fakeroot) albo
# gdy odświeżenie się nie uda: ostrzeżenie na stderr i kod 1 – wtedy trzeba użyć systemowej bazy.
import_baza_tymczasowa() {
    local baza="$1/baza" fakeroot="${IMPORT_FAKEROOT:-fakeroot}"
    if ! command -v "$fakeroot" >/dev/null 2>&1; then
        echo "migracja: uwaga: brak fakeroot – używam systemowej bazy pacmana, może być nieaktualna." >&2
        return 1
    fi
    mkdir -p "$baza" || return 1
    ln -sfn "${MIGRACJA_ROOT:-}/var/lib/pacman/local" "$baza/local" || return 1
    echo "Pobieram świeżą bazę repozytoriów do katalogu tymczasowego…" >&2
    if ! "$fakeroot" -- pacman -Sy --disable-sandbox --dbpath "$baza" --logfile /dev/null >&2; then
        echo "migracja: uwaga: nie udało się pobrać świeżej bazy – używam systemowej bazy pacmana, może być nieaktualna." >&2
        return 1
    fi
    printf '%s\n' "$baza"
}

# import_zrodla KATALOG_EKSPORTU [BAZA_PACMANA]
# Dla każdego id z wybor.txt (w tej kolejności) ustala źródło na nowym systemie. Nowy system:
# ${MIGRACJA_ROOT:-}/etc/pacman.conf, `pacman -Sl`, `pacman -Q` (z `--dbpath BAZA_PACMANA`, gdy
# podana), lista aplikacji Flatpaka i API AUR.
# Wyjście: `<id>\t<źródło>\t<stan>\t<uwaga>`:
#   instaluj    – źródło to repo (najlepsze: repo dystrybucji > core/extra/multilib > dodatkowe,
#                 przy remisie kolejność z pacman.conf), `AUR`, `plik` (uwaga: nazwa pliku
#                 w paczki/) albo `flatpak` (uwaga: `<zdalne źródło>/<system|user>`);
#   juz_jest    – zainstalowany (paczka albo Flatpak);
#   brak_repo   – żadne z repo zapisanych w eksporcie nie jest włączone na nowym systemie
#                 (uwaga: te repo po przecinku); bez propozycji z AUR;
#   brak_zrodla – ani w repo, ani w AUR, ani w pliku (uwaga: `-`, `AUR nieosiągalny` albo
#                 `brak w programy.tsv`);
#   zamieniony  – program z AUR albo Flatpaka ma odpowiednik w repo (uwaga: nazwa odpowiednika,
#                 piąte pole: uwaga, jaką miałby przy stanie `instaluj`, np. zdalne źródło
#                 Flatpaka); wiersz odpowiednika (uwaga `zamiennik za <id>`) idzie zaraz po nim.
# AUR: jedno zbiorcze zapytanie (zrodla_aur) tylko o paczki bez repo na nowym systemie; plik
# paczki ma pierwszeństwo dopiero po AUR. Błąd pacmana albo flatpaka przerywa z kodem ≠ 0.
import_zrodla() {
    local katalog="$1" kolejnosc sl zainstalowane flatpaki="" wstepne
    local -a baza=()
    [ -z "${2:-}" ] || baza=(--dbpath "$2")
    kolejnosc="$(pacman_repozytoria "${MIGRACJA_ROOT:-}/etc/pacman.conf")" || return
    sl="$(pacman -Sl "${baza[@]}")" || return
    zainstalowane="$(pacman -Q "${baza[@]}")" || return
    if _zrodla_jest_flatpak; then
        flatpaki="$("${ZRODLA_FLATPAK:-flatpak}" list --app --columns=application)" || return
    fi

    # Etap 1: wszystko poza AUR. Paczki do sprawdzenia w AUR dostają źródło `?`.
    wstepne="$(awk -F '\t' -v OFS='\t' -v kolejnosc="$kolejnosc" "$_IMPORT_AWK_REPO"'
        FILENAME == ARGV[3] { if ($1 != "") fzainst[$1] = 1; next }
        /^#/ || NF == 0 { next }
        FILENAME == ARGV[4] { typ[$3] = $4; zapisane[$3] = $10; next }
        FILENAME == ARGV[5] { zdalne[$1] = $3 "/" $2; next }
        FILENAME == ARGV[6] { plik[$1] = $4; next }
        {
            id = $1
            gsub(/^[ \t]+|[ \t]+$/, "", id)
            if (id == "") next
            if (!(id in typ)) { print id, "-", "brak_zrodla", "brak w programy.tsv"; next }
            if (typ[id] == "flatpak") {
                if (id in fzainst) print id, "-", "juz_jest", "-"
                else print id, "flatpak", "instaluj", ((id in zdalne) ? zdalne[id] : "-")
                next
            }
            if (id in zainst) { print id, "-", "juz_jest", "-"; next }
            najlepsze = najlepsze_repo(id)
            if (najlepsze != "") { print id, najlepsze, "instaluj", "-"; next }
            if (zapisane[id] != "-" && zapisane[id] != "") {
                ile = split(zapisane[id], z, ",")
                jest = 0
                for (i = 1; i <= ile; i++) if (z[i] in wlaczone) jest = 1
                if (!jest) { print id, "-", "brak_repo", zapisane[id]; next }
            }
            print id, "?", "?", ((id in plik) ? plik[id] : "-")
        }
    ' <(printf '%s\n' "$sl") <(printf '%s\n' "$zainstalowane") <(printf '%s\n' "$flatpaki") \
        "$katalog/programy.tsv" "$katalog/flatpaki.tsv" "$katalog/spoza-repo.tsv" \
        "$katalog/wybor.txt")" || return
    [ -n "$wstepne" ] || return 0

    # Etap 2: AUR, a po nim plik paczki z eksportu.
    local do_aur znane="" kod=0 brak_aur=-
    do_aur="$(awk -F '\t' '$2 == "?" { print $1 }' <<<"$wstepne")"
    if [ -n "$do_aur" ]; then
        znane="$(zrodla_aur <<<"$do_aur")" || kod=$?
        if [ "$kod" -eq 2 ]; then
            echo "migracja: uwaga: AUR nieosiągalny, paczek spoza repo nie sprawdzono w AUR." >&2
            brak_aur="AUR nieosiągalny"
            znane=""
        elif [ "$kod" -ne 0 ]; then
            return "$kod"
        fi
    fi
    local -A w_aur=()
    local id zrodlo stan uwaga po_aur
    while IFS= read -r id; do
        [ -z "$id" ] || w_aur["$id"]=1
    done <<<"$znane"
    po_aur="$(while IFS=$'\t' read -r id zrodlo stan uwaga; do
        if [ "$zrodlo" = "?" ]; then
            if [ -n "${w_aur[$id]:-}" ]; then
                zrodlo=AUR stan=instaluj uwaga=-
            elif [ "$uwaga" != - ] && [[ "$uwaga" != */* ]] && [ -f "$katalog/paczki/$uwaga" ]; then
                zrodlo=plik stan=instaluj
            else
                zrodlo=- stan=brak_zrodla uwaga="$brak_aur"
            fi
        fi
        printf '%s\t%s\t%s\t%s\n' "$id" "$zrodlo" "$stan" "$uwaga"
    done <<<"$wstepne")" || return

    # Etap 3: zamienniki (pkt 9 planu) dla programów z AUR i Flatpaka. Nazwa odpowiednika:
    # bez końcówki -bin/-git/-appimage, a dla Flatpaka ostatni człon identyfikatora małymi
    # literami. Oryginał dostaje stan `zamieniony` (uwaga: odpowiednik), a zaraz po nim idzie
    # wiersz odpowiednika z uwagą `zamiennik za <id>` – chyba że odpowiednik już jest na liście.
    awk -F '\t' -v OFS='\t' -v kolejnosc="$kolejnosc" "$_IMPORT_AWK_REPO"'
        FILENAME == ARGV[3] { wiersz[++ile] = $0; id[ile] = $1; na_liscie[$1] = 1; next }
        function odpowiednik(nazwa, zrodlo,    n) {
            if (zrodlo == "flatpak") { n = split(nazwa, czlony, "."); return tolower(czlony[n]) }
            sub(/-(bin|git|appimage)$/, "", nazwa)
            return nazwa
        }
        END {
            for (i = 1; i <= ile; i++) {
                split(wiersz[i], p, "\t")
                if (p[3] != "instaluj" || (p[2] != "AUR" && p[2] != "flatpak")) { print wiersz[i]; continue }
                o = odpowiednik(p[1], p[2])
                r = (o in zainst) ? "-" : najlepsze_repo(o)
                if (o == p[1] || r == "") { print wiersz[i]; continue }
                print p[1], p[2], "zamieniony", o, p[4]
                if (o in na_liscie) continue
                na_liscie[o] = 1
                print o, r, ((r == "-") ? "juz_jest" : "instaluj"), "zamiennik za " p[1]
            }
        }
    ' <(printf '%s\n' "$sl") <(printf '%s\n' "$zainstalowane") <(printf '%s\n' "$po_aur")
}

# Wspólny początek programów awk w import_zrodla. Wejście: zmienna `kolejnosc` (włączone repo
# z pacman.conf, po jednym w linii), plik 1 – `pacman -Sl`, plik 2 – `pacman -Q`.
# Daje: repo[1..ile_repo], wlaczone[repo], ma[paczka, repo], zainst[paczka] i funkcję
# najlepsze_repo(paczka) – najlepsze włączone repo z paczką albo "" (pkt 8 planu: repo
# dystrybucji > core/extra/multilib > dodatkowe, przy remisie kolejność z pacman.conf).
# shellcheck disable=SC2016 # to program awk, $ nie jest rozwijane przez basha
_IMPORT_AWK_REPO='
    # Repo dystrybucji jak pacman_repo_dystrybucji.
    function klasa(r) {
        if (r == "endeavouros" || r == "cachyos" || r ~ /^cachyos-/) return 1
        if (r == "core" || r == "extra" || r == "multilib") return 2
        return 3
    }
    function najlepsze_repo(nazwa,    i, r, wynik) {
        wynik = ""
        for (i = 1; i <= ile_repo; i++) {
            r = repo[i]
            if (!((nazwa SUBSEP r) in ma)) continue
            if (wynik == "" || klasa(r) < klasa(wynik)) wynik = r
        }
        return wynik
    }
    BEGIN {
        ile_repo = split(kolejnosc, repo, "\n")
        for (i = 1; i <= ile_repo; i++) wlaczone[repo[i]] = 1
    }
    FILENAME == ARGV[1] { split($0, p, " "); if (p[2] != "") ma[p[2], p[1]] = 1; next }
    FILENAME == ARGV[2] { split($0, p, " "); if (p[1] != "") zainst[p[1]] = 1; next }
'

# import_pary < wyjście import_zrodla
# Pozycje okna wyboru źródła w formacie wybor_pozycje (lib/wybor.sh), lista „Wybór źródła”:
# dla każdego programu `zamieniony`, którego odpowiednik jest do zainstalowania, najpierw
# odpowiednik (ON, opis „[repo] zamiast <oryginał>”), potem oryginał (OFF, opis „[źródło]”).
# Odpowiednik, który już jest, nie daje pary: nie ma czego wybierać.
import_pary() {
    awk -F '\t' -v OFS='\t' '
        { stan[$1] = $3; zrodlo[$1] = $2; if ($3 == "zamieniony") { zam[++ile] = $1; na[ile] = $4 } }
        END {
            for (i = 1; i <= ile; i++) {
                o = na[i]
                if (stan[o] != "instaluj") continue
                print "Wybór źródła", o, "[" zrodlo[o] "] zamiast " zam[i], "ON"
                print "Wybór źródła", zam[i], "[" zrodlo[zam[i]] "]", "OFF"
            }
        }
    '
}

# Wspólny początek programów awk z parami: plik 1 – wyjście import_zrodla, plik 2 – wybrane
# id (po jednym w linii). Daje: wiersz[1..ile], stan[], zrodlo[], wybrany[], para[oryginał] =
# odpowiednik i w_parze[odpowiednik] dla par jak w import_pary.
# shellcheck disable=SC2016 # to program awk, $ nie jest rozwijane przez basha
_IMPORT_AWK_PARY='
    FILENAME == ARGV[1] {
        wiersz[++ile] = $0; stan[$1] = $3; zrodlo[$1] = $2
        if ($3 == "zamieniony") na[$1] = $4
        next
    }
    $1 != "" { wybrany[$1] = 1 }
    function pary(    x) {
        for (x in na) if (stan[na[x]] == "instaluj") { para[x] = na[x]; w_parze[na[x]] = 1 }
    }
'

# import_kolizje PLIK_ZRODEL < wybrane id
# PLIK_ZRODEL: wyjście import_zrodla. Dla każdej pary, w której wybrano oba programy, linia
# „<odpowiednik> albo <oryginał>”, w kolejności par. Pusto, gdy kolizji nie ma.
import_kolizje() {
    awk -F '\t' "$_IMPORT_AWK_PARY"'
        END {
            pary()
            for (i = 1; i <= ile; i++) {
                split(wiersz[i], p, "\t")
                if ((p[1] in para) && (p[1] in wybrany) && (para[p[1]] in wybrany))
                    print para[p[1]] " albo " p[1]
            }
        }
    ' "$1" -
}

# import_zastosuj PLIK_ZRODEL < wybrane id
# Wyjście import_zrodla po wyborze w oknie par (import_pary). Wybrany oryginał dostaje stan
# `instaluj` z uwagą z piątego pola; niewybrany program z pary – stan `odznaczony` i uwagę `-`;
# niewybrany oryginał przy wybranym odpowiedniku zostaje `zamieniony`. Reszta bez zmian.
import_zastosuj() {
    awk -F '\t' -v OFS='\t' "$_IMPORT_AWK_PARY"'
        END {
            pary()
            for (i = 1; i <= ile; i++) {
                split(wiersz[i], p, "\t")
                if (p[1] in para) {
                    if (p[1] in wybrany) print p[1], p[2], "instaluj", p[5]
                    else if (para[p[1]] in wybrany) print wiersz[i]
                    else print p[1], p[2], "odznaczony", "-"
                } else if ((p[1] in w_parze) && !(p[1] in wybrany)) print p[1], p[2], "odznaczony", "-"
                else print wiersz[i]
            }
        }
    ' "$1" -
}

# import_wybierz PLIK_ZRODEL [PLIK_ODPOWIEDZI]
# Wybór źródła w parach zamiennik/oryginał (pkt 8–9 planu); wymaga lib/wybor.sh. Wyjście:
# źródła po import_zastosuj. Bez par: źródła bez zmian, bez okna.
# Z PLIK_ODPOWIEDZI (jak w wybor_z_odpowiedzi): bez okna; oba programy z pary to kod 1.
# Bez whiptail (IMPORT_WHIPTAIL, domyślnie whiptail): ostrzeżenie i wybór domyślny.
# W oknie oba programy z pary: komunikat i to samo okno z ostatnim wyborem, aż do skutku.
# Anulowanie okna: kod 1, nic na wyjściu.
import_wybierz() {
    local zrodla="$1" odpowiedzi="${2:-}" pozycje wybrane kolizje kod=0
    pozycje="$(mktemp)"
    import_pary <"$zrodla" >"$pozycje"
    if [ ! -s "$pozycje" ]; then
        rm -f "$pozycje"
        cat "$zrodla"
        return 0
    fi
    if [ -n "$odpowiedzi" ]; then
        wybrane="$(wybor_z_odpowiedzi "$pozycje" "$odpowiedzi")" || kod=1
        kolizje="$(import_kolizje "$zrodla" <<<"${wybrane:-}")"
        if [ "$kod" -eq 0 ] && [ -n "$kolizje" ]; then
            printf 'migracja: w pliku odpowiedzi wybrano oba programy z pary:\n%s\n' "$kolizje" >&2
            kod=1
        fi
    elif ! command -v "${IMPORT_WHIPTAIL:-whiptail}" >/dev/null; then
        echo "migracja: brak programu whiptail (paczka libnewt): zostaje domyślny wybór źródeł." >&2
        wybrane="$(awk -F '\t' '$4 == "ON" { print $2 }' "$pozycje")"
    else
        while :; do
            wybrane="$(wybor_whiptail "$pozycje" "Zaznaczone = zainstalować. Z każdej pary wybierz jeden program
albo żaden. Spacja zaznacza i odznacza, Enter zatwierdza.")" || {
                kod=1
                break
            }
            kolizje="$(import_kolizje "$zrodla" <<<"$wybrane")"
            [ -n "$kolizje" ] || break
            whiptail --title "Wybór źródła" --msgbox "Z każdej pary wybierz jeden program albo żaden:
$kolizje" $(($(wc -l <<<"$kolizje") + 8)) 60
            # Ponowne okno zaczyna od ostatniego wyboru.
            awk -F '\t' -v OFS='\t' 'FILENAME == ARGV[1] { w[$1] = 1; next } { $4 = ($2 in w) ? "ON" : "OFF" } 1' \
                <(printf '%s\n' "$wybrane") "$pozycje" >"$pozycje.nowe"
            mv "$pozycje.nowe" "$pozycje"
        done
    fi
    rm -f "$pozycje"
    [ "$kod" -eq 0 ] || return "$kod"
    import_zastosuj "$zrodla" <<<"$wybrane"
}

# import_brak_repo PLIK_ZRODEL [PLIK_ODPOWIEDZI]
# Zatrzymanie przy paczkach `brak_repo` (pkt 8 planu), zanim padnie propozycja źródła. Bez
# takich paczek: kod 0 bez okna. Inaczej okno tak/nie z listą „<repo>: <paczki>” (paczki
# z tym samym zestawem repo w jednej linii, kilka repo przez „albo”) i przyciskami
# „Kontynuuj bez nich” (kod 0; paczki zostają w raporcie) i „Przerwij” (kod 1, lista
# i polecenie na stderr). Z PLIK_ODPOWIEDZI bez okna: linia `@kontynuuj-bez-repo` to kod 0,
# jej brak – kod 1 z podpowiedzią. Bez whiptail (IMPORT_WHIPTAIL): ostrzeżenie z listą, kod 0.
import_brak_repo() {
    local zrodla="$1" odpowiedzi="${2:-}" lista tekst wiersze kolumny wysokosc
    lista="$(awk -F '\t' '
        $3 == "brak_repo" {
            k = $4
            gsub(/,/, " albo ", k)
            if (!(k in paczki)) { kol[++ile] = k; paczki[k] = $1 } else paczki[k] = paczki[k] ", " $1
        }
        END { for (i = 1; i <= ile; i++) print "  " kol[i] ": " paczki[kol[i]] }
    ' "$zrodla")"
    [ -n "$lista" ] || return 0
    local polecenie="Włącz albo dodaj repozytorium w /etc/pacman.conf, potem uruchom import ponownie."
    if [ -n "$odpowiedzi" ]; then
        awk '{ sub(/^[ \t]+/, ""); sub(/[ \t]+$/, "") } $0 == "@kontynuuj-bez-repo" { jest = 1 } END { exit !jest }' \
            "$odpowiedzi" && return 0
        printf 'migracja: tych programów nie ma w repozytoriach nowego systemu:\n%s\n%s\nŻeby kontynuować bez nich, dopisz do pliku odpowiedzi linię @kontynuuj-bez-repo.\n' \
            "$lista" "$polecenie" >&2
        return 1
    fi
    if ! command -v "${IMPORT_WHIPTAIL:-whiptail}" >/dev/null; then
        printf 'migracja: brak programu whiptail (paczka libnewt); tych programów nie ma w repozytoriach nowego systemu, kontynuuję bez nich:\n%s\n' \
            "$lista" >&2
        return 0
    fi
    tekst="Tych programów nie ma w repozytoriach tego systemu:

$lista

$polecenie
Możesz też kontynuować bez nich – zostaną na liście końcowej."
    wiersze="$(tput lines 2>/dev/null)" || wiersze=""
    kolumny="$(tput cols 2>/dev/null)" || kolumny=""
    [[ "$wiersze" =~ ^[0-9]+$ ]] || wiersze=24
    [[ "$kolumny" =~ ^[0-9]+$ ]] || kolumny=80
    wysokosc=$(($(wc -l <<<"$tekst") + 7))
    [ "$wysokosc" -le $((wiersze - 2)) ] || wysokosc=$((wiersze - 2))
    [ "$kolumny" -le 84 ] || kolumny=84
    if ! whiptail --title "Brak repozytorium" --scrolltext --yes-button "Kontynuuj bez nich" \
        --no-button "Przerwij" --yesno "$tekst" "$wysokosc" $((kolumny - 4)); then
        printf 'Import przerwany. Tych programów nie ma w repozytoriach nowego systemu:\n%s\n%s\n' \
            "$lista" "$polecenie" >&2
        return 1
    fi
}

# import_aktualizuj [PLIK_ODPOWIEDZI]
# `sudo pacman -Syu` za zgodą, przed rozpoznaniem źródeł (pkt 8 planu: bez pełnej aktualizacji
# nie wolno instalować). Okno tak/nie „Aktualizuj” / „Przerwij” (kod 1). Z PLIK_ODPOWIEDZI bez
# okna: linia `@aktualizuj` to zgoda (pacman z --noconfirm), jej brak – kod 1 z podpowiedzią.
# Bez whiptail (IMPORT_WHIPTAIL): zgodę daje się w pytaniu samego pacmana. Nieudana
# aktualizacja: kod 1 z komunikatem.
import_aktualizuj() {
    local odpowiedzi="${1:-}" opcje=()
    if [ -n "$odpowiedzi" ]; then
        if ! awk '{ sub(/^[ \t]+/, ""); sub(/[ \t]+$/, "") } $0 == "@aktualizuj" { jest = 1 } END { exit !jest }' \
            "$odpowiedzi"; then
            echo "migracja: import wymaga aktualizacji systemu (sudo pacman -Syu). Żeby się na nią zgodzić, dopisz do pliku odpowiedzi linię @aktualizuj." >&2
            return 1
        fi
        opcje=(--noconfirm)
    elif command -v "${IMPORT_WHIPTAIL:-whiptail}" >/dev/null; then
        if ! whiptail --title "Aktualizacja systemu" --yes-button "Aktualizuj" --no-button "Przerwij" --yesno \
            "Przed instalowaniem system musi być aktualny: instalacja nowych paczek bez pełnej aktualizacji może zepsuć system.

Teraz zostanie uruchomione: sudo pacman -Syu" 12 70; then
            echo "Import przerwany: bez aktualizacji systemu nic nie zostanie zainstalowane." >&2
            return 1
        fi
    else
        echo "migracja: brak programu whiptail; aktualizacja systemu (sudo pacman -Syu) – zgodę daj w pytaniu pacmana." >&2
    fi
    if ! sudo pacman -Syu "${opcje[@]}" >&2; then
        echo "migracja: aktualizacja systemu nie powiodła się; import przerwany." >&2
        return 1
    fi
}

# import_instaluj_repo PLIK_ZRODEL [--noconfirm]
# Instalacja paczek ze stanem `instaluj` i źródłem w repo (nie AUR, plik ani flatpak) jedną
# transakcją `sudo pacman -S --needed repo/paczka...` (pkt 8 planu). Przy błędzie paczka po
# paczce. Wyjście: PLIK_ZRODEL, w którym te paczki mają stan `zainstalowany` (uwaga bez zmian)
# albo `nieudany` (uwaga: linie `error:` pacmana po „; ”, bez nich ostatnia linia). Wyjście
# pacmana (pytania, postęp) idzie na stderr.
import_instaluj_repo() {
    local zrodla="$1" opcje=() cele=() nieudane=() cel blad
    [ "${2:-}" != "--noconfirm" ] || opcje=(--noconfirm)
    mapfile -t cele < <(awk -F '\t' '$3 == "instaluj" && $2 != "AUR" && $2 != "plik" && $2 != "flatpak" { print $2 "/" $1 }' "$zrodla")
    if [ "${#cele[@]}" -gt 0 ]; then
        blad="$(mktemp)"
        if ! _import_pacman_s "$blad" "${opcje[@]}" "${cele[@]}"; then
            echo "Instalacja wszystkich naraz nie powiodła się; instaluję paczka po paczce." >&2
            for cel in "${cele[@]}"; do
                _import_pacman_s "$blad" "${opcje[@]}" "$cel" ||
                    nieudane+=("$cel"$'\t'"$(awk '
                        { gsub(/\t/, " ") }
                        NF { ostatnia = $0 }
                        /^error:/ { bledy = (bledy == "") ? $0 : bledy "; " $0 }
                        END { print (bledy != "") ? bledy : (ostatnia != "") ? ostatnia : "pacman zakończył się błędem" }
                    ' "$blad")")
            done
        fi
        rm -f "$blad"
    fi
    # Pierwszy plik ma zawsze co najmniej jedną linię (printf przy pustej liście daje pustą).
    awk -F '\t' -v OFS='\t' '
        NR == FNR { nieudany[$1] = $2; next }
        $3 == "instaluj" && $2 != "AUR" && $2 != "plik" && $2 != "flatpak" {
            cel = $2 "/" $1
            if (cel in nieudany) { $3 = "nieudany"; $4 = nieudany[cel] } else $3 = "zainstalowany"
        }
        { print }
    ' <(printf '%s\n' "${nieudane[@]}") "$zrodla"
}

# _import_pacman_s PLIK_BLEDOW ARGUMENTY...
# `sudo pacman -S --needed ARGUMENTY`; stdout na stderr, stderr na ekran i do PLIK_BLEDOW.
# Pułapka: bez --noconfirm pacman zadaje pytania na stderr, więc nie wolno go tylko przekierować.
_import_pacman_s() {
    local blad="$1" kod=0
    shift
    sudo pacman -S --needed "$@" >&2 2> >(tee "$blad" >&2) || kod=$?
    wait "$!" # tee musi skończyć zapis, zanim plik zostanie przeczytany
    return "$kod"
}

# import_niegotowe < wyjście import_zrodla
# Źródła, których import jeszcze nie instaluje (AUR, plik, flatpak): stan `instaluj` zmienia
# na `nieudany` z uwagą, żeby trafiły na listę końcową, a nie do „do zainstalowania”.
import_niegotowe() {
    awk -F '\t' -v OFS='\t' '$3 == "instaluj" { $3 = "nieudany"; $4 = "instalowanie z " $2 " jeszcze nieobsługiwane" } { print }'
}

# import_raport KATALOG_EKSPORTU < wyjście import_zrodla
# Podsumowanie dla człowieka: do zainstalowania (ze źródłem w nawiasie, w kolejności wejścia),
# zainstalowane, nie zainstalowane (z komunikatem),
# zamienniki (przy Flatpaku ostrzeżenie o danych w ~/.var/app), już są, odznaczone, brak repozytorium, brak źródła, a na końcu repozytoria dodatkowe ze starego systemu
# (repozytoria-dodatkowe.tsv) do ręcznego dodania. Puste grupy są pomijane.
import_raport() {
    local katalog="$1"
    awk -F '\t' '
        FILENAME == ARGV[1] {
            if ($0 ~ /^#/ || NF < 2) next
            dodatkowe[++ile_dod] = $1 "  " $2
            next
        }
        NF < 3 { next }
        { stan[$1] = $3; zrodlo[$1] = $2 }
        $3 == "zamieniony" { n = ++ile_zam; zam[n] = $1; zam_zr[n] = $2; zam_na[n] = $4 }
        $3 == "instaluj" {
            n = ++ile_inst
            nawias[n] = "[" $2 "]"
            if (length(nawias[n]) > szer) szer = length(nawias[n])
            nazwa[n] = $1 (($4 != "-" && $4 != "") ? " (" $4 ")" : "")
        }
        $3 == "zainstalowany" {
            n = ++ile_zainst
            z_nawias[n] = "[" $2 "]"
            if (length(z_nawias[n]) > z_szer) z_szer = length(z_nawias[n])
            z_nazwa[n] = $1 (($4 != "-" && $4 != "") ? " (" $4 ")" : "")
        }
        $3 == "nieudany" { nieud[++ile_nieud] = $1 " [" $2 "]: " $4 }
        $3 == "juz_jest" { jest[++ile_jest] = $1 }
        $3 == "odznaczony" { odzn[++ile_odzn] = $1 }
        $3 == "brak_repo" { brak_repo[++ile_repo] = $1 " (" $4 ")" }
        $3 == "brak_zrodla" { brak_zr[++ile_zr] = $1 (($4 != "-" && $4 != "") ? " (" $4 ")" : "") }
        function odstep() { if (bylo++) print "" }
        # Elementy po przecinku z wcięciem, linie do 78 znaków (jak listy w lib/raport.sh).
        function lista(el, ile,    i, linia, s) {
            linia = ""
            for (i = 1; i <= ile; i++) {
                s = el[i] ((i < ile) ? "," : "")
                if (linia != "" && length(linia) + 1 + length(s) > 76) { print "  " linia; linia = "" }
                linia = (linia == "") ? s : linia " " s
            }
            if (linia != "") print "  " linia
        }
        # Tekst łamany po słowach do 78 znaków, każda linia z wcięciem.
        function zawin(tekst, wciecie,    ile, slowa, i, linia) {
            ile = split(tekst, slowa, " ")
            linia = ""
            for (i = 1; i <= ile; i++) {
                if (linia != "" && length(wciecie linia " " slowa[i]) > 78) { print wciecie linia; linia = "" }
                linia = (linia == "") ? slowa[i] : linia " " slowa[i]
            }
            if (linia != "") print wciecie linia
        }
        END {
            if (ile_inst) {
                odstep()
                print "Do zainstalowania (" ile_inst "):"
                for (i = 1; i <= ile_inst; i++) printf "  %-" szer "s %s\n", nawias[i], nazwa[i]
            }
            if (ile_zainst) {
                odstep()
                print "Zainstalowane (" ile_zainst "):"
                for (i = 1; i <= ile_zainst; i++) printf "  %-" z_szer "s %s\n", z_nawias[i], z_nazwa[i]
            }
            if (ile_nieud) {
                odstep()
                print "Nie zainstalowano (" ile_nieud "):"
                for (i = 1; i <= ile_nieud; i++) zawin(nieud[i], "  ")
            }
            if (ile_zam) {
                odstep()
                print "Zamienniki (" ile_zam ") – zamiast wersji z AUR albo Flatpaka paczka z repozytorium:"
                for (i = 1; i <= ile_zam; i++) {
                    o = zam_na[i]
                    print "  " zam[i] " [" zam_zr[i] "] → " o \
                        ((stan[o] == "juz_jest") ? " (już jest)" : (o in zrodlo) ? " [" zrodlo[o] "]" : "")
                    if (zam_zr[i] == "flatpak")
                        zawin("uwaga: dane z ~/.var/app/" zam[i] " nie przejdą same; paczka trzyma je w ~/.config albo ~/.local/share", "    ")
                }
            }
            if (ile_jest) { odstep(); print "Już są (" ile_jest "):"; lista(jest, ile_jest) }
            if (ile_odzn) { odstep(); print "Odznaczone (" ile_odzn ") – nie będą instalowane:"; lista(odzn, ile_odzn) }
            if (ile_repo) {
                odstep()
                print "Brak repozytorium (" ile_repo ") – włącz albo dodaj repozytorium, potem uruchom import ponownie:"
                for (i = 1; i <= ile_repo; i++) print "  " brak_repo[i]
            }
            if (ile_zr) {
                odstep()
                print "Brak źródła (" ile_zr "):"
                for (i = 1; i <= ile_zr; i++) print "  " brak_zr[i]
            }
            if (ile_dod) {
                odstep()
                print "Repozytoria dodatkowe ze starego systemu (do ręcznego dodania w pacman.conf):"
                for (i = 1; i <= ile_dod; i++) print "  " dodatkowe[i]
            }
        }
    ' "$katalog/repozytoria-dodatkowe.tsv" -
}
