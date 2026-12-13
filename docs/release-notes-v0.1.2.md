## Shorter menu, real Settings window

- The menu-bar view is now short: status, limiter on/off, the maximum-volume slider
  with a risk badge, and two buttons (Settings…, Quit).
- All the detailed settings moved to a real Settings window (⌘,): per-headphone scope,
  limiter mode, calibration, microphone, and the earbuds controls.

## Limiter only acts on headphones

- The limiter no longer acts on built-in speakers or HDMI/Display output. When the
  output is not a headphone or earbuds, the menu shows "No headphone connected: no limit".
- Bluetooth, Bluetooth LE and USB audio are treated as headphones; a built-in port is
  checked by its name (a plugged-in headphone is detected, an empty jack is not).

## Maximum volume in plain words

- The slider is labelled "Headphone maximum volume" and shows the limit as a percentage
  of the volume slider with the dB in parentheses (e.g. "60 % of volume (85 dB)").
- A risk badge shows the category of the chosen maximum:
  - **Safe** (≤ 85 dB), **Loud** (86–95 dB), **Risky** (> 95 dB).
- Two limiter modes in the Settings window:
  - **Simple**: blocks the volume slider (no permission needed).
  - **Precise**: limits the sound itself (asks for the system-audio-recording permission).

## AirReps project 0xAF

- Project 0xAF is now a known model: its settings can be read and changed (with the
  usual guard: read first, known model, re-read after every change).
- The exposed settings use the same names as the AirReps Studio: noise control, ANC
  scene, EQ, game mode, in-ear detection, iOS connect popup, wind-noise reduction,
  multipoint, spatial audio / head tracking, and the tap / press gestures.

## Automatic earbuds detection

- The two "Read" buttons are replaced by automatic detection of the connected earbuds
  (Airoha first, then Nothing / CMF), re-runnable with the "Re-detect" button.
  Detection is read-only: nothing is written.

## Not verified on real hardware

- The earbud protocols are tested against simulated devices. Writing settings is
  limited to known models, after a read, and every change is read back.
- dB values are still estimates from your calibration.

## First launch (Gatekeeper)

The app is signed ad hoc and not notarised. Unzip, move `Auricula.app` to
`Applications`, open it once, then click **Open Anyway** in
**System Settings > Privacy & Security**. Or run
`xattr -dr com.apple.quarantine /Applications/Auricula.app`.
