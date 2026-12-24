# Auricula 0.2.7

## Français

- **Redémarrage après un blocage** : si Auricula ne répond plus, elle repart toute seule, au plus
  trois fois en dix minutes, puis s'arrête avec un message. L'endroit du blocage est noté sur le Mac,
  dans `~/Library/Logs/Auricula` (noms de fonctions seulement).

- **Le bleu est celui du système** : le bleu de l'app vient maintenant de la couleur d'accentuation
  choisie dans Réglages Système > Apparence, la même que celle des panneaux d'Apple. Rien n'est
  choisi à la main : une seule définition pour le menu, la fenêtre de réglages et les images.

Un menu qui ne réagit plus alors que l'app répond encore n'est pas détecté. La cause des blocages
n'est pas établie.

Pour revenir en arrière : voir `rollback.md`.

## English

- **Restart after a freeze**: if Auricula stops answering, it starts again on its own, at most three
  times in ten minutes, then stops with a message. Where it was stuck is noted on the Mac, in
  `~/Library/Logs/Auricula` (function names only).

- **The blue is the system one**: the app's blue now comes from the accent colour chosen in System
  Settings > Appearance, the same one Apple's own panels use. Nothing is picked by hand: one
  definition for the menu, the settings window and the images.

A menu that stops responding while the app still answers is not detected. The cause of the freezes is
not established.

To roll back: see `rollback.md`.
