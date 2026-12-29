# Auricula 0.2.9

- **Every output keeps its own limit**: each output in the panel has its switch, and the menu says
  what it does in plain words ("Volume not limited", "Volume limited to about 80 dB"). One headphone
  can keep its own value while the others follow the shared limit.

- **A shared limit**: one slider moves every output at once. An output can keep its own value, and
  the migration from one version to the next moves no limit.

- **The limiter tab reads at a glance**: the level now is a bar that fills with the sound, empty
  when nothing plays, with the number beside it. The WHO listening times become five bars, one per
  level, with the times in plain words. A note says the colours are Auricula's choice, not a WHO
  rule.

- **Set up each new headphone**: a headphone nobody has measured gets one discreet line under its
  output, "Not set up yet" then "Set up". Nothing opens by itself, the switch stays free and nothing
  is mandatory. The test sheet says what happens: very soft beeps, hearing or not and not "hearing
  well", not a hearing test, the volume is set to a safe level, and the test waits while another
  sound plays. Each beep is announced ("Beep 2 of 6 · 1,000 Hz"). "Later" changes no setting and the
  line goes away for good; the test stays in Outputs.

## Not in this version

- The v2 Settings window.
- iCloud sync, and backup to iCloud Drive.
- Local backup of the settings: its engine is written and tested, but nothing calls it yet and its
  restore screen does not exist. It does not ship.
- Large text: a separate batch, for every window at once.
- Automatic updates: they need a published feed and a signing key.
