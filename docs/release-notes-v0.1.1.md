## French interface

- The menu, settings, status and error messages and the permission messages are now
  available in French.
- The language follows the language of your Mac. Any other language falls back to
  English.
- A test checks that every string shown in the app has a French translation.

## Not changed

- No change to the limiter, the microphone blocker or the earbud controls.
- dB values are still estimates from your calibration.
- Earbud protocols are still tested against simulated devices only; behaviour on real
  earbuds and with real audio is not verified yet.

## First launch (Gatekeeper)

The app is signed ad hoc and not notarised. Unzip, move `Auricula.app` to
`Applications`, open it once, then click **Open Anyway** in
**System Settings > Privacy & Security**. Or run
`xattr -dr com.apple.quarantine /Applications/Auricula.app`.
