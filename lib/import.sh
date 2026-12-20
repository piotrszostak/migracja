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
$kolizje" $(($(wc -l <<<"$kolizje") + 8)) 60 >&2 # stdout tej funkcji to wynik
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
    local zrodla="$1" odpowiedzi="${2:-}" lista tekst rozmiar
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
        _import_jest_odpowiedz "$odpowiedzi" @kontynuuj-bez-repo && return 0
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
    rozmiar="$(_import_rozmiar_okna "$tekst")"
    # shellcheck disable=SC2086 # rozmiar to dwie liczby: wysokość i szerokość
    if ! whiptail --title "Brak repozytorium" --scrolltext --yes-button "Kontynuuj bez nich" \
        --no-button "Przerwij" --yesno "$tekst" $rozmiar; then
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
        if ! _import_jest_odpowiedz "$odpowiedzi" @aktualizuj; then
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
# pacmana (pytania, postęp) idzie na stderr, przed nim komunikat postępu – tylko gdy jest co instalować.
import_instaluj_repo() {
    local opcje=()
    [ "${2:-}" != "--noconfirm" ] || opcje=(--noconfirm)
    if awk -F '\t' -v rodzaj=repo "$_IMPORT_AWK_CEL"'cel() != "" { jest = 1 } END { exit !jest }' "$1"; then
        echo "Instaluję paczki z repozytoriów…" >&2
    fi
    _import_instaluj "$1" repo sudo pacman -S --needed "${opcje[@]}"
}

# import_instaluj_aur PLIK_ZRODEL KATALOG_ROBOCZY [PLIK_ODPOWIEDZI]
# Paczki ze stanem `instaluj` i źródłem `AUR`: pomocnikiem z import_pomocnik_aur jedną
# transakcją `<pomocnik> -S --needed --aur paczka...` (z PLIK_ODPOWIEDZI także --noconfirm),
# przy błędzie paczka po paczce. Wyjście jak import_instaluj_repo. Bez pomocnika wszystkie
# dostają stan `nieudany` z uwagą „brak pomocnika AUR (yay albo paru)”. Bez paczek z AUR:
# PLIK_ZRODEL bez zmian, bez szukania pomocnika.
import_instaluj_aur() {
    local zrodla="$1" roboczy="$2" odpowiedzi="${3:-}" pomocnik opcje=()
    if ! awk -F '\t' '$3 == "instaluj" && $2 == "AUR" { jest = 1 } END { exit !jest }' "$zrodla"; then
        cat "$zrodla"
        return 0
    fi
    [ -z "$odpowiedzi" ] || opcje=(--noconfirm)
    if ! pomocnik="$(import_pomocnik_aur "$roboczy" "$odpowiedzi")"; then
        awk -F '\t' -v OFS='\t' '$3 == "instaluj" && $2 == "AUR" { $3 = "nieudany"; $4 = "brak pomocnika AUR (yay albo paru)" } { print }' \
            "$zrodla"
        return 0
    fi
    echo "Instaluję paczki z AUR ($pomocnik)…" >&2
    _import_instaluj "$zrodla" AUR "$pomocnik" -S --needed --aur "${opcje[@]}"
}

