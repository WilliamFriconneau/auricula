# Auricula 0.2.11

Build 16. Elle suit la 0.2.10 (build 15) et ne change aucun réglage existant.

## Français

- **Un égaliseur par sortie** : chaque sortie a son propre égaliseur, éteint par défaut. Une fois
  allumé, cinq bandes (100 Hz, 300 Hz, 1 kHz, 3 kHz, 8 kHz) se règlent de −12 à +12 dB, avec la
  courbe, les valeurs en clair (« 0 dB », vrai signe moins) et « Remettre à plat ». L'égaliseur
  s'applique avant le limiteur, qui garde le dernier mot sur le plafond ; quand la sortie est
  plafonnée par le volume (limiteur simple ou maximum d'enceinte), seules les baisses sont
  appliquées. La courbe suit la sortie d'un Mac à l'autre avec les réglages synchronisés.

- **Une courbe proposée d'après le test de niveau** : pour un casque, « Proposer une courbe » part
  du dernier test rapide du niveau et propose un point de départ à ajuster à l'oreille, à 6 dB au
  plus par bande. Rien n'est appliqué tout seul ; « Annuler la proposition » remet l'égaliseur
  dans l'état d'avant. Sans test, avec un test incomplet ou sans écart à corriger, l'app dit
  pourquoi elle ne propose rien.

- **Les deux égaliseurs ne se mélangent plus sans le dire** : celui d'Auricula et celui des
  écouteurs sont nommés séparément ; quand un préréglage des écouteurs modifie vraiment le son et
  que l'égaliseur d'Auricula est allumé, une phrase le signale. Le préréglage neutre « Balanced »
  des Nothing ne déclenche rien.

- **Une fenêtre de réglages redimensionnable** : elle s'agrandit, se réduit et peut passer en
  plein écran, avec une taille minimale qui ne coupe rien.

- **L'icône de la barre des menus parle à VoiceOver** : elle annonce son état, muet, le nom de la
  sortie ou le volume en pourcentage, en français comme en anglais.

- **Les notes d'étalonnage disent ce qui manque** : quand le niveau estimé reste à 100 dB, la note
  distingue un casque jamais testé, le casque qui sert de repère aux autres et un test qui n'a pas
  donné de valeur. Pour le casque repère, « Test rapide du niveau » dit qu'il est mesuré à nouveau
  sans comparaison.

## English

- **One equalizer per output**: each output has its own equalizer, off by default. Once on, five
  bands (100 Hz, 300 Hz, 1 kHz, 3 kHz, 8 kHz) are set from −12 to +12 dB, with the curve, the
  values in plain text ("0 dB", true minus sign) and "Reset to Flat". The equalizer runs before the
  limiter, which keeps the final word on the ceiling; when the output is capped by volume (simple
  limiter or speaker maximum), only cuts are applied. The curve follows the output from one Mac
  to another with synced settings.

- **A curve suggested from the level test**: for a headphone, "Suggest a Curve" starts from the
  last quick level test and offers a starting point to adjust by ear, at most 6 dB per band.
  Nothing is applied on its own; "Undo Suggestion" puts the equalizer back as it was. Without a
  test, with an incomplete test or with no gap to correct, the app says why it suggests nothing.

- **The two equalizers no longer add up silently**: Auricula's equalizer and the earbuds'
  equalizer are named separately; when an earbuds preset really changes the sound and Auricula's
  equalizer is on, one sentence says so. Nothing's neutral "Balanced" preset raises nothing.

- **A resizable Settings window**: it grows, shrinks and can enter full screen, with a minimum
  size that cuts nothing.

- **The menu bar icon speaks to VoiceOver**: it announces its state, muted, the output's name or
  the volume as a percentage, in French and in English.

- **Calibration notes say what is missing**: when the estimated level stays at 100 dB, the note
  tells a headphone never tested, the headphone that serves as reference for the others and a
  test that gave no value apart. For the reference headphone, "Quick level test" says it is
  measured again without comparison.

## Ce qui n'entre pas dans cette version

La sauvegarde locale des réglages, les grands caractères comme lot achevé et la mise à jour
automatique restent hors de cette version.
