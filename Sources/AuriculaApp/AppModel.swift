// SPDX-License-Identifier: GPL-3.0-or-later
import CoreAudio
import Foundation
import SwiftUI
import AuriculaCore

public enum AuriculaInfo {
    public static let version = "0.1.2"
}

@MainActor
public final class AppModel: ObservableObject {
    public enum Scope: Hashable { case global, device }

    @Published var store: SettingsStore {
        didSet { if live { persist(); applySettings() } }
    }
    @Published var scope: Scope = .global
    @Published var output: AudioDevice?
    @Published var input: AudioDevice?
    @Published var micMessage: String?
    @Published var limiterMode: LimiterMode = .off
    @Published var estimatedLevel: Double?
    let headphones = HeadphoneController()

    private let live: Bool
    private let defaults: UserDefaults
    private static let storeKey = "settings.v1"
    private let micGuard = MicGuard()
    private let limiter = LimiterController()
    private var listeners: [CA.Listener] = []

    /// `safeMode`: list devices, but never change the input, the volume or start a tap.
    public init(live: Bool, safeMode: Bool = false, defaults: UserDefaults = .standard) {
        self.live = live && !safeMode
        self.defaults = defaults
        store = SettingsStore.decoded(from: defaults.data(forKey: AppModel.storeKey) ?? Data())
        guard live else { return }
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
            self?.limiterMode = mode
            self?.estimatedLevel = level
        }
        applySettings()
        // Automatically detect connected earbuds (read-only).
        headphones.autoDetect()
    }

    /// Fixed demonstration data, used to render the menu. No system access.
    public static func demo() -> AppModel {
        let m = AppModel(live: false, defaults: UserDefaults(suiteName: "auricula.demo") ?? .standard)
        m.store = SettingsStore()
        m.store.global.limiterEnabled = true
        m.output = AudioDevice(id: 1, uid: "demo-output", name: Loc.t("Example headphones"),
                               transport: kAudioDeviceTransportTypeBluetooth, hasOutput: true, hasInput: false)
        m.input = AudioDevice(id: 2, uid: "demo-input", name: Loc.t("Built-in microphone"),
                              transport: kAudioDeviceTransportTypeBuiltIn, hasOutput: false, hasInput: true)
        m.limiterMode = .signalLimiter
        m.estimatedLevel = 78
        m.micMessage = Loc.t("Input moved from %@ to %@.", Loc.t("Example headphones"), Loc.t("Built-in microphone"))
        return m
    }

    var outputKey: DeviceKey? { output?.key }
    var hasOverride: Bool { outputKey.map(store.hasOverride) ?? false }
    var effective: AudioSettings { store.resolved(for: outputKey) }

    /// True when the current output is a headphone or earbuds (the limiter can act).
    var outputIsHeadphone: Bool {
        guard let output else { return false }
        return OutputDevicePolicy.shouldAct(name: output.name, transport: OutputTransport(rawValue: output.transport))
    }

    func refreshDevices() {
        let all = CA.devices()
        output = CA.defaultDevice(input: false).flatMap { id in all.first { $0.id == id } }
        input = CA.defaultDevice(input: true).flatMap { id in all.first { $0.id == id } }
        if outputKey.map(store.hasOverride) == true { scope = .device } else if output == nil { scope = .global }
        if live { applySettings() }
    }

    private func applySettings() {
        limiter.update(device: output, settings: effective)
        micGuard.evaluate()
    }

    private func persist() {
        if let data = try? store.encoded() { defaults.set(data, forKey: AppModel.storeKey) }
    }

    /// Binding that edits the global value or this headphone's override, depending on `scope`.
    func binding<T: Equatable>(_ field: WritableKeyPath<AudioSettings, T>,
                               _ override: WritableKeyPath<SettingsOverride, T?>) -> Binding<T> {
        Binding(
            get: { [unowned self] in
                scope == .device ? effective[keyPath: field] : store.global[keyPath: field]
            },
            set: { [unowned self] value in
                if scope == .device, let key = outputKey {
                    store.update(key) { $0[keyPath: override] = value }
                    store.names[key] = output?.name
                } else {
                    store.global[keyPath: field] = value
                }
            })
    }

    func resetOverride() {
        guard let key = outputKey else { return }
        store.clearOverride(key)
        scope = .global
    }
}
