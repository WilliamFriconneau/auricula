# Signature et notarisation macOS depuis Linux

Pilote fondé sur `rcodesign` (projet `apple-codesign`, Gregory Szorc), binaire
Linux statique, version 0.29.0. Le script `scripts/sign-macos-linux.sh` signe
un paquet `.app` avec ses paquets imbriqués (frameworks, services XPC,
extensions), avec des droits par cible, puis prépare la notarisation et
l'agrafage. Aucune machine Mac n'est nécessaire pour la signature elle-même.

## Mise en place

- Télécharger la version 0.29.0 : `apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz`
  depuis les versions publiées du projet `apple-codesign` (archive vérifiée
  sha256 `dbe85cedd8ee4217b64e9a0e4c2aef92ab8bcaaa41f20bde99781ff02e600002`).
  Le binaire `rcodesign` extrait a pour sha256
  `dab9a7465f96aba3c81e793775510f745b91a46b6418e89f7317b5d8fc7bcea2`.
- Le poser hors du dépôt et passer son chemin par `RCODESIGN`, ou le copier
  sous `scripts/rcodesign` ou `tools/rcodesign/rcodesign`.
- Prérequis : Linux, `bash`, `unshare`, `chroot`, `python3`, `tar`. La
  signature hors réseau utilise les espaces de noms utilisateur, PID et
  réseau, puis un `chroot` privé : aucun fichier du serveur n'y est visible
  en dehors du paquet à signer, du certificat et du binaire `rcodesign`.

## Essai sans matériel Apple : certificat auto-signé jetable

```
RCODESIGN=/chemin/rcodesign scripts/sign-macos-linux.sh self-test \
  dist/Auricula.app /tmp/essai-signature
```

Le mode `self-test` :

- crée un certificat auto-signé jetable dans le dossier temporaire privé ;
- copie le paquet dans un espace isolé, y ajoute une extension synthétique
  (`AuriculaPilot.appex`) et deux fichiers de droits de test ;
- signe l'application, l'extension et leurs droits avec l'option runtime
  durci, sans horodatage Apple et sans réseau ;
- exclut de la signature les bundles de ressources sans exécutable
  (`Auricula_AuriculaApp.bundle` par exemple) : ils restent des ressources de
  l'application et chaque fichier qu'ils contiennent est scellé par le
  `CodeResources` parent, sans signature interne ;
- vérifie chaque binaire avec `rcodesign verify`, vérifie le scellement des
  bundles de ressources et écrit un rapport public (sans aucune clé) dans le
  dossier de sortie.

Il produit `Auricula-pilot-signed.app`, `pilot-signed.tar.gz` et
`pilot-report.txt`. Le certificat jetable n'est jamais copié dans la sortie
et le dossier de travail est supprimé à la sortie.

La vérification qui fait foi reste Apple : sur la machine virtuelle macOS,

```
tar -xzf pilot-signed.tar.gz
codesign --verify --deep --strict --verbose=2 Auricula-pilot-signed.app
codesign -d --entitlements - Auricula-pilot-signed.app
codesign -d --entitlements - Auricula-pilot-signed.app/Contents/PlugIns/AuriculaPilot.appex
```

`rcodesign verify` affiche lui-même un avertissement : il ne remplace pas
`codesign` pour un paquet destiné à la distribution. En particulier, il ne
voit pas une signature interne ajoutée dans un bundle de ressources : Apple
refuse alors le paquet (`a sealed resource is missing or invalid / file added:
.../_CodeSignature/CodeResources`). Le script évite ce cas et la commande
suivante contrôle un paquet sans le modifier :

```
scripts/sign-macos-linux.sh check APP.app
```

Elle échoue si un bundle de ressources sans exécutable possède son propre
`_CodeSignature` ou si l'un de ses fichiers manque dans le `CodeResources` du
parent. Contrôle Apple effectué le 26/12/2026 sur le paquet d'essai :
`codesign --verify --deep --strict --verbose=2` sort 0 et affiche `valid on
disk` et `satisfies its Designated Requirement` (app, extension synthétique,
droits et runtime durci).

