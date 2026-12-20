# shellcheck shell=bash
# Krohnkite (skrypt KWin do kafelkowania): wersja i ustawienia przy eksporcie (pkt 14 planu).
# Tylko odczyt. Wczytanie pliku tylko definiuje funkcje.

# krohnkite_wersja
# Wypisuje wersję (KPlugin.Version z metadata.json) zainstalowanego Krohnkite: najpierw
# ~/.local/share/kwin/scripts/krohnkite, potem ${MIGRACJA_ROOT:-}/usr/share/kwin/scripts/krohnkite.
# Bez Krohnkite (albo bez pola Version): kod 1 i pusto.
krohnkite_wersja() {
    local katalog
    for katalog in "$HOME/.local/share/kwin/scripts/krohnkite" \
        "${MIGRACJA_ROOT:-}/usr/share/kwin/scripts/krohnkite"; do
        [ -f "$katalog/metadata.json" ] || continue
        # Pierwsze pole "Version" w pliku; w metadata.json skryptów KWin jest tylko w KPlugin.
        awk '
            match($0, /"Version"[[:space:]]*:[[:space:]]*"[^"]*"/) {
                w = substr($0, RSTART, RLENGTH); sub(/^"Version"[[:space:]]*:[[:space:]]*"/, "", w)
                sub(/"$/, "", w); print w; znaleziona = 1; exit
            }
            END { exit !znaleziona }
        ' "$katalog/metadata.json"
        return
    done
    return 1
}

# krohnkite_ustawienia [KWINRC] – domyślnie $HOME/.config/kwinrc.
# Wyjście: <klucz>\t<wartość> dla każdego wpisu sekcji [Script-krohnkite], w kolejności z pliku;
# wartość w zapisie KConfig z pliku (z escapowaniem, np. \s, \t), żeby import odtworzył ją
# dokładnie. Komentarze, puste linie i podsekcje ([Script-krohnkite][$i]) pominięte.
# Brak pliku albo sekcji: pusto, kod 0.
krohnkite_ustawienia() {
    local plik="${1:-$HOME/.config/kwinrc}"
    [ -f "$plik" ] || return 0
    awk '
        /^[[:space:]]*($|#)/ { next }
        /^\[/ { w_sekcji = ($0 == "[Script-krohnkite]"); next }
        w_sekcji && (p = index($0, "=")) { printf "%s\t%s\n", substr($0, 1, p - 1), substr($0, p + 1) }
    ' "$plik"
}
