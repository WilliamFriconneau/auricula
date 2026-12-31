<img src="docs/icon.png" width="96" height="96" alt="">

# Auricula

A small, free macOS menu bar app that replaces the system Sound button.

- **A sound panel in the menu bar, laid out like the macOS Sound module**: the volume slider,
  the list of outputs with round badges, the inputs behind "Show More", the settings of the
  active device when it has some, and a link to the Sound settings. The bar icon follows the volume and the mute. To replace the
  system Sound button, a first-launch help opens the right screen and tells you what to hide:
  no system setting is changed for you.
- **Volume of HDMI and DisplayPort screens.** The monitor's own volume control (DDC/CI) is
  used when the screen answers; otherwise the panel says the screen does not accept volume
  control. The sound is never lowered on the Mac instead.
- **Output limiter in dB.** Keeps the sound below a level you choose, per headphone.
  You tell Auricula which outputs are headphones; speakers, screens and virtual
  outputs never get the headphone limiter (speakers can get an optional volume maximum), and a new Bluetooth output is not limited until you say so.
- **An equalizer per output.** Five bands from 100 Hz to 8 kHz, off by default. For a
  headphone, a curve can be suggested from the level test.
- **Headset microphone blocker.** Never uses the Bluetooth headset microphone, so
  Bluetooth audio stays in high quality instead of dropping to call mode. An input you pick
  yourself always wins: the blocker leaves it alone and says so, it never undoes your choice
  in silence.
- **Earbud controls** for AirReps (Airoha chip) earbuds and Nothing / CMF earbuds:
  battery, firmware version, and the settings in three groups (sound, controls, connection),
  name. Everything else is in the Settings window (panes: Outputs, Limiter, General,
  Permissions).

![The sound panel (screen capture with demonstration data)](docs/panel-render.png)

