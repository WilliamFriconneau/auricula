// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import CoreText
import SwiftUI
import AuriculaCore

/// Font: Geist (SIL Open Font License 1.1, files and licence in `Resources/Fonts`), registered
/// for this process the first time a font is requested. Falls back to the system font.
enum Fonts {
    private static let registered: Bool = {
        var urls = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        if urls.isEmpty { urls = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] }
        let geist = urls.filter { $0.lastPathComponent.hasPrefix("Geist-") }
        var ok = !geist.isEmpty
        for url in geist {
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                // Already registered counts as success; anything else falls back to the system font.
                let code = error.map { CFErrorGetCode($0.takeRetainedValue()) } ?? 0
                if code != 105 { ok = false }
            }
        }
        return ok && NSFont(name: "Geist-Regular", size: 12) != nil
    }()

    static var isGeist: Bool { registered }

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard registered else { return .system(size: size, weight: weight) }
        let face: String
        switch weight {
        case .semibold, .bold, .heavy, .black: face = "Geist-SemiBold"
        case .medium: face = "Geist-Medium"
        default: face = "Geist-Regular"
        }
        return .custom(face, size: size)
    }
}

/// Sizes shared by the quick settings and the Settings tabs: one card and row template.
enum Layout {
    static let cardPadding: CGFloat = 14
    static let cardSpacing: CGFloat = 12
    static let headerChip: CGFloat = 26
    static let rowChip: CGFloat = 22
    static let chipGap: CGFloat = 10
    static let menuWidth: CGFloat = 240
    static let rowHeight: CGFloat = 30
}

/// Colours of the dark (reference) and light themes. Light keeps the same structure with AA contrast.
struct Theme {
    let dark: Bool
    init(_ scheme: ColorScheme) { dark = scheme == .dark }

    private func hex(_ v: UInt32, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
              blue: Double(v & 0xFF) / 255, opacity: alpha)
    }

    var background: Color { dark ? hex(0x151515) : hex(0xF4F3F0) }
    var card: Color { dark ? hex(0x1F1F1F) : hex(0xFFFFFF) }
    var cardBorder: Color { dark ? hex(0x3A3A3A) : hex(0xD4D3CF) }
    var cardShadow: Color { dark ? .clear : Color.black.opacity(0.06) }
    var text: Color { dark ? hex(0xF3F2EF) : hex(0x1B1B1D) }
    var secondary: Color { dark ? hex(0xB3B4B9) : hex(0x5C5D64) }
    var divider: Color { dark ? Color.white.opacity(0.10) : Color.black.opacity(0.10) }
    /// Neutral pill / chip background.
    var fieldFill: Color { dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06) }
    /// Menus, steppers and secondary buttons: distinct from the card, with a border.
    var control: Color { dark ? hex(0x2A2A2A) : hex(0xF1F0EC) }
    var controlBorder: Color { dark ? hex(0x4A4A4A) : hex(0xBDBCB8) }
    /// "Off" switches, empty slider tracks and unticked boxes: fill plus a 1 pt outline.
    var offFill: Color { dark ? hex(0x2A2A2A) : hex(0xE4E3E0) }
    var offStroke: Color { dark ? hex(0x5A5B60) : hex(0x8E8F96) }
    /// Selected tab / segment.
    var selectedFill: Color { dark ? hex(0x2C2C2C) : hex(0xFFFFFF) }
    var selectedBorder: Color { dark ? hex(0x4A4A4A) : hex(0xD4D3CF) }

    var coralTop: Color { hex(0xFF968A) }
    var coralBottom: Color { hex(0xF2756A) }
    var coralGradient: LinearGradient { LinearGradient(colors: [coralTop, coralBottom], startPoint: .top, endPoint: .bottom) }
    /// Fill of an "on" switch, a ticked box and the filled part of a slider (3:1 on white in light mode).
    var onFill: AnyShapeStyle { dark ? AnyShapeStyle(coralGradient) : AnyShapeStyle(hex(0xE5604F)) }
    /// Text on a coral fill.
    var onCoral: Color { hex(0x2B1210) }
    /// Coral used as text or a thin line on the background (AA on both themes).
    var coralText: Color { dark ? hex(0xFF968A) : hex(0xB43A2E) }

    func risk(_ c: RiskCategory) -> Color {
        switch c {
        case .safe: return dark ? hex(0x6FD39A) : hex(0x17703F)
        case .loud: return dark ? hex(0xFFBA5C) : hex(0x8F5200)
        case .risky: return dark ? hex(0xFF8178) : hex(0xAE241B)
        }
    }

    /// Icon chip colours, one per concept. Dark enough for a white glyph at 3:1 or more.
    enum Chip { case coral, blue, green, violet, gray }
    func chip(_ c: Chip) -> Color {
        switch c {
        case .coral: return hex(0xD9503F)
        case .blue: return hex(0x2F6BD6)
        case .green: return hex(0x1F8A55)
        case .violet: return hex(0x6B4BD0)
        case .gray: return hex(0x62636B)
        }
    }
}

