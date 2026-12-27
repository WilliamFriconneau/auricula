// SPDX-License-Identifier: GPL-3.0-or-later
import CoreAudio
import AppKit
import Foundation
import SwiftUI
import AuriculaCore

public enum AuriculaInfo {
    public static let version = "0.2.13"
}

@MainActor
public final class AppModel: ObservableObject {
    @Published var store: SettingsStore {
        didSet {
            guard live else { return }
            // What another Mac wrote keeps its own dates.
            if applyingSync { persist(); applySettings(); return }
            var dated = store
            dated.stamp(since: oldValue)
            if dated != store { store = dated }
            persist()
            applySettings()
            syncSoon()
        }
    }
    @Published var output: AudioDevice?
    @Published var input: AudioDevice?
    @Published var micMessage: String?
    @Published var limiterMode: LimiterMode = .off
    @Published var equalizerFailed = false
    /// A headset microphone is present: the "Block headset microphone" switch can matter.
    @Published var headsetMicPresent = false
    // MARK: Sound panel state
    /// Every output device that can be picked in the panel.
    @Published var outputs: [AudioDevice] = []
    /// Every input device that can be picked in the panel.
    @Published var inputs: [AudioDevice] = []
    /// The volume the panel slider shows (0...1), nil when the active output has none.
    @Published var panelVolume: Double?
    @Published var panelMuted = false
    /// False for a screen that answers for its volume but not for mute (VCP 0x8D).
    @Published var ddcMuteSupported = true
    /// How the volume of the active display output is controlled (see DisplayVolumePolicy).
    @Published var route: DisplayVolumeRoute = .coreAudio
    /// Why the panel shows no working slider for the active output.
    @Published var volumeNote: String?
    /// The user's explicit input choice contradicts the headset-microphone blocker.
    @Published var micConflict = false
    /// The keyboard option was refused because the Accessibility permission is missing.
    @Published var keyboardDenied = false
    /// The keyboard volume keys now control the active display.
    @Published var keyboardActive = false
    /// A quick level test asked for from the panel: the Settings window shows its sheet.
    @Published var thresholdRequest: ThresholdTestRequest?
    /// The volume HUD snapshot last shown for a change made outside the panel (keys, scrolling
    /// the icon). Nil before the first such change.
    @Published var volumeHUD: VolumeHUDContent?
    // MARK: iCloud Drive (behaviour in AppModel+Sync.swift)
    @Published var syncStatus: SyncStatus = .waiting
    @Published var syncPending: [LooserChange] = []
    @Published var differentHeadphones: Set<DeviceKey> = []
    var applyingSync = false
    var syncTimer: Timer?
    var pendingSync: DispatchWorkItem?
    let syncQueue = DispatchQueue(label: "auricula.sync", qos: .utility)
    let headphones = HeadphoneController()
    /// Hardware keys for display volume (started only with the user's permission).
    let keyboard = KeyboardVolumeController()

    /// The level now, and nothing else: `nil` when no sound plays, and the meter then keeps an
    /// empty track. There is deliberately no way to hand it a made-up value, not even for a render:
    /// a number on that line reads as a measurement of the room, so an invented one has no place
    /// in a version that ships.
    func liveLevelDB() -> Double? { limiter.liveLevelDB() }
    var feedback = VolumeFeedback()
    var pendingFeedback: DispatchWorkItem?
    /// The panel that draws the HUD; created only in the live app, never for a render or a demo.
    var volumeHUDController: VolumeHUDController?
    /// Test hook: called whenever the HUD is shown, after its state is published.
    var volumeHUDObserver: ((VolumeHUDContent) -> Void)?
    /// DDC/CI controllers by output device UID (demo screens included).
    var ddcByOutput: [String: DDCVolumeControlling] = [:]
    /// The DDC maximum the active screen reported (raw DDC scale).
    var ddcMaximum: UInt16 = 100
    // Sound-panel plumbing (behaviour in AppModel+Sound.swift).
    var ddcWorkQueue = DispatchQueue(label: "auricula.ddc.work", qos: .utility)
    var volumeListeners: [CA.Listener] = []
    var displayCache: [String: DisplayProbe] = [:]
    var lastDDCWriteAt = Date.distantPast
    var pendingDDCWrites: [String: UInt16] = [:]
    /// Volume keys pressed while the screen is being asked for its volume.
    var keyStepsWaiting: (uid: String, steps: [(step: Double, shift: Bool)])?
    var lastKeyStepAt = Date.distantPast
    var boundVolumeDeviceID: AudioObjectID?

