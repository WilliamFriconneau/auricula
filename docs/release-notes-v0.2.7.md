# Auricula 0.2.7

## Français

- **Redémarrage après un blocage** : si Auricula ne répond plus, elle repart toute seule, au plus
  trois fois en dix minutes, puis s'arrête avec un message. L'endroit du blocage est noté sur le Mac,
  dans `~/Library/Logs/Auricula` (noms de fonctions seulement).

Un menu qui ne réagit plus alors que l'app répond encore n'est pas détecté. La cause des blocages
n'est pas établie.

Pour revenir en arrière : voir `rollback.md`.

## English

- **Restart after a freeze**: if Auricula stops answering, it starts again on its own, at most three
  times in ten minutes, then stops with a message. Where it was stuck is noted on the Mac, in
  `~/Library/Logs/Auricula` (function names only).

A menu that stops responding while the app still answers is not detected. The cause of the freezes is
not established.

To roll back: see `rollback.md`.
