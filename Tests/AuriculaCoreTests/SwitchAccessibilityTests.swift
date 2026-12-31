// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import AuriculaCore

/// The switch is drawn by the app because the system's "on" track can be flattened to a grey that
/// reads as a knob position (1,10:1 measured). Drawing it means owning what a switch gives for
/// free, so these checks keep the three things that make it a switch instead of a picture: it is
/// the only switch style in the app, it is activated by a control that takes the focus, and
/// VoiceOver reads it as an actionable control with its state.
final class SwitchAccessibilityTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func appSources() throws -> [URL] {
        let base = root.appendingPathComponent("Sources/AuriculaApp")
        guard let walk = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { return [] }
        return walk.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    func testTheSystemSwitchIsNotUsedAnywhere() throws {
        var offenders: [String] = []
        for file in try appSources() {
            let text = try String(contentsOf: file, encoding: .utf8)
            let name = file.path.replacingOccurrences(of: root.path + "/", with: "")
            for (index, line) in text.components(separatedBy: .newlines).enumerated()
            where line.contains(".toggleStyle(.switch)") {
                offenders.append("\(name):\(index + 1)")
            }
        }
        XCTAssertEqual(offenders, [], "the system switch is back, and its on state cannot be measured: \(offenders)")
    }

    func testTheDrawnSwitchKeepsWhatASwitchGives() throws {
        let text = try String(contentsOf: root.appendingPathComponent("Sources/AuriculaApp/SwitchStyle.swift"),
                              encoding: .utf8)
        // Activated by a button: it takes the focus, and Space toggles it.
        XCTAssertTrue(text.contains("Button {"), "the track is not inside a Button, so the keyboard cannot toggle it")
        XCTAssertTrue(text.contains("configuration.isOn.toggle()"), "the control never changes the value")
        // Read by VoiceOver: a name, a value, and the trait of an actionable control.
        XCTAssertTrue(text.contains(".accessibilityLabel("), "VoiceOver has no name for the switch")
        XCTAssertTrue(text.contains(".accessibilityValue(configuration.isOn"), "VoiceOver cannot tell on from off")
        XCTAssertTrue(text.contains(".accessibilityAddTraits(.isButton)"), "the switch is not announced as actionable")
    }

    /// A toggle with a title and an explanation hands both to the style, which has to stack them.
    func testATwoPartLabelIsStacked() throws {
        let text = try String(contentsOf: root.appendingPathComponent("Sources/AuriculaApp/SwitchStyle.swift"),
                              encoding: .utf8)
        XCTAssertTrue(text.contains("VStack(alignment: .leading, spacing: 2) { configuration.label }"),
                      "the title and its explanation are set side by side again")
    }

    /// The click target is the clear label of the button, drawn at the same size as the track: at
    /// least 20 points high, including the switches of the Outputs tiles (the small control size no
    /// longer decides their size). The drawing itself does not move: 38 by 22 points, as measured.
    func testTheClickTargetIsAtLeastTwentyPoints() throws {
        let text = try String(contentsOf: root.appendingPathComponent("Sources/AuriculaApp/SwitchStyle.swift"),
                              encoding: .utf8)
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        func constant(_ name: String) throws -> Double {
            let prefix = "static let \(name): CGFloat ="
            let line = try XCTUnwrap(lines.first { $0.hasPrefix(prefix) }, "no constant \(name)")
            return try XCTUnwrap(Double(line.split(separator: "=").last!.trimmingCharacters(in: .whitespaces)))
        }
        let width = try constant("width"), height = try constant("height")
        XCTAssertGreaterThanOrEqual(width, 20, "the switch is narrower than 20 points")
        XCTAssertGreaterThanOrEqual(height, 20, "the switch is shorter than 20 points")
        XCTAssertEqual(width, 38, "the drawn width moved")
        XCTAssertEqual(height, 22, "the drawn height moved")
        let frame = ".frame(width: AuriculaSwitch.width, height: AuriculaSwitch.height)"
        XCTAssertEqual(text.components(separatedBy: frame).count - 1, 2,
                       "the button label and the track must share the same frame")
        XCTAssertTrue(text.contains("Color.clear\n                    .frame(width: AuriculaSwitch.width, height: AuriculaSwitch.height)"),
                      "the clickable label does not take the whole switch frame")
    }

    /// A design decision: the unavailable state is drawn as a shape, because three
    /// fills cannot be 3:1 apart on a light card and the pair that has to hold that is on against
    /// off. These two checks keep the shape from slipping back into a third tint.
    func testTheUnavailableStateIsAShapeAndNotAThirdTint() throws {
        let text = try String(contentsOf: root.appendingPathComponent("Sources/AuriculaApp/SwitchStyle.swift"),
                              encoding: .utf8)
        XCTAssertTrue(text.contains("strokeBorder(AuriculaSwitch.outline"),
                      "the unavailable switch is filled again, so its state rests on a third tint")
        XCTAssertTrue(text.contains("isEnabled ? .white : AuriculaSwitch.outline"),
                      "the knob of the unavailable switch is white again, and vanishes in a hollow track")
    }
}
