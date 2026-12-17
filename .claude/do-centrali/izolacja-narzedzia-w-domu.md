---
rodzaj: zasada
cel: ogólne
dlaczego: izolacja ukrywa katalog domowy, więc narzędzia zainstalowane w ~/.local/bin (np. bats) znikają i sprawdzenie projektu po cichu przestaje działać.
---

Po włączeniu izolacji uruchom pełne sprawdzenie projektu. Narzędzie, którego nie widać, bo leżało w katalogu domowym, kopiujesz do projektu (stała wersja, z licencją, wpis w `docs/decyzje.md`) albo prosisz o instalację systemową; nie odsłaniasz katalogu domowego. Do `sprawdz-izolacje` warto dodać test: komendy z `SPRAWDZENIE` w bramce działają.
