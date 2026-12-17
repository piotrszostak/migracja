---
rodzaj: ustawienie
cel: projekt
dlaczego: import paczek spoza repozytoriów pobiera je z AUR, a izolacja przepuszcza tylko domeny z listy, więc bez tego wpisu pobieranie z AUR pada na braku sieci.
---

Dopisać do `sandbox.network.allowedDomains` w `.claude/settings.json` projektu:

```json
"aur.archlinux.org"
```
