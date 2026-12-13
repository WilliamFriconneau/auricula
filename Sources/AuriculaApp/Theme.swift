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
    var cardBorder: Color { dark ? Color.white.opacity(0.07) : Color.black.opacity(0.08) }
    var text: Color { dark ? hex(0xF3F2EF) : hex(0x1B1B1D) }
    var secondary: Color { dark ? hex(0xB3B4B9) : hex(0x5C5D64) }
    var divider: Color { dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08) }
    var fieldFill: Color { dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05) }
    var track: Color { dark ? Color.white.opacity(0.16) : Color.black.opacity(0.16) }

    var coralTop: Color { hex(0xFF968A) }
    var coralBottom: Color { hex(0xF2756A) }
    var coralGradient: LinearGradient { LinearGradient(colors: [coralTop, coralBottom], startPoint: .top, endPoint: .bottom) }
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

    /// Icon chip colours, one per card kind.
    enum Chip { case coral, blue, green, violet, amber, gray }
    func chip(_ c: Chip) -> Color {
        switch c {
        case .coral: return hex(0xE8685C)
        case .blue: return hex(0x3E7BE0)
        case .green: return hex(0x2E9962)
        case .violet: return hex(0x7A5CE0)
        case .amber: return hex(0xC77D14)
        case .gray: return hex(0x6C6D75)
        }
    }
}

// MARK: - Building blocks

struct IconChip: View {
    @Environment(\.colorScheme) private var scheme
    let symbol: String
    let kind: Theme.Chip
    var size: CGFloat = 28

    var body: some View {
        let c = Theme(scheme).chip(kind)
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(LinearGradient(colors: [c.opacity(0.85), c], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.48, weight: .semibold)).foregroundColor(.white))
    }
}

struct Card<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 14
    @ViewBuilder var content: () -> Content

    var body: some View {
        let t = Theme(scheme)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(t.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(t.cardBorder, lineWidth: 1))
    }
}

/// Coral pill button (primary) or dark/light bordered pill (secondary).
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
            .padding(.horizontal, small ? 11 : 15).padding(.vertical, small ? 4 : 6)
            .background(
                Capsule().fill(primary ? AnyShapeStyle(t.coralGradient) : AnyShapeStyle(t.fieldFill))
            )
            .overlay(primary
                ? AnyView(Capsule().strokeBorder(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0)],
                                                                startPoint: .top, endPoint: .bottom), lineWidth: 1))
                : AnyView(Capsule().strokeBorder(t.divider, lineWidth: 1)))
            .shadow(color: primary ? t.coralBottom.opacity(scheme == .dark ? 0.35 : 0.25) : .clear, radius: 5, y: 2)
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
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(t.coralGradient) : AnyShapeStyle(t.track))
                    .frame(width: 38, height: 22)
                Circle().fill(Color.white).frame(width: 18, height: 18).padding(2)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            }
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Capsule())
            .onTapGesture { if enabled { configuration.isOn.toggle() } }
        }
    }
}

/// Slim slider with a coral fill.
struct CoralSlider: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1

    var body: some View {
        let t = Theme(scheme)
        GeometryReader { geo in
            let w = geo.size.width
            let frac = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(t.track).frame(height: 4)
                Capsule().fill(t.coralGradient).frame(width: max(4, w * frac), height: 4)
                Circle().fill(Color.white).frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
                    .offset(x: max(0, min(w - 14, w * frac - 7)))
            }
            .frame(height: 16)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard enabled else { return }
                let f = min(max(g.location.x / w, 0), 1)
                let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
                value = (raw / step).rounded() * step
            })
        }
        .frame(height: 16)
        .opacity(enabled ? 1 : 0.4)
    }
}

struct RiskBadge: View {
    @Environment(\.colorScheme) private var scheme
    let targetDB: Double

    var body: some View {
        let t = Theme(scheme)
        let c = LimiterDisplay.riskCategory(targetDB: targetDB)
        Text(label(c))
            .font(Fonts.font(11, .semibold))
            .foregroundColor(t.risk(c))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Capsule().fill(t.risk(c).opacity(0.16)))
            .fixedSize()
    }

    private func label(_ c: RiskCategory) -> String {
        switch c {
        case .safe: return Loc.t("Safe")
        case .loud: return Loc.t("Loud")
        case .risky: return Loc.t("Risky")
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
                .background(Circle().fill(t.fieldFill))
                .overlay(Circle().stroke(t.divider, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(text)
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            Text(text)
                .font(Fonts.font(12))
                .foregroundColor(t.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 260, alignment: .leading)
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