// MARK: - Building blocks

/// An output or device name. The project code "0xAF" is set in a monospaced face, so that the
/// zero cannot be mistaken for the letter O in the proportional font.
struct NameText: View {
    let name: String
    var size: CGFloat
    var weight: Font.Weight = .regular
    static let code = "0xAF"

    var body: some View {
        if name.contains(NameText.code) {
            Text(attributed)
        } else {
            Text(name).font(Fonts.font(size, weight))
        }
    }

    private var attributed: AttributedString {
        var out = AttributedString()
        let parts = name.components(separatedBy: NameText.code)
        for (i, part) in parts.enumerated() {
            var a = AttributedString(part)
            a.font = Fonts.font(size, weight)
            out += a
            if i < parts.count - 1 {
                var c = AttributedString(NameText.code)
                c.font = .system(size: size, weight: weight, design: .monospaced)
                out += c
            }
        }
        return out
    }
}

struct IconChip: View {
    @Environment(\.colorScheme) private var scheme
    let symbol: String
    let kind: Theme.Chip
    var size: CGFloat = Layout.rowChip
    /// Inactive tabs: about 60 % colour.
    var muted = false

    var body: some View {
        let c = Theme(scheme).chip(kind)
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(LinearGradient(colors: [c.opacity(0.9), c], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.48, weight: .semibold)).foregroundColor(.white))
            .saturation(muted ? 0.6 : 1)
            .accessibilityHidden(true)
    }
}

struct Card<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = Layout.cardPadding
    @ViewBuilder var content: () -> Content

    var body: some View {
        let t = Theme(scheme)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(t.cardBorder, lineWidth: 1))
            .shadow(color: t.cardShadow, radius: 2, y: 1)
    }
}

/// Header of a card or a row: chip, then the title (and an optional help button).
struct RowTitle: View {
    let symbol: String
    let kind: Theme.Chip
    let title: String
    var size: CGFloat = Layout.headerChip
    var help: String?
    var weight: Font.Weight = .semibold
    /// Narrow places (quick settings): allow a slight shrink instead of truncating.
    var shrinks = false
    /// Short state line under the title (for example why the row is unavailable).
    var subtitle: String?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: Layout.chipGap) {
            IconChip(symbol: symbol, kind: kind, size: size).opacity(enabled ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Fonts.font(13.5, weight)).lineLimit(1).minimumScaleFactor(shrinks ? 0.85 : 1)
                    .foregroundColor(enabled ? Theme(scheme).text : Theme(scheme).secondary)
                if let subtitle {
                    Text(subtitle).font(Fonts.font(11.5)).foregroundColor(Theme(scheme).secondary).lineLimit(1)
                }
            }
            if let help { HelpButton(text: help) }
        }
    }
}

struct Divider1: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { Rectangle().fill(Theme(scheme).divider).frame(height: 1) }
}

