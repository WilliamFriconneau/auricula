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

## Font

The interface font is Geist, Copyright (c) 2023 Vercel, in collaboration with basement.studio,
under the SIL Open Font License 1.1 (full text in
`Sources/AuriculaApp/Resources/Fonts/OFL-Geist.txt`). Source: https://github.com/vercel/geist-font

Firmware update (FOTA) commands are deliberately not implemented.

Airoha, AirReps, Nothing and CMF are trademarks of their owners. Auricula is not
affiliated with them.
