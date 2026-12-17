---
rodzaj: ustawienie
cel: projekt
dlaczego: bramka przed commitem pilnuje tylko sekretów, a zasady projektu wymagają testów i shellchecka przed każdym commitem.
---

W `.githooks/pre-commit` projektu `migracja` ustawić:

```sh
SPRAWDZANE="lib tests bin CLAUDE.md"
SPRAWDZENIE="tests/sprawdz"
```

`tests/sprawdz` uruchamia wszystkie testy (bats z `tests/bats-core/`) i shellcheck; działa w izolacji.
