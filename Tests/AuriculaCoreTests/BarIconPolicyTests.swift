// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class BarIconPolicyTests: XCTestCase {
    private func icon(_ name: String, _ transport: OutputTransport, headphone: Bool = false,
                      volume: Double? = 0.5, muted: Bool = false) -> String {
        BarIconPolicy.symbol(name: name, transport: transport, isHeadphone: headphone,
                             volume: volume, muted: muted)
    }

    func testSpeakersFollowTheVolume() {
        XCTAssertEqual(icon("MacBook Pro Speakers", .builtIn, volume: 0.2), "speaker.wave.1.fill")
        XCTAssertEqual(icon("MacBook Pro Speakers", .builtIn, volume: 0.5), "speaker.wave.2.fill")
        XCTAssertEqual(icon("MacBook Pro Speakers", .builtIn, volume: 0.9), "speaker.wave.3.fill")
    }

    func testHeadphones() {
        XCTAssertEqual(icon("External Headphones", .builtIn), "headphones")
        XCTAssertEqual(icon("USB Headset", .usb, headphone: true), "headphones")
        XCTAssertEqual(icon("Earbuds", .bluetooth, headphone: true), "headphones")
    }

    func testAirPods() {
        XCTAssertEqual(icon("AirPods", .bluetooth), "airpods")
        XCTAssertEqual(icon("AirPods Pro", .bluetooth, headphone: true), "airpodspro")
        XCTAssertEqual(icon("AirPods Max", .bluetoothLE), "airpodsmax")
    }

    func testBluetoothSpeaker() {
        XCTAssertEqual(icon("Living Room", .bluetooth), "hifispeaker.2.fill")
        XCTAssertEqual(icon("Living Room", .bluetooth, volume: nil), "hifispeaker.2.fill")
        // The list of outputs uses the same rule.
        XCTAssertEqual(BarIconPolicy.deviceSymbol(name: "Living Room", transport: .bluetooth, isHeadphone: false),
                       "hifispeaker.2.fill")
    }

    func testScreenWithUnreadableVolumeIsNotShownAsMuted() {
        XCTAssertEqual(icon("Screen", .display, volume: nil), "speaker.wave.2.fill")
        XCTAssertEqual(icon("Screen", .display, volume: 0.9), "speaker.wave.3.fill")
    }

    /// An output marked as a headphone shows a headphone in its tile, AirReps included, even
    /// when its name or its Bluetooth transport alone would draw a speaker.
    func testTileShowsAHeadphoneForAnOutputMarkedAsHeadphone() {
        XCTAssertEqual(BarIconPolicy.tileSymbol(name: "AirReps (0xAF project)", transport: .bluetooth,
                                                 isHeadphone: true, canBeHeadphone: true), "headphones")
        XCTAssertEqual(BarIconPolicy.tileSymbol(name: "USB headset", transport: .usb,
                                                 isHeadphone: true, canBeHeadphone: true), "headphones")
        XCTAssertEqual(BarIconPolicy.tileSymbol(name: "AirPods Pro", transport: .bluetooth,
                                                 isHeadphone: true, canBeHeadphone: true), "airpodspro")
    }

    /// A real speaker keeps its speaker: marking a headphone never turns a speaker into one.
    func testTileKeepsTheSpeakerOfARealSpeaker() {
        XCTAssertEqual(BarIconPolicy.tileSymbol(name: "Living Room", transport: .bluetooth,
                                                 isHeadphone: false, canBeHeadphone: true), "hifispeaker.2.fill")
        XCTAssertEqual(BarIconPolicy.tileSymbol(name: "USB DAC", transport: .usb,
                                                 isHeadphone: false, canBeHeadphone: true), "cable.connector")
        XCTAssertEqual(BarIconPolicy.tileSymbol(name: "Screen", transport: .display,
                                                 isHeadphone: false, canBeHeadphone: false), "display")
    }

    func testSilent() {
        XCTAssertEqual(icon("Screen", .display, muted: true), "speaker.slash.fill")
        XCTAssertEqual(icon("AirPods", .bluetooth, volume: 0), "speaker.slash.fill")
        XCTAssertEqual(icon("External Headphones", .builtIn, muted: true), "speaker.slash.fill")
    }

    private func speech(_ name: String, _ transport: OutputTransport, headphone: Bool = false,
                        volume: Double? = 0.5, muted: Bool = false) -> String {
        BarIconPolicy.speech(name: name, transport: transport, isHeadphone: headphone,
                             volume: volume, muted: muted).description
    }

    /// VoiceOver hears the same state the symbol draws: muted, the output by name, or the volume.
    func testSpeechNamesMutedFirst() {
        XCTAssertEqual(speech("AirPods Pro", .bluetooth, headphone: true, muted: true), "Auricula, muted")
        XCTAssertEqual(speech("External Headphones", .builtIn, volume: 0), "Auricula, muted")
        XCTAssertEqual(speech("", .unknown, volume: nil), "Auricula, volume not readable")
    }

    func testSpeechNamesTheOutputOfADeviceSymbol() {
        XCTAssertEqual(speech("AirPods Pro", .bluetooth, headphone: true),
                       "Auricula, output: AirPods Pro")
        XCTAssertEqual(speech("External Headphones", .builtIn), "Auricula, output: External Headphones")
        XCTAssertEqual(speech("Living Room", .bluetooth), "Auricula, output: Living Room")
    }

    func testSpeechGivesTheVolumeOrSaysItIsUnreadable() {
        XCTAssertEqual(speech("MacBook Pro Speakers", .builtIn, volume: 0.2), "Auricula, volume 20%")
        XCTAssertEqual(speech("MacBook Pro Speakers", .builtIn, volume: 0.55), "Auricula, volume 55%")
        XCTAssertEqual(speech("MacBook Pro Speakers", .builtIn, volume: 0.9), "Auricula, volume 90%")
        XCTAssertEqual(speech("MacBook Pro Speakers", .builtIn, volume: 1), "Auricula, volume 100%")
        // A screen that gives no volume is not a silent screen.
        XCTAssertEqual(speech("Screen", .display, volume: nil), "Auricula, volume not readable")
    }

    /// The spoken state is chosen from the same inputs as the symbol, so the two never disagree.
    func testSpeechAndSymbolTellTheSameState() {
        let volumes: [Double?] = [nil, 0, 0.004, 0.005, 0.2, 0.33, 0.55, 0.66, 0.9, 1]
        let outputs: [(String, OutputTransport, Bool)] = [
            ("AirPods Pro", .bluetooth, true), ("External Headphones", .builtIn, true),
            ("Living Room", .bluetooth, false), ("MacBook Pro Speakers", .builtIn, false),
            ("Screen", .display, false), ("", .unknown, false),
        ]
        for (name, transport, headphone) in outputs {
            for volume in volumes {
                for muted in [false, true] {
                    let symbol = icon(name, transport, headphone: headphone, volume: volume, muted: muted)
                    let said = speech(name, transport, headphone: headphone, volume: volume, muted: muted)
                    if symbol == "speaker.slash.fill" {
                        XCTAssertEqual(said, "Auricula, muted", "\(name) \(String(describing: volume)) muted=\(muted)")
                    } else if said == "Auricula, muted" {
                        XCTFail("\(name) \(String(describing: volume)) muted=\(muted): speech says muted, symbol is \(symbol)")
                    }
                }
            }
        }
    }
}

final class BarIconSlotSourceTests: XCTestCase {
    func testTheMenuBarImageSlotHasAFixedWidth() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/AuriculaApp/SoundPanel.swift"),
                                encoding: .utf8)
        XCTAssertTrue(source.contains("NSImage(size: NSSize(width: width, height: height)"),
                      "the menu bar image keeps its natural width, so the icon moves between symbols")
        XCTAssertTrue(source.contains("let width = CGFloat(BarIconPolicy.slotWidth)"))
        XCTAssertGreaterThanOrEqual(BarIconPolicy.slotWidth, 20,
                                    "the slot is narrower than the widest menu bar symbol")
    }
}
