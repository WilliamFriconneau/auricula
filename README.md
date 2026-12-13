# Auricula

A small, free macOS menu bar app for headphones and earbuds.

- **Output limiter in dB.** Keeps the sound below a level you choose, per headphone.
  You tell Auricula which outputs are headphones; speakers, screens and virtual
  outputs are never limited, and a new Bluetooth output is not limited until you say so.
- **Headset microphone blocker.** Never uses the Bluetooth headset microphone, so
  Bluetooth audio stays in high quality instead of dropping to call mode.
- **Quick settings in the menu bar, everything else in a Settings window** (tabs: Headphones,
  Limiter, Microphone, Earbuds, About). Only the outputs you tick as headphones are limited;
  speakers and screens never are.
- **Earbud controls** for AirReps (Airoha chip) earbuds and Nothing / CMF earbuds:
  battery, firmware version, and the settings in three groups (sound, controls, connection),
  name.

![Quick settings of a limited headphone (render of the real view with demonstration data)](docs/menu-render.png)

Requires macOS 13 or later. The signal limiter needs macOS 14.2 or later.
Licence: GPL-3.0-or-later. Settings are stored only on your Mac.

## Languages

The interface is in English and French. It follows the language of your Mac
(System Settings > General > Language & Region, or the per-app language setting);
any other language falls back to English.
[French render of the quick settings](docs/menu-render-fr.png).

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

### Headset microphone blocker

When the default input becomes a Bluetooth microphone, Auricula switches it to
another microphone (built-in first, then USB, then any other).

**Known limit:** an app that opens the headset microphone directly (some call or
meeting apps let you pick the device) still switches the headphones to call mode.
Choose the built-in microphone in that app's settings.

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

## Fonts

The interface uses [Geist](https://github.com/vercel/geist-font) (SIL Open Font License 1.1;
licence next to the font files in `Sources/AuriculaApp/Resources/Fonts`). If the font cannot be
loaded, the system font is used.

## Checking the interface without hardware

`scripts/render-ui.sh <folder>` renders the quick settings and the five Settings tabs, for two
demonstration scenarios (earbuds, speakers), light and dark, plus a "new output" scenario (quick
settings and Headphones tab) and English renders of the quick settings and the Earbuds tab:
30 PNG files. They are renders of
the real views with fictional data, not screen captures.
