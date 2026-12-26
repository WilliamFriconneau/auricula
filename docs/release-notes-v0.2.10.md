# Auricula 0.2.10

Cette version n'est pas encore construite ni livrée. Elle annonce son numéro de build à l'avance,
comme la règle du 26 décembre 2026 l'exige : **build 15**.

## Français

- **Le niveau affiché est toujours une mesure, jamais un exemple** : la ligne « Niveau actuel » ne
  peut plus recevoir de valeur inventée, ni par l'app, ni par une sonde de rendu. Quand rien ne
  joue, elle montre un tiret et la phrase « Seulement quand un son joue ». Une image de l'app ne
  peut donc plus annoncer un niveau que le Mac n'a pas mesuré.

- **Un numéro de build par version, sans exception** : la 0.2.8 et la 0.2.9 étaient sorties toutes
  deux en build 12, et rien ne distinguait leurs deux binaires. Le numéro de build vit maintenant
  dans un seul fichier du dépôt, `Resources/build-history.txt`, il monte à chaque version publiée
  et ne se réutilise pas. La compilation refuse de partir si le numéro de `Info.plist` n'est pas la
  dernière ligne de ce fichier, et un essai échoue si deux versions partagent un numéro.

## English

- **The level on screen is always a measurement, never an example**: the "Level now" line can no
  longer receive an invented value, neither from the app nor from a render probe. When nothing
  plays, it shows a dash and the sentence "Only while sound plays." A picture of the app can
  therefore no longer announce a level the Mac has not measured.

- **One build number per version, without exception**: 0.2.8 and 0.2.9 both went out as build 12,
  and nothing told their two binaries apart. The build number now lives in a single file of the
  repository, `Resources/build-history.txt`, it rises with every published version and is never
  reused. The build refuses to start if the number in `Info.plist` is not the last line of that
  file, and a test fails if two versions share a number.

## Ce qui n'entre pas dans cette version

Rien n'est encore tranché pour la suite : fenêtre de réglages v2, synchronisation iCloud, sauvegarde
locale des réglages, grands caractères, mise à jour automatique. Ces lignes seront tranchées avant
la construction.
