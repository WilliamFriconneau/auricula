# Auricula 0.1.3

Fixes a serious fault in 0.1.2 (and in the volume cap of earlier versions).

- **Volume loop fixed.** With the limiter on, the volume cap could rewrite the volume hundreds of
  times a second when the output did not settle on the requested value, so the volume could not be
  changed. The cap now lowers the volume once, only when it is above the ceiling, and never insists
  when the output did not move. It lives on its own background queue, with a safety net that pauses
  it if something else keeps fighting over the volume.
- **The menu always answers.** Audio work no longer runs on the main thread, and Quit ends the app
  even if it is in an abnormal state. A watchdog ends the app if the main thread ever stops
  responding for several seconds.
- **Closer to macOS guidelines.** Standard system font, switches, checkbox and slider.
- New regression tests for the volume (can be lowered and raised freely, the cap holds the ceiling,
  no rewrite storm) and for the responsiveness of the main thread.

Writing to the earbuds (0xAF) has still not been tried on real hardware.
