---
rodzaj: ustawienie
cel: projekt
dlaczego: praktyki z trybem „proponuj” (formularz startu 2026-12-17) mają działać tylko na prośbę użytkownika, a agent je podpowiada w porę.
---

```json
{
  "skillOverrides": {
    "szkic": "user-invocable-only",
    "prototyp": "user-invocable-only",
    "drawing-board": "user-invocable-only",
    "user-roleplay": "user-invocable-only",
    "na-telefonie": "user-invocable-only",
    "przeglad-zasad": "user-invocable-only",
    "ocena-projektu": "user-invocable-only"
  }
}
```