# import_pomocnik_aur KATALOG_ROBOCZY [PLIK_ODPOWIEDZI]
# Nazwa pomocnika AUR na stdout (pkt 10 planu). Kolejno: zainstalowany yay albo paru (nazwy do
# szukania: IMPORT_POMOCNICY_AUR, domyślnie „yay paru”); yay, a bez niego paru z najlepszego
# repozytorium (`sudo pacman -S --needed repo/nazwa`); budowa yay-bin z AUR w KATALOG_ROBOCZY:
# `sudo pacman -S --needed git base-devel`, `git clone`, okno z PKGBUILD „Zbuduj” / „Pomiń AUR”,
# `makepkg -si --needed`. Z PLIK_ODPOWIEDZI: bez okna, budowa tylko z linią `@zbuduj-yay`
# (sprawdzaną przed instalowaniem czegokolwiek), pacman i makepkg z --noconfirm. Bez whiptail
# (IMPORT_WHIPTAIL): PKGBUILD na stderr, zgodę daje się w pytaniu makepkg. Bez pomocnika: kod 1
# z komunikatem.
import_pomocnik_aur() {
    local roboczy="$1" odpowiedzi="${2:-}" nazwa repo opcje=() pkgbuild tekst rozmiar
    for nazwa in ${IMPORT_POMOCNICY_AUR:-yay paru}; do
        if command -v "$nazwa" >/dev/null; then
            printf '%s\n' "$nazwa"
            return 0
        fi
    done
    [ -z "$odpowiedzi" ] || opcje=(--noconfirm)
    repo="$(awk -v kolejnosc="$(pacman_repozytoria "${MIGRACJA_ROOT:-}/etc/pacman.conf")" "$_IMPORT_AWK_REPO"'
        END {
            if ((r = najlepsze_repo("yay")) != "") print r "/yay"
            else if ((r = najlepsze_repo("paru")) != "") print r "/paru"
        }
    ' <(pacman -Sl) /dev/null)" || return
    if [ -n "$repo" ]; then
        echo "Instaluję pomocnika AUR z repozytorium: $repo" >&2
        if ! sudo pacman -S --needed "${opcje[@]}" "$repo" >&2; then
            echo "migracja: nie udało się zainstalować $repo; paczki z AUR zostaną bez pomocnika AUR." >&2
            return 1
        fi
        printf '%s\n' "${repo#*/}"
        return 0
    fi
    if [ -n "$odpowiedzi" ] && ! _import_jest_odpowiedz "$odpowiedzi" @zbuduj-yay; then
        echo "migracja: brak yay i paru w repozytoriach. Żeby zbudować yay z AUR, dopisz do pliku odpowiedzi linię @zbuduj-yay; inaczej paczki z AUR zostaną bez pomocnika AUR." >&2
        return 1
    fi
    echo "Brak yay i paru w repozytoriach: buduję yay z AUR (potrzebne git i base-devel)." >&2
    pkgbuild="$roboczy/yay-bin/PKGBUILD"
    if ! sudo pacman -S --needed "${opcje[@]}" git base-devel >&2 ||
        ! git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$roboczy/yay-bin" >&2; then
        echo "migracja: nie udało się zbudować yay (brak git, base-devel albo PKGBUILD); paczki z AUR zostaną bez pomocnika AUR." >&2
        return 1
    fi
    if [ -z "$odpowiedzi" ]; then
        if command -v "${IMPORT_WHIPTAIL:-whiptail}" >/dev/null; then
            tekst="Pomocnika AUR nie ma w repozytoriach. Zbudować yay z AUR według tego przepisu (PKGBUILD)?

$(cat "$pkgbuild")"
            rozmiar="$(_import_rozmiar_okna "$tekst")"
            # whiptail rysuje na stdout, a ta funkcja oddaje wynik przez stdout: okno na stderr.
            # shellcheck disable=SC2086 # rozmiar to dwie liczby: wysokość i szerokość
            if ! whiptail --title "Budowa yay" --scrolltext --yes-button "Zbuduj" --no-button "Pomiń AUR" \
                --yesno "$tekst" $rozmiar >&2; then
                echo "Pominięto budowę yay: paczki z AUR zostaną bez pomocnika AUR, na liście końcowej." >&2
                return 1
            fi
        else
            printf 'migracja: brak programu whiptail; przepis budowy yay (PKGBUILD) – zgodę daj w pytaniu makepkg:\n\n%s\n\n' \
                "$(cat "$pkgbuild")" >&2
        fi
    fi
    if ! makepkg -D "$roboczy/yay-bin" -si --needed "${opcje[@]}" >&2; then
        echo "migracja: nie udało się zbudować yay; paczki z AUR zostaną bez pomocnika AUR." >&2
        return 1
    fi
    echo yay
}

# _import_jest_odpowiedz PLIK_ODPOWIEDZI LINIA
# Kod 0, gdy w pliku odpowiedzi jest LINIA (spacje na brzegach pomijane).
_import_jest_odpowiedz() {
    awk -v l="$2" '{ sub(/^[ \t]+/, ""); sub(/[ \t]+$/, "") } $0 == l { jest = 1 } END { exit !jest }' "$1"
}

