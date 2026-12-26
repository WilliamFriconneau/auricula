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

## Mesures du 26/12/2026 (branche `linux-offload`, base `49b5959`)

| Essai | Mac (machine virtuelle, run CI 51983298232) | Linux (serveur) |
|---|---|---|
| `AuriculaCoreTests` | 257 essais, 0 échec, 5,68 s | 257 essais, 0 échec, 7,75 s |
| `AuriculaAppTests` | 18 essais, 0 échec, 2,72 s | reste sur Mac (cible SwiftUI/AppKit) |
| Étape `swift test` complète | 13 s | — |
| `scripts/test-core-linux.sh` à froid | — | 18 s (copie, compilation, essais) |

Ce qui reste sur le Mac ne dépend pas de ce dépôt : construction universelle de l'app, essais de
la cible `AuriculaApp`, rendu des 108 images, sonde de localisation du binaire, signature ad hoc
et `ditto`. La signature et la notarisation sont pilotées sous Linux par `scripts/sign-macos-linux.sh`
(voir `docs/signature-notarisation-linux.md`) et attendent le certificat Developer ID.