/// Small neutral (or coloured) pill.
struct Pill: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var symbol: String?
    var tint: Color?

    var body: some View {
        let t = Theme(scheme)
        let fg = tint ?? t.secondary
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold)) }
            Text(text).font(Fonts.font(11, .semibold)).lineLimit(1)
        }
        .foregroundColor(fg)
        .padding(.horizontal, 8).padding(.vertical, 2.5)
        .background(Capsule().fill(tint.map { $0.opacity(0.16) } ?? t.fieldFill))
        .fixedSize()
    }
}

/// Coral pill button (primary) or bordered pill (secondary).
struct PillButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    var primary = true
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        let t = Theme(scheme)
        configuration.label
            .font(Fonts.font(small ? 11.5 : 12.5, .medium))
            .foregroundColor(primary ? t.onCoral : t.text)
            .padding(.horizontal, small ? 12 : 15).padding(.vertical, small ? 4 : 6)
            .background(Capsule().fill(primary ? AnyShapeStyle(t.coralGradient) : AnyShapeStyle(t.control)))
            .overlay(Capsule().strokeBorder(primary ? Color.white.opacity(0.35) : t.controlBorder, lineWidth: 1))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

struct CoralToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let t = Theme(scheme)
        HStack(spacing: 8) {
            configuration.label
            Spacer(minLength: 8)
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().fill(configuration.isOn ? t.onFill : AnyShapeStyle(t.offFill))
                    .frame(width: 40, height: 24)
                    .overlay(Capsule().strokeBorder(configuration.isOn ? Color.clear : t.offStroke, lineWidth: 1))
                Circle().fill(Color.white).frame(width: 20, height: 20).padding(2)
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
            }
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Capsule())
            .onTapGesture { if enabled { configuration.isOn.toggle() } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(configuration.isOn ? "1" : "0")
    }
}

/// A real tick box (for "This is a headphone"), distinct from the function switches.
struct CheckboxStyle: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let t = Theme(scheme)
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(configuration.isOn ? t.onFill : AnyShapeStyle(t.offFill))
                .frame(width: 18, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(configuration.isOn ? Color.clear : t.offStroke, lineWidth: 1.5))
                .overlay(Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white).opacity(configuration.isOn ? 1 : 0))
            configuration.label
        }
        .opacity(enabled ? 1 : 0.4)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { configuration.isOn.toggle() } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(configuration.isOn ? "1" : "0")
    }
}

