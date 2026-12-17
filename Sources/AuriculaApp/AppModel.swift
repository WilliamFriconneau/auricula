// SPDX-License-Identifier: GPL-3.0-or-later
import CoreAudio
import Foundation
import SwiftUI
import AuriculaCore

public enum AuriculaInfo {
    public static let version = "0.1.3"
}

@MainActor
public final class AppModel: ObservableObject {
    @Published var store: SettingsStore {
        didSet { if live { persist(); applySettings() } }
    }
    @Published var output: AudioDevice?
    @Published var input: AudioDevice?
    @Published var micMessage: String?
    @Published var limiterMode: LimiterMode = .off
    @Published var estimatedLevel: Double?
    /// A headset microphone is present: the "Block headset microphone" switch can matter.
    @Published var headsetMicPresent = false
    let headphones = HeadphoneController()

    private let live: Bool
    private let defaults: UserDefaults
    private static let storeKey = "settings.v2"
    private static let legacyStoreKey = "settings.v1"
    private let micGuard = MicGuard()
    private let limiter = LimiterController()
    private var listeners: [CA.Listener] = []

    /// `safeMode`: list devices, but never change the input, the volume or start a tap.
    public init(live: Bool, safeMode: Bool = false, defaults: UserDefaults = .standard) {
        self.live = live && !safeMode
        self.defaults = defaults
        // Current preferences, or the ones from before 0.1.2 (migrated once, then saved in the new key).
        if let data = defaults.data(forKey: AppModel.storeKey) {
            store = SettingsStore.decoded(from: data)
        } else if let old = defaults.data(forKey: AppModel.legacyStoreKey) {
            store = SettingsStore.decoded(from: old)
            if let data = try? store.encoded() { defaults.set(data, forKey: AppModel.storeKey) }
        } else {
            store = SettingsStore()
        }
        guard live else { return }
        if self.live { MainThreadWatchdog.shared.start() }
        refreshDevices()
        let h: () -> Void = { [weak self] in self?.refreshDevices() }
        listeners = [
            CA.Listener(CA.system, CA.address(kAudioHardwarePropertyDefaultOutputDevice), h),
            CA.Listener(CA.system, CA.address(kAudioHardwarePropertyDefaultInputDevice), h),
            CA.Listener(CA.system, CA.address(kAudioHardwarePropertyDevices), h),
        ].compactMap { $0 }
        guard self.live else { micMessage = Loc.t("Safe mode: nothing is changed."); return }
        micGuard.settings = { [weak self] in self?.store ?? SettingsStore() }
        micGuard.onAction = { [weak self] msg in self?.micMessage = msg }
        micGuard.start()
        limiter.onChange = { [weak self] mode, level in
            // Publish only real changes: the 4 Hz refresh must not re-layout the menu for nothing.
            if self?.limiterMode != mode { self?.limiterMode = mode }
            if self?.estimatedLevel != level { self?.estimatedLevel = level }
        }
        applySettings()
        // Automatically detect connected earbuds (read-only).
        headphones.autoDetect()
    }

