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
    @Published var status = "Not connected. Reading never changes the headphones."
    @Published var deviceName: String?
    @Published var race: RaceDeviceState?
    @Published var raceReadOnly = true
    @Published var nothing: NothingDeviceState?

    private var bleTransport: BLERaceTransport?
    private var raceDevice: RaceDevice?
    private var rfcomm: NothingRFCOMMTransport?
    private var nothingDevice: NothingDevice?

    var nothingWritable: Bool { nothing?.model != nil }

    func readRace() {
        disconnect()
        busy = true
        status = "Looking for a connected Airoha (AirReps) device…"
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
                status = dev.isReadOnly ? (dev.state.readOnlyReason ?? "Read-only.") : "Read OK. Changes are re-read after each write."
            } catch {
                race = raceDevice?.state
                status = "Read failed: \(error)"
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
                status = "\(setting.label) changed and confirmed."
            } catch { status = "Not changed: \(error)" }
            race = dev.state
        }
    }

    func renameRace(_ name: String) {
        guard let dev = raceDevice, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await dev.rename(to: name); status = "Name changed on both earbuds." } catch {
                status = "Name not changed: \(error)"
            }
            race = dev.state
        }
    }

    func readNothing() {
        disconnect()
        busy = true
        status = "Looking for a connected Nothing / CMF device…"
        Task {
            defer { busy = false }
            guard let device = NothingRFCOMMTransport.candidates().first else {
                status = "No connected Nothing / CMF device found."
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
                status = model == nil ? "Model not recognised: read-only." : "Read OK (\(model!.name))."
            } catch {
                status = "Read failed: \(error)"
            }
        }
    }

    func nothingAction(_ action: @escaping (NothingDevice) async throws -> Void) {
        guard let dev = nothingDevice, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await action(dev); status = "Changed and confirmed." } catch { status = "Not changed: \(error)" }
            nothing = dev.state
        }
    }

    func copyDiagnostic() {
        guard let race else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(race.diagnostic, forType: .string)
        status = "Raw answers copied (no address included)."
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
        kind = .none
    }
}
