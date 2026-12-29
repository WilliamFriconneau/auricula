# Auricula 0.2.7

- **Restart after a freeze**: if Auricula stops answering, it starts again on its own, at most three
  times in ten minutes, then stops with a message. Where it was stuck is noted on the Mac, in
  `~/Library/Logs/Auricula` (function names only).

- **The blue is the system one**: the app's blue now comes from the accent colour chosen in System
  Settings > Appearance, the same one Apple's own panels use. Nothing is picked by hand: one
  definition for the menu, the settings window and the images.

A menu that stops responding while the app still answers is not detected. The cause of the freezes is
not established.

To roll back: see `rollback.md`.