    /// Fixed demonstration data, used to render the views. No system access.
    /// Earbuds scenario: the active output is the 0xAF project earbuds, marked as a headphone.
    public static func demo() -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo") ?? .standard)
        let day: TimeInterval = 86_400
        let now = Date()
        var st = SettingsStore()
        let buds = DeviceKey(rawValue: "demo:earbuds")
        st.noteSeen(key: buds, name: Loc.t("AirReps (0xAF project)"), kind: .bluetooth, now: now)
        st.setHeadphone(buds, true)
        st.setTarget(buds, 80)
        let speakers = DeviceKey(rawValue: "demo:speakers")
        st.noteSeen(key: speakers, name: Loc.t("MacBook Pro Speakers"), kind: .builtIn, now: now.addingTimeInterval(-day))
        let wireless = DeviceKey(rawValue: "demo:bluetooth")
        st.noteSeen(key: wireless, name: Loc.t("Bluetooth speaker"), kind: .bluetooth, now: now.addingTimeInterval(-3 * day))
        st.decline(wireless)
        m.store = st
        m.output = AudioDevice(id: 1, uid: "demo-earbuds", name: Loc.t("AirReps (0xAF project)"),
                               transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                               demoKey: buds)
        m.input = AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                              transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)
        m.limiterMode = .signalLimiter
        m.estimatedLevel = 78
        m.micMessage = nil
        m.headsetMicPresent = true
        return m
    }

    /// Speakers scenario: built-in speakers are active, and a Bluetooth output is known but not marked.
    public static func demoSpeakers() -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo.speakers") ?? .standard)
        let day: TimeInterval = 86_400
        let now = Date()
        var st = SettingsStore()
        let speakers = DeviceKey(rawValue: "demo:speakers")
        st.noteSeen(key: speakers, name: Loc.t("MacBook Pro Speakers"), kind: .builtIn, now: now)
        let wireless = DeviceKey(rawValue: "demo:bluetooth")
        st.noteSeen(key: wireless, name: Loc.t("Bluetooth speaker"), kind: .bluetooth, now: now.addingTimeInterval(-2 * day))
        st.decline(wireless)
        m.store = st
        m.output = AudioDevice(id: 1, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                               transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false,
                               demoKey: speakers)
        m.input = AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                              transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)
        m.limiterMode = .off
        return m
    }

    /// New-output scenario: the current output is a Bluetooth speaker the app has just seen, not marked
    /// as a headphone yet (the question is asked); the earbuds and the speakers are already known.
    public static func demoNewOutput() -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo.new") ?? .standard)
        let day: TimeInterval = 86_400
        let now = Date()
        var st = SettingsStore()
        let buds = DeviceKey(rawValue: "demo:earbuds")
        st.noteSeen(key: buds, name: Loc.t("AirReps (0xAF project)"), kind: .bluetooth, now: now.addingTimeInterval(-2 * day))
        st.setHeadphone(buds, true)
        st.setTarget(buds, 80)
        let speakers = DeviceKey(rawValue: "demo:speakers")
        st.noteSeen(key: speakers, name: Loc.t("MacBook Pro Speakers"), kind: .builtIn, now: now.addingTimeInterval(-day))
        let wireless = DeviceKey(rawValue: "demo:bluetooth")
        st.noteSeen(key: wireless, name: Loc.t("Bluetooth speaker"), kind: .bluetooth, now: now)
        m.store = st
        m.output = AudioDevice(id: 1, uid: "demo-bluetooth", name: Loc.t("Bluetooth speaker"),
                               transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                               demoKey: wireless)
        m.input = AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                              transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)
        m.limiterMode = .off
        return m
    }

    /// Demo model for a scenario (earbuds, speakers, newoutput).
    public static func demo(scenario: String) -> AppModel {
        switch scenario {
        case "speakers": return demoSpeakers()
        case "newoutput": return demoNewOutput()
        default: return demoEarbuds()
        }
    }

    /// Demo with a 0xAF earbuds detected (menus active).
    public static func demoEarbuds() -> AppModel {
        let m = demo()
        // Build a valid CHECK_DEVICE payload for project 0xAF.
        // flags1 = newProtocol | battery | gameMode | fiveTaps | wind = 0xBF.
        let checkPayload: [UInt8] = [0x09, 0xAF, 0xBF, 0x00, 0x00, 0x15, 0x01, 0x00, 0x00, 80, 75, 90, 5]
        guard let check = CheckDeviceInfo(payload: checkPayload) else { return m }
        // Build a valid settings payload (0x0A).
        var settingsRaw = [UInt8](repeating: 0xFF, count: 38)
        settingsRaw[0] = 0x0A
        settingsRaw[1] = 1   // ear detection: on
        settingsRaw[3] = 0   // popup: show
        settingsRaw[4] = 1   // double tap L: play/pause
        settingsRaw[5] = 1   // double tap R: play/pause
        settingsRaw[6] = 1   // long press L: ANC ↔ Trans
        settingsRaw[7] = 1   // long press R: ANC ↔ Trans
        settingsRaw[8] = 1   // ANC scene: traffic
        settingsRaw[9] = 2   // ANC mode: on
        settingsRaw[10] = 0x30 // EQ: 3 presets, preset 0
        settingsRaw[11] = 0  // game mode: off
        settingsRaw[14] = 1  // five tap L: toggle game
        settingsRaw[15] = 1  // five tap R: toggle game
        settingsRaw[16] = 1  // wind noise: on
        settingsRaw[20] = 2  // head tracking: head-tracked
        settingsRaw[36] = 1  // multipoint: on
        guard let settings = YFYSettingsSnapshot(payload: settingsRaw) else { return m }
        let state = RaceDeviceState(checkDevice: check, settings: settings,
                                    firmwareVersion: "1.0.0", name: Loc.t("AirReps (0xAF project)"), readOnlyReason: nil)
        m.headphones.race = state
        m.headphones.raceReadOnly = false
        m.headphones.deviceName = Loc.t("AirReps (0xAF project)")
        m.headphones.status = Loc.t("Connected.")
        return m
    }

    var outputKey: DeviceKey? { output?.key }
    var activeKnown: KnownOutput? { outputKey.flatMap { store.output($0) } }
    var outputTransport: OutputTransport { output.map { OutputTransport(rawValue: $0.transport) } ?? .unknown }

    /// What the quick settings show for the active output.
    var activeState: OutputState { store.state(for: outputKey) }

    func canForget(_ key: DeviceKey) -> Bool { store.canForget(key, current: outputKey) }

    func refreshDevices() {
        let all = CA.devices()
        output = CA.defaultDevice(input: false).flatMap { id in all.first { $0.id == id } }
        input = CA.defaultDevice(input: true).flatMap { id in all.first { $0.id == id } }
        var updated = store
        let now = Date()
        for d in all where d.hasOutput {
            updated.noteSeen(key: d.key, name: d.name, kind: OutputTransport(rawValue: d.transport), now: now)
        }
        if updated != store { store = updated }
        let headset = MicPolicy.headsetMicPresent(all.filter(\.hasInput).map(\.inputInfo))
        if headset != headsetMicPresent { headsetMicPresent = headset }
        if live { applySettings() }
    }

    private func applySettings() {
        limiter.update(device: output, plan: store.plan(for: outputKey))
        micGuard.evaluate()
    }

    func setHeadphone(_ key: DeviceKey, _ value: Bool) { store.setHeadphone(key, value) }
    func setLimiter(_ key: DeviceKey, _ value: Bool) { store.setLimiter(key, value) }
    func setTarget(_ key: DeviceKey, _ value: Double) { store.setTarget(key, value) }
    func forget(_ key: DeviceKey) { store.forget(key) }
    func answer(_ key: DeviceKey, isHeadphone: Bool) { store.answer(key, isHeadphone: isHeadphone) }

    func binding<T>(_ field: WritableKeyPath<AudioSettings, T>) -> Binding<T> {
        Binding(get: { [unowned self] in store.global[keyPath: field] },
                set: { [unowned self] in store.global[keyPath: field] = $0 })
    }

    private func persist() {
        if let data = try? store.encoded() { defaults.set(data, forKey: AppModel.storeKey) }
    }
}