/// Slider with a coral fill, a 5 pt track outlined like the switches and a 22 pt thumb.
struct CoralSlider: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1

    private let thumb: CGFloat = 22

    var body: some View {
        let t = Theme(scheme)
        GeometryReader { geo in
            let w = geo.size.width
            let frac = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let x = max(0, min(w - thumb, (w - thumb) * frac))
            ZStack(alignment: .leading) {
                Capsule().fill(t.offFill).frame(height: 5)
                    .overlay(Capsule().stroke(t.offStroke, lineWidth: 1))
                Capsule().fill(t.onFill).frame(width: x + thumb / 2, height: 5)
                Circle().fill(Color.white).frame(width: thumb, height: thumb)
                    .overlay(Circle().stroke(t.dark ? Color.clear : t.offStroke, lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .offset(x: x)
            }
            .frame(height: thumb)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard enabled else { return }
                let f = min(max((g.location.x - thumb / 2) / (w - thumb), 0), 1)
                let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
                value = (raw / step).rounded() * step
            })
        }
        .frame(height: thumb)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityElement()
        .accessibilityValue(String(Int(value.rounded())))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

/// Two or three exclusive choices in one bordered capsule (not an action button).
struct SegmentedControl<T: Hashable>: View {
    @Environment(\.colorScheme) private var scheme
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        let t = Theme(scheme)
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let on = options[i].0 == selection
                Button { selection = options[i].0 } label: {
                    Text(options[i].1).font(Fonts.font(12.5, on ? .semibold : .medium)).lineLimit(1)
                        .foregroundColor(on ? t.text : t.secondary)
                        .padding(.horizontal, 16).padding(.vertical, 5)
                        .background(Capsule().fill(on ? t.selectedFill : Color.clear))
                        .overlay(Capsule().strokeBorder(on ? t.selectedBorder : Color.clear, lineWidth: 1))
                        .shadow(color: on ? t.cardShadow : .clear, radius: 1.5, y: 1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(2)
        .background(Capsule().fill(t.control))
        .overlay(Capsule().strokeBorder(t.controlBorder, lineWidth: 1))
        .fixedSize()
    }
}

/// Value menu with a fixed width, a distinct background and a border (replaces the system pop-up).
struct MenuPicker<T: Hashable>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    let options: [(T, String)]
    @Binding var selection: T
    var width: CGFloat = Layout.menuWidth

    var body: some View {
        let t = Theme(scheme)
        let current = options.first { $0.0 == selection }?.1 ?? ""
        // The visible control is drawn here; the real menu sits on top, invisible but clickable,
        // so the look does not depend on how the system renders a menu label.
        HStack(spacing: 6) {
            Text(current).font(Fonts.font(12.5)).foregroundColor(t.text).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundColor(t.secondary)
        }
        .padding(.horizontal, 10)
        .frame(width: width, height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(t.control))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(t.controlBorder, lineWidth: 1))
        .overlay(
            Menu {
                ForEach(options.indices, id: \.self) { i in
                    Button { selection = options[i].0 } label: {
                        if options[i].0 == selection { Label(options[i].1, systemImage: "checkmark") } else { Text(options[i].1) }
                    }
                }
            } label: {
                Color.clear.frame(width: width, height: 26).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .opacity(0.02)
            .accessibilityLabel(current)
        )
        .fixedSize()
        .opacity(enabled ? 1 : 0.5)
    }
}

/// Plus / minus buttons in one bordered control, with a distinct background.
struct StepperControl: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1

    var body: some View {
        let t = Theme(scheme)
        HStack(spacing: 0) {
            button("minus") { value = max(range.lowerBound, value - step) }
            Rectangle().fill(t.controlBorder).frame(width: 1, height: 16)
            button("plus") { value = min(range.upperBound, value + step) }
        }
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(t.control))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(t.controlBorder, lineWidth: 1))
        .fixedSize()
    }

    private func button(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 30, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct RiskBadge: View {
    @Environment(\.colorScheme) private var scheme
    let targetDB: Double

    var body: some View {
        let t = Theme(scheme)
        let c = LimiterDisplay.riskCategory(targetDB: targetDB)
        Text(RiskBadge.label(c))
            .font(Fonts.font(11, .semibold))
            .foregroundColor(t.risk(c))
            .padding(.horizontal, 8).padding(.vertical, 2.5)
            .background(Capsule().fill(t.risk(c).opacity(0.16)))
            .fixedSize()
    }

    static func label(_ c: RiskCategory) -> String {
        switch c {
        case .safe: return Loc.t("Moderate")
        case .loud: return Loc.t("High")
        case .risky: return Loc.t("Dangerous")
        }
    }
}

/// Small "?" button that opens a popover with the detail (keeps the screen to one line per item).
struct HelpButton: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    @State private var shown = false

    var body: some View {
        let t = Theme(scheme)
        Button { shown.toggle() } label: {
            Text(verbatim: "?").font(Fonts.font(11, .semibold)).foregroundColor(t.secondary)
                .frame(width: 18, height: 18)
                .background(Circle().fill(t.control))
                .overlay(Circle().stroke(t.controlBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(text)
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            Text(text)
                .font(Fonts.font(12))
                .foregroundColor(t.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 280, alignment: .leading)
                .padding(14)
        }
    }
}

extension View {
    /// Fills the view with the theme background.
    func themed() -> some View { modifier(ThemedBackground()) }
}

private struct ThemedBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .foregroundColor(Theme(scheme).text)
            .background(Theme(scheme).background)
    }
}