    let live: Bool
    let defaults: UserDefaults
    private static let storeKey = "settings.v2"
    private static let legacyStoreKey = "settings.v1"
    private let micGuard = MicGuard()
    private let limiter = LimiterController()
    /// Reads the Accessibility permission while the app runs: a box ticked or unticked in
    /// System Settings is noticed without a relaunch, and leaves a dated line in the log.
    private let permissionWatch = PermissionWatch()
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
        // Created in demo mode too so the HUD can be pictured; its panel is only built on show.
        volumeHUDController = VolumeHUDController()
        if !live, ProcessInfo.processInfo.arguments.contains("--demo") {
            // Demo captures scroll over the icon and expect the same HUD as the live app.
            watchIconScroll()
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
        // The volume keys go back to macOS when the app stops.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.releaseKeys() }
        }
        micGuard.settings = { [weak self] in self?.store ?? SettingsStore() }
        micGuard.onAction = { [weak self] msg in self?.micMessage = msg }
        micGuard.onConflict = { [weak self] in self?.micConflict = true }
        micGuard.onConflictClear = { [weak self] in self?.micConflict = false }
        micGuard.start()
        keyboard.onAction = { [weak self] action, shift in self?.applyMediaKey(action, shift: shift) }
        watchIconScroll()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.screensChanged() }
        }
        limiter.onChange = { [weak self] mode in
            // Publish only real changes: the 4 Hz refresh must not re-layout the menu for nothing.
            if self?.limiterMode != mode { self?.limiterMode = mode }
            let failed = self?.limiter.equalizerFailed ?? false
            if self?.equalizerFailed != failed { self?.equalizerFailed = failed }
        }
        applySettings()
        Updater.shared.start()
        // Automatically detect connected earbuds (read-only).
        headphones.autoDetect()
        syncKeyboardPermission()
        permissionWatch.start { [weak self] _ in self?.syncKeyboardPermission() }
        startSync()
        // At first launch, and once after the update that brought the sync.
        if !store.global.permissionsIntroShown || !syncChoice.answered {
            let welcome = !store.global.permissionsIntroShown
            // After launch: the window needs a running application.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.store.global.permissionsIntroShown = true
                PermissionsWindow.show(model: self, permissions: welcome)
            }
        }
    }

    /// Fixed demonstration data, used to render the views. No system access.
    /// Earbuds scenario: the active output is the 0xAF project earbuds, marked as a headphone.
    public static func demo() -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo") ?? .standard)
        let day: TimeInterval = 86_400
        let now = Date()
        var st = SettingsStore()
        st.global.appleSoundHintShown = true
        let buds = DeviceKey(rawValue: "demo:earbuds")
        st.noteSeen(key: buds, name: Loc.t("AirReps (0xAF project)"), kind: .bluetooth, now: now)
        st.setHeadphone(buds, true)
        let speakers = DeviceKey(rawValue: "demo:speakers")
        st.noteSeen(key: speakers, name: Loc.t("MacBook Pro Speakers"), kind: .builtIn, now: now.addingTimeInterval(-day))
        let wireless = DeviceKey(rawValue: "demo:bluetooth")
        st.noteSeen(key: wireless, name: Loc.t("Bluetooth speaker"), kind: .bluetooth, now: now.addingTimeInterval(-3 * day))
        st.decline(wireless)
        m.store = st
        let earbuds = AudioDevice(id: 1, uid: "demo-earbuds", name: Loc.t("AirReps (0xAF project)"),
                                   transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                                   demoKey: buds)
        let speakerDevice = AudioDevice(id: 3, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                                        transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false,
                                        demoKey: speakers)
        let wirelessDevice = AudioDevice(id: 4, uid: "demo-bluetooth", name: Loc.t("Bluetooth speaker"),
                                         transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                                         demoKey: wireless)
        m.outputs = [earbuds, speakerDevice, wirelessDevice]
        m.output = earbuds
        m.inputs = [AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                                 transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)]
        m.input = m.inputs.first
        m.route = .coreAudio
        m.panelVolume = 0.55
        m.limiterMode = .signalLimiter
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
        st.global.appleSoundHintShown = true
        let speakers = DeviceKey(rawValue: "demo:speakers")
        st.noteSeen(key: speakers, name: Loc.t("MacBook Pro Speakers"), kind: .builtIn, now: now)
        let wireless = DeviceKey(rawValue: "demo:bluetooth")
        st.noteSeen(key: wireless, name: Loc.t("Bluetooth speaker"), kind: .bluetooth, now: now.addingTimeInterval(-2 * day))
        st.decline(wireless)
        m.store = st
        let speakerDevice = AudioDevice(id: 1, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                                        transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false,
                                        demoKey: speakers)
        let wirelessDevice = AudioDevice(id: 4, uid: "demo-bluetooth", name: Loc.t("Bluetooth speaker"),
                                        transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                                        demoKey: wireless)
        m.outputs = [speakerDevice, wirelessDevice]
        m.output = speakerDevice
        m.inputs = [AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                                 transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)]
        m.input = m.inputs.first
        m.route = .coreAudio
        m.panelVolume = 0.7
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
        let speakers = DeviceKey(rawValue: "demo:speakers")
        st.noteSeen(key: speakers, name: Loc.t("MacBook Pro Speakers"), kind: .builtIn, now: now.addingTimeInterval(-day))
        let wireless = DeviceKey(rawValue: "demo:bluetooth")
        st.noteSeen(key: wireless, name: Loc.t("Bluetooth speaker"), kind: .bluetooth, now: now)
        m.store = st
        let wirelessDevice = AudioDevice(id: 1, uid: "demo-bluetooth", name: Loc.t("Bluetooth speaker"),
                                         transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                                         demoKey: wireless)
        let speakerDevice = AudioDevice(id: 3, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                                        transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false,
                                        demoKey: speakers)
        m.outputs = [wirelessDevice, speakerDevice]
        m.output = wirelessDevice
        m.inputs = [AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                                 transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)]
        m.input = m.inputs.first
        m.route = .coreAudio
        m.panelVolume = 0.4
        m.limiterMode = .off
        return m
    }

    /// A screen over HDMI, the volume controlled by DDC/CI (or, with `ddcResponds` false, a
    /// screen no hardware control answers).
    public static func demoDisplay(ddcResponds: Bool) -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo.display") ?? .standard)
        var st = SettingsStore()
        st.global.appleSoundHintShown = true
        m.store = st
        let screenName = Loc.t("HDMI screen")
        let speakers = AudioDevice(id: 1, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                                    transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false,
                                    demoKey: DeviceKey(rawValue: "demo:speakers"))
        let screen = AudioDevice(id: 3, uid: "demo-screen-hdmi", name: screenName,
                                 transport: kAudioDeviceTransportTypeHDMI, hasOutput: true, hasInput: false,
                                 demoKey: DeviceKey(rawValue: "demo:screen"))
        m.outputs = [speakers, screen]
        m.output = screen
        m.inputs = [AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                                transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)]
        m.input = m.inputs.first
        let ddc = DemoDDCVolume(current: ddcResponds ? 37 : 0, maximum: 100, responds: ddcResponds)
        m.ddcByOutput[screen.uid] = ddc
        m.ddcMaximum = 100
        if ddcResponds {
            m.route = .ddc
            m.panelVolume = 0.37
        } else {
            m.route = .notAdjustable
            m.panelVolume = nil
            m.volumeNote = Loc.t("This screen does not accept volume control. Use the screen’s buttons.")
        }
        return m
    }

    /// The user picked the headset microphone themselves while the blocker is on: the panel
    /// says it instead of undoing the choice.
    public static func demoMicConflict() -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo.conflict") ?? .standard)
        var st = SettingsStore()
        st.global.blockHeadsetMic = true
        st.global.explicitInputUID = "demo-headset-mic"
        st.global.appleSoundHintShown = true
        m.store = st
        let speakers = AudioDevice(id: 1, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                                   transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false)
        let headsetMic = AudioDevice(id: 4, uid: "demo-headset-mic", name: Loc.t("Headset microphone"),
                                     transport: kAudioDeviceTransportTypeBluetooth, hasOutput: false, hasInput: true)
        m.outputs = [speakers]
        m.output = speakers
        m.inputs = [AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                                transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true),
                    headsetMic]
        m.input = headsetMic
        m.route = .coreAudio
        m.panelVolume = 0.7
        m.micConflict = true
        m.headsetMicPresent = true
        return m
    }

    /// First launch: the help about replacing the system Sound button is shown.
    public static func demoFirstLaunch() -> AppModel {
        let m = demoSpeakers()
        m.store.global.appleSoundHintShown = false
        return m
    }

    /// Demonstration with a Nothing Ear headset connected and Auricula's equalizer on. `eqIndex`
    /// is the equalizer stored on the earbuds: 1 is the known "More voice" preset, 7 is a value
    /// outside the list, left by the phone app.
    private static func demoNothing(eqIndex: UInt8) -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo.nothing") ?? .standard)
        let name = "Nothing Ear"
        var st = SettingsStore()
        st.global.appleSoundHintShown = true
        let buds = DeviceKey(rawValue: "demo:earbuds")
        st.noteSeen(key: buds, name: name, kind: .bluetooth, now: Date())
        st.setHeadphone(buds, true)
        st.setEqualizer(buds, .comfort(gains: [4, 0, -2, 1, 3]))
        st.setEqualizerOn(buds, true)
        m.store = st
        let earbuds = AudioDevice(id: 1, uid: "demo-nothing", name: name,
                                  transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false,
                                  demoKey: buds)
        let speakers = AudioDevice(id: 3, uid: "demo-speakers", name: Loc.t("MacBook Pro Speakers"),
                                   transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: true, hasInput: false,
                                   demoKey: DeviceKey(rawValue: "demo:speakers"))
        m.outputs = [earbuds, speakers]
        m.output = earbuds
        m.inputs = [AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                                 transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)]
        m.input = m.inputs.first
        m.route = .coreAudio
        m.panelVolume = 0.55
        m.limiterMode = .off
        if let model = NothingCatalog.model(base: "B171") {
            m.headphones.kind = .nothing
            m.headphones.nothing = NothingDeviceState(model: model, firmware: "1.0.1", battery: [],
                                                       anc: nil, eqIndex: eqIndex, lowLatency: false, inEar: true)
            m.headphones.deviceName = name
            m.headphones.status = Loc.t("Read OK (%@).", model.name)
        }
        return m
    }

    /// Demo model for a scenario (earbuds, renaming, renamefailed, speakers, newoutput, display, conflict).
    public static func demo(scenario: String) -> AppModel {
        switch scenario {
        case "renaming":
            let m = demoEarbuds()
            m.headphones.demoDraft = m.headphones.race?.name
            return m
        case "renamefailed":
            let m = demoEarbuds()
            m.headphones.renameError = Loc.t("Name not changed. %@", Loc.t("The device rejected the new name."))
            return m
        case "limiton":
            // A switch drawn in its on state. No other scenario puts a limit on, and without one the
            // pictures cannot show what "on" looks like next to "off".
            let m = demoEarbuds()
            m.store.setLimiter(DeviceKey(rawValue: "demo:earbuds"), true)
            return m
        case "speakers": return demoSpeakers()
        case "equalizer":
            let m = demoSpeakers()
            if let key = m.outputKey {
                m.store.setEqualizer(key, .comfort(gains: [4, 0, -2, 1, 3]))
                m.store.setEqualizerOn(key, true)
            }
            return m
        case "equalizer-suggestion":
            let m = demoEarbuds()
            if let key = m.outputKey {
                _ = m.store.recordThresholds(key, [1000: -80, 250: -68, 500: -77, 2000: -83, 4000: -84, 8000: -62])
            }
            return m
        case "equalizer-both": return demoNothing(eqIndex: 1)
        case "equalizer-nothing": return demoNothing(eqIndex: 7)
        case "newoutput": return demoNewOutput()
        case "display-ddc": return demoDisplay(ddcResponds: true)
        case "display-plain": return demoDisplay(ddcResponds: false)
        case "micconflict": return demoMicConflict()
        case "firstlaunch": return demoFirstLaunch()
        case "sync": return demoSync(available: true)
        case "sync-noicloud": return demoSync(available: false)
        case "samephones": return demoSameHeadphone()
        case "nokeyboard":
            let m = demoDisplay(ddcResponds: true)
            m.store.global.keyboardControlForDisplays = false
            m.keyboardDenied = true
            return m
        case "screen-headphone":
            let m = demoDisplay(ddcResponds: true)
            let screen = DeviceKey(rawValue: "demo:screen")
            m.store.noteSeen(key: screen, name: Loc.t("HDMI screen"), kind: .display)
            m.store.setScreenHeadphone(screen, true)
            m.limiterMode = .signalLimiter
            return m
        case "welcome", "welcome-update":
            let m = demoSpeakers()
            // After launch: the window needs a running application.
            DispatchQueue.main.async { PermissionsWindow.show(model: m, permissions: scenario == "welcome") }
            return m
        default: return demoEarbuds()
        }
    }

    /// iCloud section with a change waiting for an answer.
    public static func demoSync(available: Bool) -> AppModel {
        let m = demo()
        m.syncStatus = available ? .synced(Date(timeIntervalSince1970: 1_798_000_000)) : .noICloud
        if available { m.syncPending = [.sharedLimit(90)] }
        return m
    }

    /// A headphone another Mac knows under another identifier.
    public static func demoSameHeadphone() -> AppModel {
        let m = demoNewOutput()
        let other = DeviceKey(rawValue: "demo:othermac")
        m.store.noteSeen(key: other, name: Loc.t("Bluetooth speaker"), kind: .bluetooth,
                         now: Date().addingTimeInterval(-86_400))
        m.store.setHeadphone(other, true)
        return m
    }

    /// Demo with a 0xAF earbuds detected (menus active).
    public static func demoEarbuds() -> AppModel {        let m = demo()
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
        m.headphones.kind = .race
        m.headphones.race = state
        m.headphones.raceReadOnly = false
        m.headphones.deviceName = Loc.t("AirReps (0xAF project)")
        m.headphones.status = Loc.t("Connected.")
        return m
    }

    var outputKey: DeviceKey? { output?.key }
    var activeKnown: KnownOutput? { outputKey.flatMap { store.output($0) } }
    var outputTransport: OutputTransport { output.map { OutputTransport(rawValue: $0.transport) } ?? .unknown }

    /// What the menu shows for the active output.
    var activeState: OutputState { store.state(for: outputKey) }

    func canForget(_ key: DeviceKey) -> Bool { store.canForget(key, current: outputKey) }

    func refreshDevices() {
        let all = CA.devices()
        outputs = all.filter(\.hasOutput)
        inputs = all.filter(\.hasInput)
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
        refreshVolumeState()
    }

    private func applySettings() {
        limiter.update(device: output, plan: store.plan(for: outputKey),
                       equalizer: store.activeEqualizer(for: outputKey))
        micGuard.evaluate()
        updateKeyboard()
    }

    /// Said under the limiter switch of the current output when the limit is not what it seems.
    func limiterWarning(for key: DeviceKey) -> String? {
        guard key == outputKey else { return nil }
        // A speaker maximum has no "precise" mode to suggest.
        if store.output(key)?.isSpeakerLimited == true, case .unprotected = limiterMode {
            return Loc.t("No limit is applied: the Mac cannot set this output’s volume. Lower the volume on the device itself.")
        }
        switch limiterMode {
        case .failed, .unprotected: return limiterMode.label
        case .off, .signalLimiter, .volumeCap: return nil
        }
    }

    func setHeadphone(_ key: DeviceKey, _ value: Bool) { store.setHeadphone(key, value) }
    func setScreenHeadphone(_ key: DeviceKey, _ value: Bool) { store.setScreenHeadphone(key, value) }
    func setLimiter(_ key: DeviceKey, _ value: Bool) { store.setLimiter(key, value) }
    func setTarget(_ key: DeviceKey, _ value: Double) { store.setTarget(key, value) }
    func useSharedTarget(_ key: DeviceKey) { store.useSharedTarget(key) }
    var sharedTarget: Binding<Double> {
        Binding(get: { [unowned self] in store.global.defaultTargetDB },
                set: { [unowned self] in store.setSharedTarget($0) })
    }
    func setSpeakerLimit(_ key: DeviceKey, _ value: Bool) { store.setSpeakerLimit(key, value) }
    func setSpeakerPercent(_ key: DeviceKey, _ value: Int) { store.setSpeakerPercent(key, value) }
    /// False only for a connected output whose volume the Mac cannot set: no switch is shown for it.
    func volumeIsSettable(_ key: DeviceKey) -> Bool {
        guard live, let device = outputs.first(where: { $0.key == key }) else { return true }
        return CA.canSetVolume(device.id)
    }
    func setEqualizerOn(_ key: DeviceKey, _ value: Bool) { store.setEqualizerOn(key, value) }
    func setEqualizer(_ key: DeviceKey, _ curve: EqualizerCurve) { store.setEqualizer(key, curve) }
    func applyEqualizerSuggestion(_ key: DeviceKey) -> EqualizerUndo? { store.applyEqualizerSuggestion(key) }
    func undoEqualizer(_ undo: EqualizerUndo) { store.undo(undo) }
    func setCalibration(_ key: DeviceKey, _ value: Double) { store.setCalibration(key, value) }
    func forget(_ key: DeviceKey) { store.forget(key) }
    /// The Core Audio device of this output, only when it is the one playing now.
    func currentDevice(for key: DeviceKey) -> AudioObjectID? {
        guard live, let device = outputs.first(where: { $0.key == key }),
              device.id == CA.defaultDevice(input: false) else { return nil }
        return device.id
    }
    func recordThresholds(_ key: DeviceKey, _ gains: [Int: Double]) -> CalibrationOutcome {
        store.recordThresholds(key, gains)
    }
    /// The test proposed in the panel: the Settings window opens on its sheet, nothing starts alone.
    func requestThresholdTest(_ key: DeviceKey) {
        guard let known = store.output(key) else { return }
        thresholdRequest = ThresholdTestRequest(output: known)
    }
    func declineThresholdTest(_ key: DeviceKey) { store.declineThresholdTest(key) }
    func answer(_ key: DeviceKey, isHeadphone: Bool) { store.answer(key, isHeadphone: isHeadphone) }

    func binding<T>(_ field: WritableKeyPath<AudioSettings, T>) -> Binding<T> {
        Binding(get: { [unowned self] in store.global[keyPath: field] },
                set: { [unowned self] in store.global[keyPath: field] = $0 })
    }

    private func persist() {
        if let data = try? store.encoded() { defaults.set(data, forKey: AppModel.storeKey) }
    }
}
