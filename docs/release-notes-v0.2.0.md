# Auricula 0.2.0

**Jamais publiée.** Cette version n'a aucune publication GitHub : ces notes sont gardées pour
mémoire, et rien de cette version n'est téléchargeable. **Never published.** This version has no
GitHub release: these notes are kept for the record, and nothing of it can be downloaded.

## Français

- **Le panneau Son.** L'icône d'Auricula ouvre maintenant un panneau dans le style du module
  Son de macOS : le curseur de volume, la liste des sorties en pastilles rondes, « En afficher plus »
  (entrée et réglages d'Auricula) et les réglages Son. La sortie active déplie les réglages de
  son appareil quand il en a. L'icône de la barre suit le volume et le muet.
- **Remplacer le bouton Son d'Apple.** Au premier lancement, une aide ouvre le bon écran des
  Réglages Système et dit quoi masquer. Auricula ne modifie aucun réglage à votre place.
  **Ce que vous perdez en masquant le bouton d'Apple :** Auricula ne liste pas les destinations
  AirPlay comme une Apple TV ; vous ne pourrez plus les choisir depuis la barre des menus.
- **Volume des écrans HDMI et DisplayPort.** La commande DDC/CI de l'écran est utilisée quand
  l'écran répond ; sinon le panneau dit
  que l'écran n'accepte pas le réglage du volume, sans jamais montrer un curseur qui n'agit pas et sans jamais
  baisser le son du Mac à la place de l'écran.
- **Touches de volume du clavier** pour un écran réglé par DDC/CI, en option : l'autorisation
  Accessibilité est demandée au moment où vous activez l'option, jamais au premier lancement.
- **Micro : votre choix gagne.** Une entrée choisie dans le panneau n'est plus jamais annulée
  en silence par le bloqueur de micro du casque ; si les deux se contredisent, le panneau le
  dit et propose d'utiliser un autre micro.
- **Niveaux en dB.** Ce sont des estimations, non mesurées : ils ne garantissent pas la protection de
  votre audition. Le limiteur baisse le son du casque pour viser le niveau choisi.
- **Repères d'écoute.** Vert jusqu'à 80 dB, orange de 81 à 90, rouge au-delà : ces couleurs sont un
  choix d'Auricula, pas une règle officielle. Les réglages donnent la durée d'écoute par semaine
  selon [l'OMS (6 mars 2026)](https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening).
  La limite proposée pour un casque passe à 80 dB ; une limite déjà enregistrée ne change pas.
- Le limiteur ne s'applique toujours qu'aux sorties cochées comme casques : ni les
  haut-parleurs, ni les écrans.

**Pas encore essayé sur du matériel réel :** le volume et le muet d'un écran par DDC/CI, les
touches du clavier avec un écran, l'écriture d'un réglage sur des écouteurs (dont le
renommage). Ces fonctions ne sont vérifiées que par des tests avec des appareils simulés.

Limites connues : certains adaptateurs USB-C vers HDMI/DisplayPort ne font pas passer le bus
DDC/CI ; Intel n'est pas pris en charge pour la commande DDC/CI dans cette version ; les
touches du clavier ne pilotent qu'un écran qui répond à la commande DDC/CI.

Pour revenir en arrière : la 0.1.5 reste téléchargeable.

## English

- **The Sound panel.** Auricula's icon now opens a panel in the style of the macOS Sound
  module: the volume slider, the list of outputs with round badges, "Show More" (input and
  Auricula settings) and Sound Settings. The active output opens the settings of its device
  when it has any. The bar icon follows the volume and the mute.
- **Replacing the system Sound button.** On first launch, a help opens the right System
  Settings screen and tells you what to hide. Auricula never changes a system setting for you.
  **What you lose by hiding Apple's button:** Auricula does not list AirPlay destinations such
  as an Apple TV; you can no longer pick them from the menu bar.
- **HDMI and DisplayPort screen volume.** The screen's own DDC/CI control is used when the
  screen answers; otherwise the panel
  says the screen does not accept volume control, never shows a slider that does nothing, and never
  lowers the Mac's sound in the screen's place.
- **Keyboard volume keys** for a DDC/CI screen, optional: the Accessibility permission is
  asked for when you switch the option on, never at first launch.
- **Microphone: your choice wins.** An input picked in the panel is never silently undone by
  the headset-microphone blocker; when the two contradict, the panel says so and offers to
  use another microphone.
- **dB levels.** They are estimates, not measurements: they do not guarantee your hearing is
  protected. The limiter turns the headphone down to aim for the chosen level.
- **Listening marks.** Green up to 80 dB, orange from 81 to 90, red above: these colors are
  Auricula's choice, not an official rule. Settings give the weekly listening time according to
  [the WHO (6 March 2026)](https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening).
  The limit proposed for a headphone is now 80 dB; a limit already stored does not change.
- The limiter still applies only to outputs ticked as headphones: neither speakers nor
  screens.

**Not yet tried on real hardware:** screen volume and mute over DDC/CI, the keyboard keys
with a screen, writing a setting to earbuds (renaming included). These are only checked by
tests against simulated devices.

Known limits: some USB-C to HDMI/DisplayPort adapters do not pass the DDC/CI bus; Intel is
not supported for DDC/CI in this version; the keyboard keys only drive a screen that answers
DDC/CI.

To roll back: 0.1.5 stays available.
