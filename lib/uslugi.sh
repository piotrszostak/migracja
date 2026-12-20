# shellcheck shell=bash
# Usługi do wglądu (pkt 17 planu): eksport usług włączonych ręcznie, po imporcie lista do
# włączenia z gotowymi komendami. Narzędzie nigdy nie włącza usług. systemctl działa z --root,
# czyli na samych plikach, bez szyny D-Bus (działa też w chroot i kontenerze bez systemd).
# Wczytanie pliku tylko definiuje funkcje.

# uslugi_zbierz
# Wyjście: <zakres>\t<usługa>. Zakres `system`: usługi włączone, choć domyślne ustawienie
# (preset) jest inne, w kolejności systemctl. Zakres `uzytkownik`: dowiązania w
# ~/.config/systemd/user/*.wants (preset usług użytkownika to „włączone”, więc nie odróżnia),
# alfabetycznie, bez powtórzeń. Bez systemctl (USLUGI_SYSTEMCTL): komunikat na stderr, bez
# usług systemowych.
uslugi_zbierz() {
    local systemctl="${USLUGI_SYSTEMCTL:-systemctl}" lista dowiazanie
    if command -v "$systemctl" >/dev/null; then
        lista="$("$systemctl" --root="${MIGRACJA_ROOT:-/}" list-unit-files --state=enabled \
            --no-pager --no-legend)" || return 1
        awk -v OFS='\t' '$2 == "enabled" && $3 != "enabled" { print "system", $1 }' <<<"$lista"
    else
        echo "migracja: brak programu systemctl; pomijam usługi systemowe." >&2
    fi
    for dowiazanie in "$HOME"/.config/systemd/user/*.wants/*; do
        [ -L "$dowiazanie" ] || continue
        printf 'uzytkownik\t%s\n' "${dowiazanie##*/}"
    done | LC_ALL=C sort -u
}

# uslugi_import KATALOG_EKSPORTU
# Wyjście: część „Usługi” na końcu importu. Dla każdej usługi z uslugi.tsv (linie „#” pomijane)
# stan na tym systemie (systemctl is-enabled): włączone liczone, nieznane (not-found) w liście
# „brak”, reszta z komendą włączenia. Niczego nie zmienia.
uslugi_import() {
    local plik="$1/uslugi.tsv" systemctl="${USLUGI_SYSTEMCTL:-systemctl}" zakres usluga stan
    local -a opcje
    printf '\n== Usługi ==\n'
    if [ ! -f "$plik" ]; then
        echo "Eksport nie ma zapisanych usług (starszy eksport)."
        return 0
    fi
    if ! command -v "$systemctl" >/dev/null; then
        echo "Brak programu systemctl: pomijam usługi."
        return 0
    fi
    while IFS=$'\t' read -r zakres usluga; do
        case "$zakres" in '' | '#'*) continue ;; esac
        opcje=(--root="${MIGRACJA_ROOT:-/}")
        [ "$zakres" != uzytkownik ] || opcje=(--user "${opcje[@]}")
        # is-enabled kończy się kodem ≠ 0 dla każdego stanu poza „enabled”; stan jest w wyjściu
        # (systemd 262: „not-found” na stdout, kod 4). Bez wyjścia stan jest nieznany, a reszta
        # listy i tak ma się wypisać.
        stan="$("$systemctl" "${opcje[@]}" is-enabled "$usluga" 2>/dev/null)" || [ -n "$stan" ] ||
            stan=nieznany
        printf '%s\t%s\t%s\n' "$zakres" "$usluga" "$stan"
    done <"$plik" | awk -F '\t' '
        $3 == "enabled" { wlaczone++; next }
        {
            wszystkie++
            if ($3 == "not-found") {
                brak = brak "  " $2 ($1 == "uzytkownik" ? " (użytkownika)" : "") "\n"
                next
            }
            k = ($1 == "uzytkownik") ? "systemctl --user" : "sudo systemctl"
            linia = "  " k " enable --now " $2
            if ($3 == "masked") linia = linia "   (stan: masked, najpierw " k " unmask " $2 ")"
            else if ($3 != "disabled") linia = linia "   (stan: " $3 ")"
            wlacz = wlacz linia "\n"
        }
        END {
            if (wszystkie + wlaczone == 0) {
                print "Na starym systemie nie było usług włączonych ręcznie."
                exit
            }
            if (wszystkie == 0) {
                print "Wszystkie usługi włączone ręcznie na starym systemie (" wlaczone ") są już włączone."
                exit
            }
            if (wlacz != "") {
                print "Usługi włączone ręcznie na starym systemie. Import ich nie włącza: sprawdź, które są potrzebne, i włącz sam:"
                printf "%s", wlacz
            }
            if (brak != "") {
                print "Brak na nowym systemie (zainstaluj paczkę albo pomiń):"
                printf "%s", brak
            }
            if (wlaczone > 0) print "Już włączone: " wlaczone "."
        }
    '
}
