# Auricula 0.2.9

## Français

- **Chaque sortie a sa limite** : dans le panneau, chaque sortie porte son propre interrupteur, et
  le menu dit en clair ce qu'elle fait (« Volume non limité », « Volume limité à environ 80 dB »).
  Un casque peut garder sa valeur quand les autres suivent la limite commune.

- **Une limite commune** : un curseur commun déplace toutes les sorties d'un coup. Une sortie peut
  garder sa propre valeur, et la migration d'une version à l'autre ne bouge aucune limite.

- **L'onglet du limiteur se lit d'un coup d'œil** : le niveau actuel est une barre qui se remplit
  avec le son, vide quand rien ne joue, le nombre à côté. Les temps d'écoute de l'OMS deviennent
  cinq barres, une par niveau, avec les temps en clair. Une note dit que les couleurs sont un choix
  d'Auricula et pas une règle de l'OMS.

- **Étalonner chaque nouveau casque** : un casque jamais réglé reçoit une ligne discrète sous sa
  sortie, « Pas encore réglé » puis « Régler ». Rien ne s'ouvre tout seul, l'interrupteur reste
  libre et rien n'est obligatoire. La feuille de test dit ce qui va se passer : bips très faibles,
  entendre ou non et pas « entendre bien », ce n'est pas un test d'audition, le volume est mis à un
  niveau sûr, et si un autre son joue le test attend. Chaque bip est annoncé (« Bip 2 sur 6 ·
  1 000 Hz »). « Plus tard » ne change aucun réglage et la ligne disparaît pour de bon ; le test
  reste dans Sorties.

## English

- **Every output keeps its own limit**: each output in the panel has its switch, and the menu says
  what it does in plain words ("Volume not limited", "Volume limited to about 80 dB"). One headphone
  can keep its own value while the others follow the shared limit.

- **A shared limit**: one slider moves every output at once. An output can keep its own value, and
  the migration from one version to the next moves no limit.

- **The limiter tab reads at a glance**: the level now is a bar that fills with the sound, empty
  when nothing plays, with the number beside it. The WHO listening times become five bars, one per
  level, with the times in plain words. A note says the colours are Auricula's choice, not a WHO
  rule.

- **Set up each new headphone**: a headphone nobody has measured gets one discreet line under its
  output, "Not set up yet" then "Set up". Nothing opens by itself, the switch stays free and nothing
  is mandatory. The test sheet says what happens: very soft beeps, hearing or not and not "hearing
  well", not a hearing test, the volume is set to a safe level, and the test waits while another
  sound plays. Each beep is announced ("Beep 2 of 6 · 1,000 Hz"). "Later" changes no setting and the
  line goes away for good; the test stays in Outputs.


## Ce qui n'entre pas dans cette version

- La fenêtre de réglages v2.
- La synchronisation iCloud, et la sauvegarde dans iCloud Drive.
- La sauvegarde locale des réglages : son moteur est écrit et testé, mais rien ne l'appelle encore et son écran de restauration n'existe pas. Elle ne monte pas.
- Les grands caractères : lot à part, pour toutes les fenêtres à la fois.
- La mise à jour automatique : elle demande un flux publié et une clé de signature.
