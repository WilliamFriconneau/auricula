# Notice

Auricula is free software under the GNU General Public License, version 3 or later
(see `LICENSE`).

## Protocol information

Auricula contains no code copied from other projects. Its protocol code is an
independent implementation written from protocol facts (frame layouts, command
numbers, value meanings).

- **Airoha RACE / AirReps earbuds.** Frame layout, the vendor settings commands and
  their value meanings were learned from the MIT-licensed projects
  [airreps-studio](https://github.com/airpodsreplicas/airreps-studio) and
  [airreps-popup](https://github.com/airpodsreplicas/airreps-popup).
  Their licence notice:

  > MIT License
  >
  > Copyright (c) 2026 AirReps
  >
  > Permission is hereby granted, free of charge, to any person obtaining a copy of
  > this software and associated documentation files (the "Software"), to deal in the
  > Software without restriction, including without limitation the rights to use,
  > copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the
  > Software, and to permit persons to whom the Software is furnished to do so,
  > subject to the following conditions:
  >
  > The above copyright notice and this permission notice shall be included in all
  > copies or substantial portions of the Software.
  >
  > THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
  > IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
  > FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
  > COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN
  > AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
  > WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

- **Nothing / CMF.** The frame layout (header, CRC-16/MODBUS) and command numbers are
  public protocol facts, documented for example in
  [this write-up](https://bharadwajraju.com/posts/nothing-ear-2-on-linux/). No code
  from other Nothing client projects is used.

Firmware update (FOTA) commands are deliberately not implemented.

Airoha, AirReps, Nothing and CMF are trademarks of their owners. Auricula is not
affiliated with them.

## Display volume over DDC/CI

Auricula's DDC/CI code is an independent implementation written from documented facts
(the I2C packet format and the VCP codes of the DDC/CI specification, and how the
display proxy is reached on Apple Silicon). No file is copied from another project.
The approach and several protocol facts were learned from:

- **m1ddc** (MIT licence), https://github.com/waydabber/m1ddc — the IOAVService I2C
  transport on Apple Silicon, the DDC packet format, the reply validation and the
  MCDP29xx chip address.
- **MonitorControl** (MIT licence), https://github.com/MonitorControl/MonitorControl —
  the display discovery path and the volume (VCP 0x62) and mute (VCP 0x8D) features.
- **AppleSiliconDDC** (MIT licence), https://github.com/waydabber/AppleSiliconDDC —
  the first public description of the DCPAVServiceProxy route.

Their licence notice (MIT, same text for the three projects, copyright holders vary):

> MIT License
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of
> this software and associated documentation files (the "Software"), to deal in the
> Software without restriction, including without limitation the rights to use,
> copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the
> Software, and to permit persons to whom the Software is furnished to do so,
> subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
> FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
> COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN
> AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
> WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Keyboard media keys

The media-key event tap (NX_SYSDEFINED events, the key code and press state in the
`data1` field) follows the well-known pattern of BackgroundMusic
(GPL-2.1-or-later, https://github.com/audiohz/BackgroundMusic-app) and AudioCap
(MIT licence, https://github.com/insidegui/AudioCap). Auricula's implementation is
its own; the pure logic (which key, which action, when to intercept) is unit tested
in `AuriculaCore`.
