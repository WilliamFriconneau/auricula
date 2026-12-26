# Tests du cœur sous Linux

Les essais `AuriculaCoreTests` ne dépendent que de `Foundation` : logique, textes, traductions,
règles de source (tailles de texte, interrupteur accessible, noms de fichiers). Ils tournent sous
Linux, sans Xcode, sans Sparkle et sans machine virtuelle Mac. Aucun essai n'est retiré : c'est la
totalité de la cible `AuriculaCoreTests` qui s'exécute.

## Commande

Sur un Linux avec une trousse Swift 5.9 ou plus récente :

```sh
scripts/test-core-linux.sh
```

Le script recopie `Sources/`, `Tests/AuriculaCoreTests` et `Resources/` dans un dossier temporaire,
écrit une recette minimale (cibles `AuriculaCore` et `AuriculaCoreTests` seulement), puis lance
`swift test`. Les essais lisent les sources de l'app et les tables `Localizable.strings` à côté
d'eux : la copie complète garde ces contrôles sans toucher au Mac. `SWIFT=/chemin/vers/swift`
choisit la trousse ; les arguments restants passent à `swift test`.

Sur le serveur, la trousse Swift 6.4.4 vit dans `tools/swift/x`, avec un sysroot privé dans
`tools/sysroot` (pas de root). Le lanceur local est `tools/linux-swift/run-core-tests.sh` :

```sh
sh tools/linux-swift/run-core-tests.sh /chemin/vers/auricula-next
```

## Mesures du 26/12/2026 (base `0bf8a50`)

| Essai | Mac (machine virtuelle, run CI 51968217666) | Linux (serveur) |
|---|---|---|
| `AuriculaCoreTests` | 250 essais, 0 échec, 5,89 s | 250 essais, 0 échec, 7,54 s |
| `AuriculaAppTests` | 18 essais, 0 échec, 2,97 s | reste sur Mac (cible SwiftUI/AppKit) |
| Étape `swift test` complète | 13 s | — |
| `scripts/test-core-linux.sh` à froid | — | 20 à 32 s (copie, compilation, essais) |

Temps actif de la machine virtuelle par version (run 51968217666) : 2 min 25 s (checkout 2 s,
build 10 s, tests 13 s, e2e 115 s, envois 5 s), sans compter la file d'attente du runner. Après
déplacement des tests du cœur sur Linux, le même run ferait environ 2 min 17 s (étape de tests
ramenée de 13 s à environ 5 s pour les 18 essais de l'app) ; à confirmer au prochain run CI.

Ce qui reste sur le Mac ne dépend pas de ce dépôt : construction universelle de l'app, essais de
la cible `AuriculaApp`, rendu des images, sonde de localisation du binaire, signature ad hoc et
`ditto`. La signature et la notarisation sont pilotées sous Linux par
`scripts/sign-macos-linux.sh` (voir `docs/signature-notarisation-linux.md`) et attendent le
certificat Developer ID.
