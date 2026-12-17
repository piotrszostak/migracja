# shellcheck shell=bash
# Tekst raportu używania programów (pkt 1–5 planu). Wczytanie pliku tylko definiuje funkcje.

# raport_tekst PLIK_RANKINGU PLIK_DO_WGLADU
# PLIK_RANKINGU: wyjście ranking_licz (lib/ranking.sh).
# PLIK_DO_WGLADU: linie (pola rozdzielone tabulatorem):
#   kde_od   <najstarsze zdarzenie KDE, czas unix, albo -  gdy baza pusta>
#   agent    <agent KDE bez pliku .desktop> <zdarzenia>
#   nieznane <słowo z historii bez programu> <różne linie>
# Wyjście: raport dla człowieka. Kategorie w kolejności z planu, w każdej najwyżej 10
# używanych i wszystkie nieużywane; potem „bez śladów użycia”, systemowe, części pulpitu
# Plasma i do wglądu.
# Daty w strefie czasowej z TZ.
raport_tekst() {
    awk -F '\t' '
        BEGIN {
            n = split("Internet Gry Biuro Grafika Multimedia Programowanie Nauka Edukacja Ustawienia System Narzędzia Inne Terminal", kol, " ")
            for (i = 1; i <= n; i++) pozycja[kol[i]] = i
            nkat = n; kde_od = "-"
        }
        function data(t) { return (t ~ /^[0-9]+$/) ? strftime("%Y-%m-%d", t) : "brak" }
        function nazwa(id, typ) { return id ((typ == "flatpak") ? " [flatpak]" : "") }
        # Wypisuje elementy listy po przecinku, łamiąc linie do 78 znaków.
        function lista(el, ile,    i, linia, s) {
            linia = ""
            for (i = 1; i <= ile; i++) {
                s = el[i] ((i < ile) ? "," : "")
                if (linia != "" && length(linia) + 1 + length(s) > 78) { print linia; linia = "" }
                linia = (linia == "") ? s : linia " " s
            }
            if (linia != "") print linia
        }
        FNR == NR {
            st = $1; k = $2
            if (st == "bez_sladow") { bez[++nbez] = $3; next }
            if (st == "systemowa") { sys[++nsys] = $3; next }
            if (st == "pulpit") { pulp[++npulp] = $3 (($8 ~ /^[0-9]+$/) ? " (" data($8) ")" : ""); next }
            if (!(k in pozycja)) { kol[++nkat] = k; pozycja[k] = nkat }
            linia = sprintf("%-26s", nazwa($3, $4))
            if (st == "uzywany") {
                u = ++nu[k]
                pow = ($9 != "-") ? "  · na pewno: " $9 : ""
                uz[k, u] = sprintf("  %2d. %s wynik %s  KDE %-5s terminal %-5s ostatnio %s%s", \
                    u, linia, $5, $6, $7, data($8), pow)
            } else {
                nie[k, ++nn[k]] = sprintf("   -  %s KDE %-5s terminal %-5s ostatnio %s", \
                    linia, $6, $7, data($8))
            }
            next
        }
        $1 == "kde_od"   { kde_od = $2; next }
        $1 == "agent"    { ag[++nag] = $2 " (" $3 ")"; next }
        $1 == "nieznane" { nz[++nnz] = $2 " (" $3 ")"; next }
        END {
            print "RAPORT UŻYWANIA PROGRAMÓW"
            if (kde_od == "-") {
                print "Baza KDE jest pusta albo jej nie ma (np. historia wyłączona w ustawieniach"
                print "prywatności): liczy się tylko terminal, autostart i skróty."
            } else
                print "Dane KDE (uruchomienia i otwarte pliki) od " data(kde_od) "."
            print "Terminal: liczba różnych linii historii fish i bash (przybliżenie)."
            print "Wynik (0–2) służy tylko do kolejności: KDE i terminal, każde względem lidera."
            for (i = 1; i <= nkat; i++) {
                k = kol[i]
                if (!(nu[k] + nn[k])) continue
                print ""
                print "== " k " =="
                if (nu[k]) {
                    print "Używane (" nu[k] "):"
                    for (j = 1; j <= nu[k] && j <= 10; j++) print uz[k, j]
                    if (nu[k] > 10) print "   … i jeszcze " nu[k] - 10 " (będą na liście wyboru)"
                }
                if (nn[k]) {
                    print "Nieużywane (" nn[k] "):"
                    for (j = 1; j <= nn[k]; j++) print nie[k, j]
                }
            }
            if (nbez) {
                print ""
                print "== Bez śladów użycia (" nbez ", domyślnie zaznaczone) =="
                lista(bez, nbez)
            }
            if (nsys) {
                print ""
                print "== Paczki systemowe, pominięte (" nsys ") =="
                lista(sys, nsys)
            }
            if (npulp) {
                print ""
                print "== Środowisko pulpitu Plasma, pominięte (" npulp ") =="
                print "Na nowym systemie z Plasmą już będą. W nawiasie ostatnie użycie."
                lista(pulp, npulp)
            }
            if (nag || nnz) {
                print ""
                print "== Do wglądu =="
                if (nag) {
                    print "Programy z bazy KDE bez pliku .desktop (pominięte):"
                    for (j = 1; j <= nag; j++) print "   " ag[j]
                }
                if (nnz) {
                    print "Komendy z historii bez programu (np. funkcje fisha):"
                    for (j = 1; j <= nnz; j++) print "   " nz[j]
                }
            }
        }
    ' "$1" "$2"
}
