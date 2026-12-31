// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// The switch of Auricula.
///
/// The system switch draws its "on" track in the accent colour, which the window state can flatten to
/// a grey: #D5D5D5 against #DFDFDF measured 1,10:1, and read as a knob position rather than a
/// state. Its three states also lean on the knob alone. This one draws the three states with
/// colours the app measures, and a render probe (`--render-switches`) shows them side by side so the
/// numbers can be checked again.
struct AuriculaSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    /// Set for a switch whose column is named once, above it: nothing is drawn beside the track,
    /// and VoiceOver reads this instead. `labelsHidden()` does not reach a custom toggle style.
    var spokenLabel: String?

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            if spokenLabel == nil {
                // A title and its explanation reach a custom style as two views: the stack puts one
                // under the other, as the system switch does; the row alone sets them side by side.
                VStack(alignment: .leading, spacing: 2) { configuration.label }
                Spacer(minLength: 8)
            }
            // A button, not a tap on a shape: a button takes the focus, Space toggles it, and
            // VoiceOver announces it as an actionable control with its value.
            Button {
                configuration.isOn.toggle()
            } label: {
                // An empty label holds the hit area and the focus, and the track is drawn over the
                // button: a disabled control has its label dimmed to half, which took the outline of
                // the unavailable state from #B8B8BD to #D7D7DA, 1,28:1 on the card, where nothing
                // is left to see. Drawn here, the colour lands as it was measured.
                Color.clear
                    .frame(width: AuriculaSwitch.width, height: AuriculaSwitch.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay {
                track(isOn: configuration.isOn)
                    .frame(width: AuriculaSwitch.width, height: AuriculaSwitch.height)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(knob)
                            .overlay(Circle().strokeBorder(Color.black.opacity(isEnabled ? 0.08 : 0),
                                                           lineWidth: 0.5))
                            .frame(width: 18, height: 18)
                            .padding(2)
                            .opacity(isEnabled ? 1 : 0.6)
                    }
                    .allowsHitTesting(false)
            }
            .accessibilityLabel(spokenLabel ?? Loc.t("On"))
            .accessibilityValue(configuration.isOn ? Loc.t("On") : Loc.t("Off"))
            .accessibilityAddTraits(.isButton)
        }
    }

    /// The knob of the switch. On a track that can be used it is white, over a blue or a grey that
    /// carries the state. On a track that cannot be used the track is hollow, and a white knob in it
    /// would be invisible: it takes the grey of the outline, so the unavailable switch reads as one
    /// drawn shape, and the knob is still dimmed to 60 % so the state stays secondary.
    private var knob: Color {
        isEnabled ? .white : AuriculaSwitch.outline(dark: colorScheme == .dark)
    }

    @ViewBuilder private func track(isOn: Bool) -> some View {
        if isEnabled {
            RoundedRectangle(cornerRadius: 11)
                .fill(AuriculaSwitch.fill(isOn: isOn, dark: colorScheme == .dark))
        } else {
            // The unavailable state is a shape, not a colour: three fills on a light card cannot all
            // be 3:1 apart, and the pair that has to hold that is on against off. The outline frees
            // the off tint and gives the unavailable state a cue that is not colour at all.
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(AuriculaSwitch.outline(dark: colorScheme == .dark), lineWidth: 1)
        }
    }
}

/// The colours of the three states of a switch, and what they measure on the card behind them.
/// The card is the one of the Settings panes, #F7F7F7 in the light appearance and #2A2929 in the
/// dark one, both sampled on a real capture: an off-screen render leaves white, and a contrast
/// measured on that white is not the one a person sees. The probe below paints the card itself, so
/// the numbers can be read on it.
///
/// | state       | light     | dark      | on the card | against the other state |
/// |-------------|-----------|-----------|-------------|-------------------------|
/// | on          | #0062CC   | #5EACFF   | 5,42 / 6,09 | 4,35 / 4,41 with off    |
/// | off         | #DFDFDF   | #3F3F42   | 1,24 / 1,38 | 4,35 / 4,41 with on     |
/// | unavailable | outline #B8B8BD | outline #6C6C70 | 1,84 / 2,77 | read from the shape |
///
/// Numbers measured on real screen captures of the General pane, not on the code. The pair that
/// matters is on against off, the two states a person confuses, and it holds 4,35:1 in the light
/// appearance and 4,41:1 in the dark one. The unavailable state is a hollow track, an outline and a
/// knob that takes the same grey at 60 % (1,42:1 on the light card, 1,84:1 on the dark one): it is
/// read from a shape, not from a third tint, so the two tints that carry a state are free to hold
/// 3:1. Against the card, an empty track is discreet on purpose, as the slider's own empty track is.
enum AuriculaSwitch {
    /// The switch as drawn, and the whole click target of its button: the clear label behind the
    /// track takes clicks on exactly this frame, 38 by 22 points, in every place the switch is used
    /// (the tiles included, where the control size no longer shrinks it under 20 points).
    static let width: CGFloat = 38
    static let height: CGFloat = 22

    /// The fill of a switch that can be used: the accent blue when on, and the empty-track grey when
    /// off, chosen so that the two are 3:1 apart in both appearances (the state one confuses is on
    /// against off).
    static func fill(isOn: Bool, dark: Bool) -> Color {
        if isOn { return AuriculaAccent.switchOn }
        return dark ? Color(red: 0x3F / 255, green: 0x3F / 255, blue: 0x42 / 255)
                    : Color(red: 0xDF / 255, green: 0xDF / 255, blue: 0xDF / 255)
    }

    /// The outline of a switch that cannot be used: no fill, so its state is read from the shape. It
    /// measures 1,84:1 on the light card and 2,77:1 on the dark one, above the empty track of the
    /// usable switch (1,24 and 1,38) and far from the frame refused at 4,62:1.
    static func outline(dark: Bool) -> Color {
        dark ? Color(red: 0x6C / 255, green: 0x6C / 255, blue: 0x70 / 255)
             : Color(red: 0xB8 / 255, green: 0xB8 / 255, blue: 0xBD / 255)
    }
}

extension ToggleStyle where Self == AuriculaSwitchStyle {
    /// `Toggle(...).toggleStyle(.auricula)`: the switch drawn here, in all three states.
    static var auricula: AuriculaSwitchStyle { AuriculaSwitchStyle() }

    /// The same switch with nothing beside it, for a row under a column title.
    static func auricula(spokenLabel: String) -> AuriculaSwitchStyle {
        AuriculaSwitchStyle(spokenLabel: spokenLabel)
    }
}
