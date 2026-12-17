# shellcheck shell=bash
# Ranking używania programów: wynik, kategoria i status każdej paczki lub Flatpaka.
# Czysta logika na faktach zebranych z parserów (lib/uzywanie.sh). Wczytanie pliku
# tylko definiuje funkcje.

# ranking_licz < fakty
# Wejście: linie faktów, pola rozdzielone tabulatorem (kolejność linii bez znaczenia):
#   paczka    <id> <jawna|zaleznosc|flatpak>    – zainstalowana paczka albo Flatpak
#   systemowa <id>                               – paczka systemowa (pkt 2 planu)
#   pulpit    <id>                               – część pulpitu Plasma (grupa plasma)
#   desktop   <id> <plik.desktop> <kategoria> <widoczny 1|0>
#   kde       <id> <plik.desktop> <zdarzenia> <ostatnie albo ->
#   terminal  <id> <różne linie> <ostatnie albo ->   – może się powtarzać (kilka komend)
#   pewny     <id> <powód>                       – autostart albo przypisany skrót
# Fakty o id bez linii „paczka” są pomijane. Jawna paczka bez widocznego .desktop poniżej
# progu używania to „bez_sladow”. Do wyniku nie trafia zależność systemowa, zależność
# poniżej progu bez widocznego .desktop
# ani zależność bez użycia i bez powodu „pewny”.
# Wyjście: <status> <kategoria> <id> <typ> <wynik> <kde> <terminal> <ostatnie> <powód>
#   status: uzywany | nieuzywany | bez_sladow | systemowa | pulpit (trzy ostatnie z kategorią
#     „-”; pulpit: jawna albo zależność z użyciem, z liczbami KDE i terminala);
#   wynik: KDE/maks. KDE + terminal/maks. terminal, dwa miejsca po przecinku;
#   powód: powody „pewny” połączone „, ” albo „-”.
# Posortowane po kategorii, malejąco po wyniku, potem po id (LC_ALL=C).
ranking_licz() {
    local tab
    tab="$(printf '\t')"
    awk -F '\t' '
        $1 == "paczka"    { typ[$2] = $3; next }
        $1 == "systemowa" { sys[$2] = 1; next }
        $1 == "pulpit"    { pulp[$2] = 1; next }
        $1 == "desktop"   { dkat[$2 SUBSEP $3] = $4; dwid[$2 SUBSEP $3] = $5; dlist[$2] = dlist[$2] SUBSEP $3; next }
        $1 == "kde" {
            kde[$2] += $4
            dkde[$2 SUBSEP $3] += $4
            dlist[$2] = dlist[$2] SUBSEP $3
            ostatnie($2, $5); next
        }
        $1 == "terminal" { term[$2] += $3; ostatnie($2, $4); next }
        $1 == "pewny" { powod[$2] = (($2 in powod) ? powod[$2] ", " : "") $3; next }

        function ostatnie(id, t) {
            if (t ~ /^[0-9]+$/ && (!(id in ost) || t + 0 > ost[id] + 0)) ost[id] = t
        }
        # Kategoria: najczęściej używany plik .desktop (remis: pierwszy alfabetycznie),
        # bez użycia pierwszy alfabetycznie widoczny, potem pierwszy ukryty; bez pliku „Terminal”.
        function kategoria(id,    n, pliki, i, p, naj, najp, wid, dow) {
            n = split(substr(dlist[id], 2), pliki, SUBSEP)
            naj = 0; najp = ""; wid = ""; dow = ""
            for (i = 1; i <= n; i++) {
                p = pliki[i]
                if (!((id SUBSEP p) in dkat)) continue
                if (dkde[id SUBSEP p] > naj || (dkde[id SUBSEP p] == naj && naj > 0 && p < najp)) {
                    naj = dkde[id SUBSEP p]; najp = p
                }
                if (dwid[id SUBSEP p] == 1 && (wid == "" || p < wid)) wid = p
                if (dow == "" || p < dow) dow = p
            }
            if (najp != "") return dkat[id SUBSEP najp]
            if (wid != "") return dkat[id SUBSEP wid]
            if (dow != "") return dkat[id SUBSEP dow]
            return "Terminal"
        }
        function widoczny(id,    n, pliki, i) {
            n = split(substr(dlist[id], 2), pliki, SUBSEP)
            for (i = 1; i <= n; i++) if (dwid[id SUBSEP pliki[i]] == 1) return 1
            return 0
        }

        END {
            maxk = 0; maxt = 0
            for (id in typ) {
                k = kde[id] + 0; t = term[id] + 0
                if (id in sys) {
                    if (typ[id] != "zaleznosc") { st[id] = "systemowa"; kat[id] = "-" }
                    continue
                }
                if (id in pulp) {
                    if (typ[id] != "zaleznosc" || k > 0 || t > 0 || (id in powod)) {
                        st[id] = "pulpit"; kat[id] = "-"
                    }
                    continue
                }
                if (k == 0 && t == 0 && !(id in powod)) {
                    if (typ[id] == "zaleznosc") continue
                    if (!widoczny(id)) { st[id] = "bez_sladow"; kat[id] = "-"; continue }
                }
                kat[id] = kategoria(id)
                st[id] = "?"
                if (k > maxk) maxk = k
                if (t > maxt) maxt = t
                if (k > lider[kat[id]]) lider[kat[id]] = k
            }
            for (id in st) {
                k = kde[id] + 0; t = term[id] + 0
                if (st[id] == "?") {
                    malo_kde = (k <= 1 || k < 0.05 * lider[kat[id]])
                    st[id] = (malo_kde && t < 2 && !(id in powod)) ? "nieuzywany" : "uzywany"
                    # Poniżej progu bez widocznego programu w menu: jak brak śladów
                    # (zależność wypada, jawna paczka idzie na listę „bez śladów”).
                    if (st[id] == "nieuzywany" && !widoczny(id)) {
                        if (typ[id] == "zaleznosc") continue
                        st[id] = "bez_sladow"; kat[id] = "-"
                    }
                }
                wynik = (st[id] == "systemowa" || st[id] == "pulpit" || st[id] == "bez_sladow") ? 0 : \
                    (maxk > 0 ? k / maxk : 0) + (maxt > 0 ? t / maxt : 0)
                printf "%s\t%s\t%s\t%s\t%.2f\t%d\t%d\t%s\t%s\n", st[id], kat[id], id, typ[id], \
                    wynik, k, t, ((id in ost) ? ost[id] : "-"), ((id in powod) ? powod[id] : "-")
            }
        }
    ' | LC_ALL=C sort -t "$tab" -k2,2 -k5,5gr -k3,3
}
