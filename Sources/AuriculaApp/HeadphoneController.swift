// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import IOBluetooth
import AppKit
import AuriculaCore

/// Talks to the headphones' own control protocol. Nothing happens until the user presses a
/// button; the first step is always a read-only identification.
@MainActor
final class HeadphoneController: ObservableObject {
    enum Kind: Equatable { case none, race, nothing }

    @Published var kind: Kind = .none
    @Published var busy = false
    @Published var status = Loc.t("Not connected.")
    @Published var deviceName: String?
    /// Why the last rename failed. Kept apart from `status`, which the battery line replaces on screen.
    @Published var renameError: String?
    /// Demonstration only: the Earbuds pane opens its name field with this text, for the renders.
    var demoDraft: String?
    @Published var race: RaceDeviceState?
    @Published var raceReadOnly = true
    @Published var nothing: NothingDeviceState?

    private var bleTransport: BLERaceTransport?
    private var raceDevice: RaceDevice?
    private var rfcomm: NothingRFCOMMTransport?
    private var nothingDevice: NothingDevice?

    var nothingWritable: Bool { nothing?.model != nil }

    /// Automatically detects the connected earbuds (Airoha first, then Nothing) and reads them.
    /// Called at launch and when the user asks to re-detect. Read-only: nothing is written.
    func autoDetect() {
        guard !busy else { return }
        disconnect()
        busy = true
        status = Loc.t("Looking for connected earbuds…")
        Task {
            defer { busy = false }
            // Try Airoha (AirReps) first.
            let t = BLERaceTransport()
            bleTransport = t
            do {
                let name = try await t.connect()
                let dev = RaceDevice(transport: t)
                raceDevice = dev
                race = try await dev.readAll()
                raceReadOnly = dev.isReadOnly
                kind = .race
                deviceName = name
                status = dev.isReadOnly ? Loc.t(dev.state.readOnlyReason ?? "Read-only.") : Loc.t("Connected.")
                return
            } catch {
                // No Airoha device or read failed: try Nothing.
                bleTransport = nil
            }
            // Try Nothing / CMF. The list of paired devices is read off the main thread: the first
            // call can wait for the Bluetooth permission and must never freeze the menu.
            guard let device = await HeadphoneController.firstNothingCandidate(timeout: 6) else {
                status = Loc.t("Unsupported earbuds.")
                return
            }
            deviceName = device.name
            let fastPair = await FastPairProbe.modelId(device: device)
            let model = fastPair.flatMap(NothingCatalog.model(fastPairId:))
            let rf = NothingRFCOMMTransport()
            rfcomm = rf
            do {
                try await rf.open(device: device, service: NothingRFCOMMTransport.controlService)
                let dev = NothingDevice(transport: rf, model: model)
                dev.onUpdate = { [weak self] st in Task { @MainActor in self?.nothing = st } }
                nothingDevice = dev
                nothing = try await dev.readAll()
                kind = .nothing
                status = model.map { Loc.t("Read OK (%@).", $0.name) } ?? Loc.t("Model not recognised: read-only.")
            } catch {
                rfcomm = nil
                status = Loc.t("Read failed: %@", Loc.describe(error))
            }
        }
    }

    /// First connected Nothing / CMF device, read on a background queue; nil after `timeout`.
    private nonisolated static func firstNothingCandidate(timeout: TimeInterval) async -> IOBluetoothDevice? {
        await withCheckedContinuation { (cont: CheckedContinuation<IOBluetoothDevice?, Never>) in
            let once = ResumeOnce(cont)
            DispatchQueue.global(qos: .userInitiated).async {
                once.resume(NothingRFCOMMTransport.candidates().first)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { once.resume(nil) }
        }
    }

    func readRace() {
        disconnect()
        busy = true
        status = Loc.t("Looking for a connected Airoha (AirReps) device…")
        Task {
            defer { busy = false }
            let t = BLERaceTransport()
            bleTransport = t
            do {
                deviceName = try await t.connect()
                let dev = RaceDevice(transport: t)
                raceDevice = dev
                race = try await dev.readAll()
                raceReadOnly = dev.isReadOnly
                kind = .race
                status = dev.isReadOnly ? Loc.t(dev.state.readOnlyReason ?? "Read-only.") : Loc.t("Connected.")
            } catch {
                race = raceDevice?.state
                status = Loc.t("Read failed: %@", Loc.describe(error))
            }
        }
    }

    func writeRace(_ setting: YFYSetting, _ value: UInt16) {
        guard let dev = raceDevice, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await dev.write(setting, value: value)
                status = Loc.t("%@ changed and confirmed.", Loc.t(setting.label))
            } catch { status = Loc.t("Not changed: %@", Loc.describe(error)) }
            race = dev.state
        }
    }

    @discardableResult
    func renameRace(_ name: String) -> Task<Void, Never>? {
        guard let dev = raceDevice, !busy else { return nil }
        busy = true
        renameError = nil
        return Task {
            defer { busy = false }
            do { try await dev.rename(to: name); status = Loc.t("Name changed on both earbuds.") } catch {
                renameError = Loc.t("Name not changed: %@", Loc.describe(error))
            }
            race = dev.state
        }
    }

    /// Takes an already built device, for tests: the real ones come from a Bluetooth connection.
    func use(_ dev: RaceDevice) { raceDevice = dev }

    func readNothing() {
        disconnect()
        busy = true
        status = Loc.t("Looking for a connected Nothing / CMF device…")
        Task {
            defer { busy = false }
            guard let device = await HeadphoneController.firstNothingCandidate(timeout: 6) else {
                status = Loc.t("No connected Nothing / CMF device found.")
                return
            }
            deviceName = device.name
            let fastPair = await FastPairProbe.modelId(device: device)
            let model = fastPair.flatMap(NothingCatalog.model(fastPairId:))
            let t = NothingRFCOMMTransport()
            rfcomm = t
            do {
                try await t.open(device: device, service: NothingRFCOMMTransport.controlService)
                let dev = NothingDevice(transport: t, model: model)
                dev.onUpdate = { [weak self] st in Task { @MainActor in self?.nothing = st } }
                nothingDevice = dev
                nothing = try await dev.readAll()
                kind = .nothing
                status = model.map { Loc.t("Read OK (%@).", $0.name) } ?? Loc.t("Model not recognised: read-only.")
            } catch {
                status = Loc.t("Read failed: %@", Loc.describe(error))
            }
        }
    }

    func nothingAction(_ action: @escaping (NothingDevice) async throws -> Void) {
        guard let dev = nothingDevice, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await action(dev); status = Loc.t("Changed and confirmed.") } catch { status = Loc.t("Not changed: %@", Loc.describe(error)) }
            nothing = dev.state
        }
    }

    func copyDiagnostic() {
        guard let race else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(race.diagnostic, forType: .string)
        status = Loc.t("Raw answers copied (no address included).")
    }

    func disconnect() {
        bleTransport?.disconnect()
        bleTransport = nil
        raceDevice = nil
        rfcomm?.close()
        rfcomm = nil
        nothingDevice = nil
        race = nil
        nothing = nil
        deviceName = nil
        renameError = nil
        kind = .none
    }
}

/// Resumes a continuation once, from whichever queue answers first (result or timeout).
private final class ResumeOnce<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var cont: CheckedContinuation<T, Never>?
    init(_ cont: CheckedContinuation<T, Never>) { self.cont = cont }
    func resume(_ value: T) {
        lock.lock()
        let c = cont
        cont = nil
        lock.unlock()
        c?.resume(returning: value)
    }
}