## Signature réelle (certificat Developer ID Application)

Le certificat et sa clé restent hors du dépôt et ne passent jamais dans un
message. Le script reçoit le chemin du fichier :

- `.p12` / `.pfx` avec `--password-file` (mot de passe dans un fichier
  séparé, jamais en argument de commande) ;
- ou PEM unifié (certificat et clé privée dans le même `.pem`).

Exemple générique :

```
RCODESIGN=/chemin/rcodesign scripts/sign-macos-linux.sh sign \
  --cert /hors-depot/developer-id.p12 \
  --password-file /hors-depot/developer-id.password \
  dist/Auricula.app dist/Auricula-signe.app
```

Par défaut, `sign` emploie `--for-notarization` : le certificat doit être
émis par Apple, le runtime durci est activé sur tous les binaires et
l'horodatage Apple est requis (réseau sortant). Le certificat et son mot de
passe sont copiés dans le `chroot` privé seulement le temps de la signature,
puis supprimés avec le dossier temporaire.

Droits par cible : répéter `--entitlement CHEMIN_RELATIF=FICHIER_PLIST`, où
`CHEMIN_RELATIF` est le chemin du binaire ou du paquet imbriqué depuis la
racine de l'application. Exemple pour une application avec une extension et
un service XPC :

```
  --entitlement "Contents/MacOS/MonApp=/hors-depot/monapp.entitlements" \
  --entitlement "Contents/PlugIns/MonExtension.appex/Contents/MacOS/MonExtension=/hors-depot/extension.entitlements" \
  --entitlement "Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Downloader.xpc/Contents/MacOS/Downloader=/hors-depot/sparkle-downloader.entitlements"
```

Un paquet imbriqué qui porte des droits les perd si aucun `--entitlement` ne
lui en donne : les droits doivent être fournis pour chaque binaire qui en
porte, sans les recopier d'une cible à l'autre. `--team-name NOM` est
optionnel avec un certificat Apple ; il n'est utile qu'à l'essai.

Mode `--offline` : même mécanique, sans Apple et sans horodatage, avec un
certificat de test seulement (`--timestamp-url none`, pas de
`--for-notarization`). Il sert à vérifier un `.p12` ou des droits avant le
vrai certificat, jamais à publier.

## Notarisation et agrafage

Créer d'abord la clé API App Store Connect au format JSON attendu par
`rcodesign`, à partir de l'identifiant d'émetteur, de l'identifiant de clé et
du fichier `.p8` téléchargé depuis App Store Connect :

```
scripts/sign-macos-linux.sh encode-api-key \
  EMETTEUR ID_CLE /hors-depot/AuthKey.p8 /hors-depot/cle-notarisation.json
```

La sortie est créée en mode 600. La clé API ne doit jamais entrer dans le
dépôt ; le script refuse un fichier situé dans l'arbre git courant.

Soumettre un paquet signé (archive ou paquet accepté par le service Apple) :

```
scripts/sign-macos-linux.sh notarize \
  --api-key-file /hors-depot/cle-notarisation.json --staple \
  dist/Auricula.zip
```

Options : `--wait` attend le résultat sans agrafer, `--staple` attend puis
agrafe, `--dry-run` affiche seulement la commande sans contacter Apple.
`staple` seul ré-agrafe un paquet déjà notarié. En cas d'interruption,
`rcodesign notary-list` et `rcodesign notary-wait` reprennent une soumission
avec la même clé API ; `rcodesign notary-log` donne le journal d'un refus.

## Limites connues à ce jour

- Certificat Developer ID et clé API App Store Connect pas encore émis : la
  signature réelle, l'horodatage Apple et la soumission de notarisation n'ont
  donc pas encore été exercés. Seuls l'auto-signé jetable, le `.p12` de test
  hors réseau, les droits par cible et l'encodage d'une clé API factice l'ont
  été.
- La notarisation exige un paquet signé avec un vrai certificat Apple et un
  réseau autorisé vers Apple ; aucune garantie d'acceptation Apple n'est
  donnée avant le premier envoi réel.
