# Auricula 0.2.0

## Français

- **Le panneau Son.** L'icône d'Auricula ouvre maintenant un panneau dans le style du module
  Son de macOS : le curseur de volume, la liste des sorties avec icône et coche, l'entrée au
  clic, et l'accès aux réglages Son. L'icône de la barre suit le volume et le muet. Le
  limiteur, le bloqueur de micro et les réglages des écouteurs restent là.
- **Remplacer le bouton Son d'Apple.** Au premier lancement, une aide ouvre le bon écran des
  Réglages Système et dit quoi masquer. Auricula ne modifie aucun réglage à votre place.
- **Volume des écrans HDMI et DisplayPort.** La commande DDC/CI de l'écran est utilisée quand
  l'écran répond ; sinon le volume de macOS si l'adaptateur en expose un ; sinon le panneau dit
  que l'écran n'est pas réglable, sans jamais montrer un curseur qui n'agit pas et sans jamais
  baisser le son du Mac à la place de l'écran.
- **Touches de volume du clavier** pour un écran réglé par DDC/CI, en option : l'autorisation
  Accessibilité est demandée au moment où vous activez l'option, jamais au premier lancement.
- **Micro : votre choix gagne.** Une entrée choisie dans le panneau n'est plus jamais annulée
  en silence par le bloqueur de micro du casque ; si les deux se contredisent, le panneau le
  dit et propose de laisser le bloqueur agir.
- Le limiteur ne s'applique toujours qu'aux sorties cochées comme casques : ni les
  haut-parleurs, ni les écrans.

Limites connues : certains adaptateurs USB-C vers HDMI/DisplayPort ne font pas passer le bus
DDC/CI ; Intel n'est pas pris en charge pour la commande DDC/CI dans cette version ; les
touches du clavier ne pilotent qu'un écran qui répond à la commande DDC/CI.

Pour revenir en arrière : la 0.1.5 reste téléchargeable.

## English

- **The Sound panel.** Auricula's icon now opens a panel in the style of the macOS Sound
  module: the volume slider, the list of outputs with an icon and a checkmark, the input on
  click, and the Sound settings. The bar icon follows the volume and the mute. The limiter,
  the microphone blocker and the earbud settings are still there.
- **Replacing the system Sound button.** On first launch, a help opens the right System
  Settings screen and tells you what to hide. Auricula never changes a system setting for you.
- **HDMI and DisplayPort screen volume.** The screen's own DDC/CI control is used when the
  screen answers; otherwise macOS' volume if the adapter exposes one; otherwise the panel
  says the screen is not adjustable, never shows a slider that does nothing, and never
  lowers the Mac's sound in the screen's place.
- **Keyboard volume keys** for a DDC/CI screen, optional: the Accessibility permission is
  asked for when you switch the option on, never at first launch.
- **Microphone: your choice wins.** An input picked in the panel is never silently undone by
  the headset-microphone blocker; when the two contradict, the panel says so and offers to
  let the blocker act again.
- The limiter still applies only to outputs ticked as headphones: neither speakers nor
  screens.

Known limits: some USB-C to HDMI/DisplayPort adapters do not pass the DDC/CI bus; Intel is
not supported for DDC/CI in this version; the keyboard keys only drive a screen that answers
DDC/CI.

To roll back: 0.1.5 stays available.
