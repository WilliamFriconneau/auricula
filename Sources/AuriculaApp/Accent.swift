// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit

/// The one accent colour of Auricula: the system accent colour, the same one Apple's own panels
/// use (System Settings > Appearance). No value is written here, so it follows the user's choice
/// and the light and dark appearances. The menu panel, the settings window and the renderings all
/// read it, and the native controls get it as their tint.
enum AuriculaAccent {
    static var color: Color { Color(nsColor: .controlAccentColor) }

    /// The tint of an on switch and of a few controls where the state itself has to be read.
    /// A Mac whose accent is graphite draws an on switch and an off switch in two greys that
    /// measured 1.10:1 apart: the state then lives in the position of the knob alone. The switch
    /// takes the same pair as the other controls whose state carries meaning, #0062CC in light and
    /// #5EACFF in dark: on the card, #F7F7F7 and #2A2929, the on track then holds 5,42:1 and 6,09:1
    /// instead of the 3,75:1 of the system blue, and the small button beside it is drawn in the same
    /// blue instead of a second, darker one.
    static var switchOn: Color { hintButton }

    /// The fill of the limiter's level bar. It sits on the same grey track as the five listening
    /// times, where the system accent colour cannot be relied on: it belongs to the user and can be
    /// any hue. With the default blue it measured 2,83:1 on the dark track, under the 3:1 that an
    /// element carrying meaning needs. These are the two blues of `hintButton`, measured on that
    /// track at 4,35:1 in the light appearance and 4,78:1 in the dark one.
    static var levelFill: Color { hintButton }

    /// The two buttons that sit on a tinted card, where the system accent colour measured
    /// 3.5:1 in light and 3.0:1 in dark, under the 4.5:1 that text this size needs. These two blues
    /// are computed to reach 5.0:1 on the same card. Two cards use them, the help card and the
    /// quick level test sheet: the panel keeps the system accent colour everywhere else.
    static var hintButton: Color {
        Color(nsColor: NSColor(name: "auricula.hintButton") { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return dark
                ? NSColor(srgbRed: 0x5E / 255.0, green: 0xAC / 255.0, blue: 0xFF / 255.0, alpha: 1)
                : NSColor(srgbRed: 0x00 / 255.0, green: 0x62 / 255.0, blue: 0xCC / 255.0, alpha: 1)
        })
    }
}

/// A small button whose label stays readable when the control is disabled. The standard style
/// measured 1.85:1 in light and 2.22:1 in dark on the card of the Permissions pane, under the
/// 4.5:1 that text this size needs, while the same button read 12.7:1 in the Outputs pane.
struct AuriculaSmallButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    /// A grey that still holds 4,5:1 on the capsule when the button cannot be used, and stays
    /// below the blue of the usable label: the system's own dimming took the label to 1,82:1, which
    /// reads as a disabled control on a row that is only waiting for a permission. On the real
    /// capsule of the card, (231, 231, 231), it measures 4,56:1 against the 4,69:1 of the usable
    /// label. The window is 0,19 wide, and that is the point: a disabled label has to stay readable
    /// and must not look stronger than the one a person can press, which the system's own grey did.
    private var disabledLabel: Color {
        colorScheme == .dark ? Color(red: 0xA1 / 255, green: 0xA1 / 255, blue: 0xA6 / 255)
                             : Color(red: 0x67 / 255, green: 0x67 / 255, blue: 0x6A / 255)
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? AuriculaAccent.hintButton : disabledLabel)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : 0.08))
            )
            // A control needs its edge at 3:1: a fill of 8 % is 1,16:1 on the card, so the boundary
            // is drawn in the label's own blue (5,31:1 in the light appearance, 5,99:1 when the
            // button cannot be used).
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isEnabled ? AuriculaAccent.hintButton : disabledLabel, lineWidth: 1)
            )
            .contentShape(Rectangle())
    }
}
