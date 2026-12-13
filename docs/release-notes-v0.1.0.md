First public version.

## What works

- **Output limiter** per headphone or for all headphones.
  - macOS 14.2+: real signal limiter through a Core Audio process tap. macOS asks once
    for the "system audio recording" permission. Nothing is recorded or sent.
  - All versions: volume cap fallback.
- **Headset microphone blocker:** the default input is moved away from Bluetooth
  headset microphones to keep high-quality Bluetooth audio.
- **Global settings with per-headphone overrides**, stored only on your Mac.
- **Earbud controls (read first, then guarded changes):** AirReps / Airoha over
  Bluetooth LE, Nothing / CMF over classic Bluetooth. Unknown models are read-only.
  No firmware update code.

## Estimated, not measured

- All dB values are estimates: *calibration + volume (dB) + signal (dBFS)*. The default
  calibration (100 dB at full scale and full volume) is a guess; adjust it for your
  headphone.

## Known limits

- An app that opens the headset microphone directly still switches the headphones to
  call mode.
- If the audio capture permission is refused, the limiter falls back to the volume cap.
- Earbud protocols are tested against simulated devices only; real-device behaviour is
  not verified yet. Custom EQ and "find my earbuds" are not implemented.

## First launch (Gatekeeper)

The app is signed ad hoc and not notarised. Unzip, move `Auricula.app` to
`Applications`, open it once, then click **Open Anyway** in
**System Settings > Privacy & Security**. Or run
`xattr -dr com.apple.quarantine /Applications/Auricula.app`.