# _import_rozmiar_okna TEKST
# „wysokość szerokość” okna whiptail na TEKST: wysokość tekstu + 7, najwyżej ekran − 2;
# szerokość ekranu − 4, najwyżej 80 (bez terminala: ekran 24×80).
_import_rozmiar_okna() {
    local wiersze kolumny wysokosc
    wiersze="$(tput lines 2>/dev/null)" || wiersze=""
    kolumny="$(tput cols 2>/dev/null)" || kolumny=""
    [[ "$wiersze" =~ ^[0-9]+$ ]] || wiersze=24
    [[ "$kolumny" =~ ^[0-9]+$ ]] || kolumny=80
    wysokosc=$(($(wc -l <<<"$1") + 7))
    [ "$wysokosc" -le $((wiersze - 2)) ] || wysokosc=$((wiersze - 2))
    [ "$kolumny" -le 84 ] || kolumny=84
    echo "$wysokosc $((kolumny - 4))"
}

# _import_instaluj PLIK_ZRODEL RODZAJ KOMENDA...
# Wspólna instalacja: RODZAJ `repo` (cele `repo/paczka` ze źródłem w repo) albo `AUR` (cele
# `paczka`). KOMENDA z celami dopisanymi na końcu, jedną transakcją, przy błędzie cel po celu.
# Wyjście: PLIK_ZRODEL ze stanem `zainstalowany` albo `nieudany` (uwaga: linie z `error:`
# po „; ”, bez nich ostatnia linia) dla tych celów.
_import_instaluj() {
    local zrodla="$1" rodzaj="$2" cele=() nieudane=() cel blad
    shift 2
    mapfile -t cele < <(awk -F '\t' -v rodzaj="$rodzaj" "$_IMPORT_AWK_CEL"'(c = cel()) != "" { print c }' "$zrodla")
    if [ "${#cele[@]}" -gt 0 ]; then
        blad="$(mktemp)"
        if ! _import_z_bledami "$blad" "$@" "${cele[@]}"; then
            echo "Instalacja wszystkich naraz nie powiodła się; instaluję paczka po paczce." >&2
            for cel in "${cele[@]}"; do
                _import_z_bledami "$blad" "$@" "$cel" ||
                    nieudane+=("$cel"$'\t'"$(_import_blad "$blad")")
            done
        fi
        rm -f "$blad"
    fi
    # Pierwszy plik ma zawsze co najmniej jedną linię (printf przy pustej liście daje pustą).
    awk -F '\t' -v OFS='\t' -v rodzaj="$rodzaj" "$_IMPORT_AWK_CEL"'
        NR == FNR { nieudany[$1] = $2; next }
        (c = cel()) != "" {
            if (c in nieudany) { $3 = "nieudany"; $4 = nieudany[c] } else $3 = "zainstalowany"
        }
        { print }
    ' <(printf '%s\n' "${nieudane[@]}") "$zrodla"
}

# Funkcja awk cel(): cel instalacji wiersza źródeł dla rodzaju z `-v rodzaj=` albo "".
# Rodzaj `plik:KATALOG` daje ścieżkę KATALOG/<nazwa pliku z uwagi>.
# shellcheck disable=SC2016 # to program awk, $ nie jest rozwijane przez basha
_IMPORT_AWK_CEL='
    function cel() {
        if ($3 != "instaluj") return ""
        if (rodzaj == "AUR") return ($2 == "AUR") ? $1 : ""
        if (rodzaj ~ /^plik:/) return ($2 == "plik") ? substr(rodzaj, 6) "/" $4 : ""
        return ($2 != "AUR" && $2 != "plik" && $2 != "flatpak") ? $2 "/" $1 : ""
    }
'

