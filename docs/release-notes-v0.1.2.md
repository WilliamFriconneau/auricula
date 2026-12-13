## New interface

- Quick settings in the menu bar (Control Center style): the active output, the limiter
  switch with its level (slider and Moderate / High / Dangerous badge), the headset-microphone switch,
  and a link to the Settings window (⌘,).
- Settings window with tabs: Headphones, Limiter, Microphone, Earbuds, About. The Earbuds tab
  groups the settings in three cards (Sound, Controls, Connection); two-state settings are switches.
- New look: dark theme with cards, coloured icon chips and coral accents (light theme too),
  and the Geist font (SIL OFL 1.1) bundled with its licence.
- When no headset is connected, the headset-microphone switch is greyed out with
  "No headset connected".

## You choose the headphones

- The "All headphones / This headphone" choice is gone. The Headphones tab lists every output
  Auricula has seen, each with a "This is a headphone" box and its own limit.
- A new output is never limited until you tick it. For a new Bluetooth output the quick settings
  ask once: "Is this a headphone?" (Yes / No, no system notification). No keeps the output
  unlimited and the question is not asked again; you can still tick it in the Headphones tab.
- An output you no longer use can be forgotten from the Headphones tab (trash button, with a
  confirmation). The current output and the built-in speakers cannot be forgotten.
- Speakers, screens (HDMI) and virtual outputs are never limited, even if ticked by mistake.
  When the output is not a designated headphone, the quick settings say so with its real name.

## Settings from 0.1.1

- The global settings are kept: limit, calibration, limiter mode, headset-microphone blocking.
- A headphone that had its own settings becomes a ticked output with those values.
- Without such an entry, the first wireless headphone seen after the update is ticked, with the
  0.1.1 limiter state and limit (0.1.1 treated every wireless headphone as a headphone). Every
  other output starts unticked.
- The 0.1.1 settings are left untouched, so going back to 0.1.1 finds them again
  (see `docs/rollback.md`).

## Maximum volume in plain words

- The limit is shown in dB with a risk badge: Moderate (≤ 85 dB), High (86–95 dB),
  Dangerous (> 95 dB). The detail, with the source of the 85 dB(A) threshold (directive
  2003/10/EC), is in "?" help buttons.
- Two limiter modes (Limiter tab):
  - Simple: blocks the volume slider (no permission needed).
  - Precise: limits the sound itself (asks for the system-audio-recording permission).

## AirReps project 0xAF

- Project 0xAF is now a known model: its settings can be read, and changed with the usual
  guard (read first, known model, re-read after every change).
- The exposed settings use the same names as the AirReps Studio: noise control, ANC
  scene, EQ, game mode, in-ear detection, iOS connect popup, wind-noise reduction,
  multipoint, spatial audio / head tracking, and the tap / press gestures.

## Automatic earbuds detection

- The two "Read" buttons are replaced by automatic detection of the connected earbuds
  (Airoha first, then Nothing / CMF), re-runnable with the "Re-detect" button.
  Detection is read-only: nothing is written.

## Not verified on real hardware

- The earbud protocols are tested against simulated devices. Writing settings to real
  0xAF earbuds has not been tried yet. Writing is limited to known models, after a read,
  and every change is read back.
- dB values are still estimates from your calibration.

## First launch (Gatekeeper)

The app is signed ad hoc and not notarised. Unzip, move `Auricula.app` to
`Applications`, open it once, then click Open Anyway in
System Settings > Privacy & Security. Or run
`xattr -dr com.apple.quarantine /Applications/Auricula.app`.
