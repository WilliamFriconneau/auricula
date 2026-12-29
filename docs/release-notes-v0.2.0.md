# Auricula 0.2.0

**Never published.** This version has no GitHub release: these notes are kept for the
record, and nothing of it can be downloaded.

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