# _import_blad PLIK_BLEDOW
# Komunikat błędu z wyjścia komendy: linie z `error:` po „; ”, bez nich ostatnia niepusta linia.
_import_blad() {
    awk '
        { gsub(/\t/, " "); sub(/^[ ]+/, "") }
        NF { ostatnia = $0 }
        /(^|[ ])error:/ { bledy = (bledy == "") ? $0 : bledy "; " $0 }
        END { print (bledy != "") ? bledy : (ostatnia != "") ? ostatnia : "instalacja zakończyła się błędem" }
    ' "$1"
}

# _import_z_bledami PLIK_BLEDOW KOMENDA...
# KOMENDA ze stdout na stderr, a stderr na ekran i do PLIK_BLEDOW.
# Pułapka: bez --noconfirm pacman (i pomocnik AUR) zadaje pytania na stderr, więc nie wolno go
# tylko przekierować.
_import_z_bledami() {
    local blad="$1" kod=0
    shift
    "$@" >&2 2> >(tee "$blad" >&2) || kod=$?
    wait "$!" # tee musi skończyć zapis, zanim plik zostanie przeczytany
    return "$kod"
}

# import_instaluj_pliki PLIK_ZRODEL KATALOG_EKSPORTU [--noconfirm]
# Paczki ze stanem `instaluj` i źródłem `plik` (pkt 10 planu): jedną transakcją
# `sudo pacman -U --needed KATALOG_EKSPORTU/paczki/<plik>...`, przy błędzie plik po pliku.
# Wyjście jak import_instaluj_repo.
import_instaluj_pliki() {
    local opcje=()
    [ "${3:-}" != "--noconfirm" ] || opcje=(--noconfirm)
    _import_instaluj "$1" "plik:$2/paczki" sudo pacman -U --needed "${opcje[@]}"
}

# import_instaluj_flatpak PLIK_ZRODEL KATALOG_EKSPORTU [--noconfirm]
# Flatpaki ze stanem `instaluj` (uwaga `<źródło>/<system|user>`, pkt 11 planu): brakujące zdalne
# źródło dodaje raz (`flatpak remote-add --if-not-exists --<rodzaj> NAZWA ADRES`, adres
# z KATALOG_EKSPORTU/zrodla-flatpak.tsv), potem każdy Flatpak osobno
# `flatpak install --<rodzaj> [-y] ŹRÓDŁO ID`. Wyjście jak import_instaluj_repo; nieudany
# dostaje komunikat flatpaka albo powód (brak programu flatpak, nieznane źródło, brak adresu
# w eksporcie, nieudane dodanie źródła). Bez Flatpaków: PLIK_ZRODEL bez zmian.
import_instaluj_flatpak() {
    local zrodla="$1" katalog="$2" tak=() flatpak="${ZRODLA_FLATPAK:-flatpak}"
    [ "${3:-}" != "--noconfirm" ] || tak=(-y)
    if ! awk -F '\t' '$3 == "instaluj" && $2 == "flatpak" { jest = 1 } END { exit !jest }' "$zrodla"; then
        cat "$zrodla"
        return 0
    fi
    if ! _zrodla_jest_flatpak; then
        awk -F '\t' -v OFS='\t' '$3 == "instaluj" && $2 == "flatpak" {
            $3 = "nieudany"; $4 = "brak programu flatpak: zainstaluj paczkę flatpak i uruchom import ponownie"
        } { print }' "$zrodla"
        return 0
    fi
    echo "Instaluję Flatpaki…" >&2
    local -A jest=() adres=() blad_zrodla=()
    local nazwa url rodzaj id zr stan uwaga reszta blad wynik
    while IFS=$'\t' read -r nazwa url rodzaj; do
        [ -z "$nazwa" ] || jest["$nazwa/$rodzaj"]=1
    done < <(zrodla_flatpak_zdalne)
    if [ -f "$katalog/zrodla-flatpak.tsv" ]; then
        while IFS=$'\t' read -r nazwa url rodzaj; do
            [[ -z "$nazwa" || "$nazwa" == "#"* ]] || adres["$nazwa/$rodzaj"]="$url"
        done <"$katalog/zrodla-flatpak.tsv"
    fi
    blad="$(mktemp)"
    # Źródła na deskryptorze 3: flatpak pyta na stdin i nie może zjeść tych linii.
    while IFS=$'\t' read -r -u 3 id zr stan uwaga reszta; do
        wynik="$uwaga"
        if [ "$stan" = "instaluj" ] && [ "$zr" = "flatpak" ]; then
            nazwa="${uwaga%/*}"
            rodzaj="${uwaga##*/}"
            stan="nieudany"
            if [ "$uwaga" = "-" ] || [ "$nazwa" = "$uwaga" ] || [[ "$rodzaj" != system && "$rodzaj" != user ]]; then
                wynik="nieznane źródło Flatpaka"
            elif [ -n "${blad_zrodla[$uwaga]:-}" ]; then
                wynik="${blad_zrodla[$uwaga]}"
            elif [ -z "${jest[$uwaga]:-}" ] && [ -z "${adres[$uwaga]:-}" ]; then
                wynik="brak adresu źródła $nazwa ($rodzaj) w eksporcie"
            elif [ -z "${jest[$uwaga]:-}" ] &&
                ! _import_z_bledami "$blad" "$flatpak" remote-add --if-not-exists "--$rodzaj" "$nazwa" "${adres[$uwaga]}"; then
                blad_zrodla["$uwaga"]="nie udało się dodać źródła $nazwa ($rodzaj): $(_import_blad "$blad")"
                wynik="${blad_zrodla[$uwaga]}"
            else
                jest["$uwaga"]=1
                if _import_z_bledami "$blad" "$flatpak" install "--$rodzaj" "${tak[@]}" "$nazwa" "$id"; then
                    stan="zainstalowany"
                else
                    wynik="$(_import_blad "$blad")"
                fi
            fi
        fi
        if [ -n "$reszta" ]; then
            printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$zr" "$stan" "$wynik" "$reszta"
        else
            printf '%s\t%s\t%s\t%s\n' "$id" "$zr" "$stan" "$wynik"
        fi
    done 3<"$zrodla"
    rm -f "$blad"
}

