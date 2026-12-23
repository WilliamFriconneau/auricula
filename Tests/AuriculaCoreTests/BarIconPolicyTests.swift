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

    func testSilent() {
        XCTAssertEqual(icon("Screen", .display, muted: true), "speaker.slash.fill")
        XCTAssertEqual(icon("AirPods", .bluetooth, volume: 0), "speaker.slash.fill")
        XCTAssertEqual(icon("External Headphones", .builtIn, muted: true), "speaker.slash.fill")
    }
}