Requires macOS 13 or later. The signal limiter and the equalizer need macOS 14.2 or later.
DDC/CI works on Apple Silicon Macs (see the limits below).
Licence: GPL-3.0-or-later. Settings are kept on your Mac and can sync through
[iCloud Drive](#settings-and-icloud-drive-sync).

## Languages

The interface is in English and French. It follows the language of your Mac
(System Settings > General > Language & Region, or the per-app language setting);
any other language falls back to English.
[The panel in French](docs/panel-render-fr.png).

Translations live in `Sources/AuriculaApp/Resources/<language>.lproj/Localizable.strings`
(the keys are the English strings) and `Resources/<language>.lproj/InfoPlist.strings`
(permission messages). `swift test` fails if a string shown in the app has no
French translation.

## Install

1. Download `Auricula.zip` from the
   [latest release](https://github.com/WilliamFriconneau/auricula/releases/latest)
   and unzip it.
2. Move `Auricula.app` to `Applications`.
3. The app is signed ad hoc, not notarised, so Gatekeeper blocks the first launch.
   Open it once, close the warning, then go to **System Settings > Privacy & Security**
   and click **Open Anyway** next to the Auricula message
   ([Apple help](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac)).
   Alternative in Terminal: `xattr -dr com.apple.quarantine /Applications/Auricula.app`.

A headphones icon appears in the menu bar. There is no Dock icon.

## What works, what is estimated

### Screen volume over HDMI and DisplayPort

macOS usually offers no volume control for the sound that goes out over HDMI or
DisplayPort: the monitor has one, behind the DDC/CI bus. For a screen output,
Auricula uses the monitor's own control, or none:

1. **DDC/CI** (the monitor's own volume, VCP codes 0x62 and 0x8D), reached the same way
   [m1ddc](https://github.com/waydabber/m1ddc) and
   [MonitorControl](https://github.com/MonitorControl/MonitorControl) reach it on Apple
   Silicon (both MIT, credited in NOTICE.md). The screen is asked once when it becomes the
   active output, and again when the panel opens; a slider you drag never queues more than
   one command at a time.
2. **No answer**: the panel says the screen cannot be adjusted. No dead slider, and no
   lowering of the sound on the Mac in its place.

The optional keyboard keys intercept the volume keys only while the active output is a
screen that answers DDC/CI. The macOS Accessibility permission is requested when you
switch the option on, never at launch.

**Known limits** (from the projects above and their troubleshooting guides):

- On Apple Silicon, DDC/CI goes through the display proxy of the Mac's own HDMI,
  Thunderbolt and USB-C ports. Many USB-C to HDMI / DisplayPort **adapters and docks do
  not pass the DDC/CI bus**: such screens cannot be controlled this way (Auricula then says
  the screen does not accept volume control).
- Some monitors do not implement the volume feature, or answer on an unusual I2C
  address; a monitor that stays silent is simply reported as not adjustable.
- Intel Macs are not supported in 0.2.0 (no Apple Silicon display proxy); a screen there
  says so.
- The DDC/CI volume and the loudness limiter never mix: screens are never limited.

### Output limiter

- **Signal limiter (macOS 14.2+).** Auricula uses a Core Audio process tap: the sound of
  all other apps is captured, the original output is muted while it is tapped, and a
  peak limiter plays it back to your headphones with a ceiling computed from your
  target. macOS asks once for the "system audio recording" permission. Nothing is
  recorded or sent anywhere.
- **Volume cap (fallback, all versions).** Auricula lowers the system volume when it goes
  above the value matching your target. It does not look at the signal.
- **The dB values are estimates.** macOS cannot measure the sound pressure at your
  ear. Auricula computes: *level ≈ calibration + volume (dB) + signal (dBFS)*. The
  calibration is the level your headphone produces with a full-scale signal at
  100 % volume. The default (100 dB) is a rough guess: measure it with a sound level
  meter and a test tone, or use the manufacturer sensitivity if you know it.
  When the device does not report a dB volume range, the volume curve is also
  estimated.
- If the tap delivers only silence while other apps play (permission refused, for
  example), Auricula stops the tap and falls back to the volume cap, so you are never
  left without sound.

### Equalizer

Each output has its own equalizer in Settings > Outputs, off by default.

- Five bands (100 Hz, 300 Hz, 1 kHz, 3 kHz, 8 kHz), from −12 to +12 dB, and **Reset to Flat**.
- It runs before the limiter, which keeps the final word on the ceiling. When the output is capped
  by volume (simple limiter or speaker maximum), only cuts are applied.
- For a headphone, **Suggest a Curve** starts from the last quick level test and proposes at most
  6 dB per band, to adjust by ear. Nothing is applied on its own, and **Undo Suggestion** puts the
  equalizer back as it was.
- It needs macOS 14.2 or later and the "system audio recording" permission.
- Earbuds have their own equalizer: the two are named separately, and the app says when both
  change the sound.
- With synced settings, the curve follows the output to your other Macs.

### Headset microphone blocker

When the default input becomes a Bluetooth microphone, Auricula switches it to
another microphone (built-in first, then USB, then any other). An input you pick
yourself in the panel is a choice: the blocker leaves it alone. If that choice is the
headset microphone, the panel says the two contradict each other and offers to let the
blocker act again; the choice is never undone in silence.

**Known limit:** an app that opens the headset microphone directly (some call or
meeting apps let you pick the device) still switches the headphones to call mode.
Choose the built-in microphone in that app's settings.

### Settings and iCloud Drive sync

Settings are kept on your Mac and synced through your own iCloud Drive (folder `Auricula`),
to follow you on your other Macs.

- Nothing is sent before you press **Continue** in the welcome window. Sync then stays on
  until you switch off **Sync with iCloud Drive** in Settings > General > iCloud.
- Level test results are health data and have their own switch, **Include level tests**, on by
  default: turn it off in the welcome window or in the same section.
- Permissions, the keyboard volume keys option and built-in outputs stay specific to each Mac.
- A change from another Mac that would protect less waits for your answer.
- Without iCloud Drive, settings stay on your Mac and the app says so.

### Earbud controls

Nothing is sent to the earbuds until you press a **Read** button. Then:

- **AirReps / Airoha (Bluetooth LE, RACE protocol).** Reads battery, firmware version,
  name and the settings block. A change is allowed only after a fresh, valid read of
  the device and of the settings, and only for device models Auricula knows. Every
  change is read back to confirm it. Unknown models are **read-only**; the "Copy raw
  answers" button copies the read answers (without any address) so support for a
  model can be added.

  The RACE/YFY protocol handling and the setting labels follow the open-source
  [AirReps Studio](https://github.com/airpodsreplicas/airreps-studio) project
  (MIT licence), whose macOS bridge code is the reference for the CoreBluetooth GATT
  transport used here.
- **Nothing / CMF (classic Bluetooth, RFCOMM).** Reads battery, firmware, noise
  control, EQ preset, low latency and in-ear detection. Changes are allowed only for
  models identified through their Fast Pair id, and only after reading the same
  setting.
- Firmware updates are not implemented and never will be.
- Not done: custom (parametric) EQ, "find my earbuds", per-model gesture names.
- Tested only against simulated devices in the unit tests: behaviour on real earbuds
  is not verified yet.

## Build

```sh
swift build
swift test
./scripts/build-app.sh   # dist/Auricula.app and dist/Auricula.zip, ad-hoc signed
```

Device addresses in tests and documentation are placeholders from the documentation
range of RFC 7042 (`00-00-5E-00-53-xx`).

## Licence

GPL-3.0-or-later. See `LICENSE` and `NOTICE.md`.

## Interface

The interface follows Apple's Human Interface Guidelines for macOS: a
[menu, not a popover](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar),
for the menu bar extra, a [Settings window](https://developer.apple.com/design/human-interface-guidelines/settings)
with a toolbar of panes and grouped forms, and only system controls, fonts, colours and materials.

One defect is accepted rather than worked around: the knob of a system slider measures 1,03:1
against its own track (19 × 16 pt). It is the cursor of macOS 26, not a shape this app draws, and
replacing it would cost the window its native behaviour, its keyboard and its coherence with the
rest of the system. It follows Apple's improvement the day Apple makes one.

## Checking the interface without hardware

- `Auricula --demo earbuds|speakers|newoutput` runs the app on fictional data: no audio,
  Bluetooth or saved limiter settings.
- `scripts/capture-ui.sh light|dark <folder>` takes real screen captures, one appearance per run,
  in French and English, of the menu bar icon, the sound panel, the Settings window and the About
  panel (French only). It drives the screen and changes the system appearance: use a dedicated test
  machine, not your own Mac. CI does not run it.
- `scripts/render-ui.sh <folder>` renders the Settings panes and the sound panel off screen, French and English, light and dark (108 PNG files). No session or permission needed; it shows neither the menu bar nor a real window. In these renders the footer notes are right-aligned and the long WHO sentence of the Limiter pane is cut: judge alignment and truncation on the screen captures. CI does not run it: the checks on GitHub only cover the core tests, on Linux (`docs/tests-linux.md`). Building the app, testing it and publishing a release need macOS, and no workflow does it at the moment.