# import_raport KATALOG_EKSPORTU < wyjście import_zrodla
# Podsumowanie dla człowieka: do zainstalowania (ze źródłem w nawiasie, w kolejności wejścia),
# zainstalowane, nie zainstalowane (z komunikatem),
# zamienniki (przy Flatpaku ostrzeżenie o danych w ~/.var/app), już są, odznaczone, brak
# repozytorium, brak źródła, repozytoria dodatkowe ze starego systemu (repozytoria-dodatkowe.tsv)
# do ręcznego dodania, a na końcu zamienione Flatpaki, których dane są już w ~/.var/app na tym
# systemie (pkt 9 i 12 planu). Puste grupy są pomijane.
import_raport() {
    local katalog="$1"
    awk -F '\t' '
        FILENAME == ARGV[1] {
            if ($0 ~ /^#/ || NF < 2) next
            dodatkowe[++ile_dod] = $1 "  " $2
            next
        }
        FILENAME == ARGV[2] { if ($0 != "") var_app[$0] = 1; next }
        NF < 3 { next }
        { stan[$1] = $3; zrodlo[$1] = $2 }
        $3 == "zamieniony" { n = ++ile_zam; zam[n] = $1; zam_zr[n] = $2; zam_na[n] = $4 }
        $3 == "zamieniony" && $2 == "flatpak" && ($1 in var_app) { dane[++ile_dane] = "~/.var/app/" $1 " → " $4 }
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
            if (ile_dane) {
                odstep()
                print "Dane Flatpaka na tym systemie (" ile_dane ") – paczka ich nie użyje, przenieś je ręcznie:"
                for (i = 1; i <= ile_dane; i++) print "  " dane[i]
            }
        }
    ' "$katalog/repozytoria-dodatkowe.tsv" <(_import_var_app) -
}

# _import_var_app
# Nazwy katalogów w ~/.var/app (dane Flatpaków na tym systemie), jedna w linii.
_import_var_app() {
    [ ! -d "$HOME/.var/app" ] || find "$HOME/.var/app" -mindepth 1 -maxdepth 1 -type d -printf '%f\n'
}
