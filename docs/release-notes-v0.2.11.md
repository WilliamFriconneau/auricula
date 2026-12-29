# Auricula 0.2.11

Build 16. Follows 0.2.10 (build 15) and changes no existing setting.

- **One equalizer per output**: each output has its own equalizer, off by default. Once on, five
  bands (100 Hz, 300 Hz, 1 kHz, 3 kHz, 8 kHz) are set from −12 to +12 dB, with the curve, the
  values in plain text ("0 dB", true minus sign) and "Reset to Flat". The equalizer runs before the
  limiter, which keeps the final word on the ceiling; when the output is capped by volume (simple
  limiter or speaker maximum), only cuts are applied. The curve follows the output from one Mac
  to another with synced settings.

- **A curve suggested from the level test**: for a headphone, "Suggest a Curve" starts from the
  last quick level test and offers a starting point to adjust by ear, at most 6 dB per band.
  Nothing is applied on its own; "Undo Suggestion" puts the equalizer back as it was. Without a
  test, with an incomplete test or with no gap to correct, the app says why it suggests nothing.

- **The two equalizers no longer add up silently**: Auricula's equalizer and the earbuds'
  equalizer are named separately; when an earbuds preset really changes the sound and Auricula's
  equalizer is on, one sentence says so. Nothing's neutral "Balanced" preset raises nothing.

- **A resizable Settings window**: it grows, shrinks and can enter full screen, with a minimum
  size that cuts nothing.

- **The menu bar icon speaks to VoiceOver**: it announces its state, muted, the output's name or
  the volume as a percentage, in French and in English.

- **Calibration notes say what is missing**: when the estimated level stays at 100 dB, the note
  tells a headphone never tested, the headphone that serves as reference for the others and a
  test that gave no value apart. For the reference headphone, "Quick level test" says it is
  measured again without comparison.

## Not in this version

Local backup of the settings, large text as a finished batch and automatic updates stay out of this
version.
