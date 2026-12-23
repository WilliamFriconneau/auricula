// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// What Auricula knows about a RACE device after reading it. Never written to disk.
public struct RaceDeviceState: Equatable, Sendable {
    public var checkDevice: CheckDeviceInfo?
    public var settings: YFYSettingsSnapshot?
    public var firmwareVersion: String?
    public var name: String?
    public var readOnlyReason: UserMessage?

    public init(checkDevice: CheckDeviceInfo? = nil, settings: YFYSettingsSnapshot? = nil,
                firmwareVersion: String? = nil, name: String? = nil, readOnlyReason: UserMessage? = nil) {
        self.checkDevice = checkDevice
        self.settings = settings
        self.firmwareVersion = firmwareVersion
        self.name = name
        self.readOnlyReason = readOnlyReason
    }

    public var battery: RaceBattery? { checkDevice?.battery }

    /// Raw answers as hex, to help add a model to the catalogue. Contains no address.
    public var diagnostic: String {
        var lines: [String] = []
        if let c = checkDevice { lines.append(String(format: "project=0x%02X chip=0x%02X", c.projectId, c.chipCode)) }
        lines.append("CHECK_DEVICE: " + (checkDevice?.raw.hexString ?? "-"))
        lines.append("0x0A settings: " + (settings?.raw.hexString ?? "-"))
        lines.append("firmware: " + (firmwareVersion ?? "-"))
        return lines.joined(separator: "\n")
    }
}

/// High-level YFY/Airoha controller. Reads first; writes go through `RaceWriteGuard`.
public final class RaceDevice: @unchecked Sendable {
    public let client: RaceClient
    public private(set) var guardState = RaceWriteGuard()
    public private(set) var state = RaceDeviceState()
    /// Delay before re-reading after a write (the reference app waits 80 ms).
    public var settleDelay: TimeInterval = 0.08

    /// Set only between a successful guard check and the end of that write operation.
    private var writeArmed = false

    public init(transport: ByteTransport) {
        client = RaceClient(transport: transport)
        // Second line of defence: the client refuses any write frame unless the guard
        // has just authorised one, so a write cannot bypass `RaceWriteGuard`.
        client.outgoingFilter = { [weak self] frame in
            try RaceCommandPolicy.validate(frame)
            if RaceCommandPolicy.isWrite(frame), self?.writeArmed != true {
                throw RaceGuardError.noValidSettingsRead
            }
        }
    }

    public var isReadOnly: Bool { guardState.isReadOnly }

    /// Read-only identification: CHECK_DEVICE, settings, firmware, name. Sends no write.
    @discardableResult
    public func readAll() async throws -> RaceDeviceState {
        let check = try await client.transact(YFY.checkDeviceRequest())
        guard let info = CheckDeviceInfo(payload: check.payload) else {
            guardState.reset()
            state = RaceDeviceState(readOnlyReason: "This is not a supported Airoha device: read-only.")
            throw TransportError.unexpectedAnswer
        }
        guardState.record(checkDevice: info)
        state.checkDevice = info
        try await readSettings()
        if let fw = try? await client.transact(YFY.nvkeyReadRequest(NVKey.firmwareVersion)),
           let data = YFY.nvkeyData(fw) {
            state.firmwareVersion = YFY.decodeText(data)
        }
        if let n = try? await client.transact(YFY.nvkeyReadRequest(NVKey.nameClassic)),
           let data = YFY.nvkeyData(n), !data.isEmpty {
            state.name = YFY.decodeText(data)
            guardState.recordNameRead()
        }
        state.readOnlyReason = guardState.isReadOnly
            ? RaceGuardError.unknownModel(projectId: info.projectId).message : nil
        return state
    }

    public func readSettings() async throws {
        let r = try await client.transact(YFY.readSettingsRequest())
        guard let snap = YFYSettingsSnapshot(payload: r.payload) else {
            state.settings = nil
            throw TransportError.unexpectedAnswer
        }
        guardState.record(settings: snap)
        state.settings = snap
    }

    /// Writes one setting, then re-reads and checks the new value.
    public func write(_ setting: YFYSetting, value: UInt16) async throws {
        var mode = try guardState.authorize(setting, value: value)
        if mode == .legacy {
            // The legacy write sends the whole array back and RACE has no checksum:
            // only write an array that two reads in a row agree on.
            let first = guardState.snapshot
            try await readSettings()
            guard state.settings == first else {
                guardState.invalidateAfterWrite()
                throw TransportError.unexpectedAnswer
            }
            mode = try guardState.authorize(setting, value: value)
        }
        writeArmed = true
        defer { writeArmed = false }
        let wireValue = setting == .eqPreset ? (value & 0x0F) : value
        var accepted = false
        if mode == .legacy, let snap = guardState.snapshot {
            let req = YFY.legacyWriteRequest(snapshot: snap, id: setting.rawValue, value: UInt8(wireValue))
            accepted = (try? await client.transact(req)) != nil
        }
        if !accepted {
            let ack = try await client.transact(YFY.writeSettingRequest(id: setting.rawValue, value: wireValue))
            guard YFY.writeAccepted(ack, id: setting.rawValue) else {
                guardState.invalidateAfterWrite()
                try? await readSettings()
                throw TransportError.refused("The device did not accept the change.")
            }
        }
        guardState.invalidateAfterWrite()
        try await Task.sleep(nanoseconds: UInt64(settleDelay * 1_000_000_000))
        try await readSettings()
        let readBack = state.settings?[setting.rawValue].map(UInt16.init)
        let expected = setting == .eqPreset ? readBack.map { $0 & 0x0F } : readBack
        guard expected == wireValue else { throw TransportError.refused("The new value was not confirmed when read back.") }
    }

    /// Renames both earbuds (the connected earbud, then the other one through the relay) and re-reads both.
    public func rename(to requested: String) async throws {
        // The names read back are trimmed: compare like with like.
        let newName = requested.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = try guardState.authorizeRename(newName)
        writeArmed = true
        defer { writeArmed = false }
        let query = try await client.transact(.request(RaceCommand.partnerQuery))
        guard let partner = YFY.partner(fromQuery: query) else {
            throw TransportError.refused("The second earbud was not found: both earbuds are needed.")
        }
        let write = YFY.nvkeyWriteRequest(NVKey.nameClassic, data: bytes)
        guardState.invalidateAfterWrite()
        let ack = try await client.transact(write)
        guard ack.payload.first == 0 else { throw TransportError.refused("The device rejected the new name.") }
        let relayed = YFY.relayRequest(partner: partner, inner: write)
        let r = try await client.transact(relayed, match: { f in
            if f.type == .response, f.command == RaceCommand.partnerRelay, f.payload.count == 1, f.payload[0] != 0 { return true }
            return f.type == .indication && YFY.relayedResponse(f)?.command == RaceCommand.nvkeyWrite
        })
        if r.type == .response { throw TransportError.refused("The second earbud refused the change.") }
        // Re-read the name on both earbuds.
        let n = try await client.transact(YFY.nvkeyReadRequest(NVKey.nameClassic))
        let primaryName = YFY.nvkeyData(n).map(YFY.decodeText)
        let readPartner = YFY.relayRequest(partner: partner, inner: YFY.nvkeyReadRequest(NVKey.nameClassic))
        let pr = try await client.transact(readPartner, match: { f in
            f.type == .indication && YFY.relayedResponse(f)?.command == RaceCommand.nvkeyRead
        })
        let partnerName = YFY.relayedResponse(pr).flatMap(YFY.nvkeyData).map(YFY.decodeText)
        try await readSettings()
        guard primaryName == newName, partnerName == newName else {
            throw TransportError.refused("The new name was not confirmed on both earbuds.")
        }
        state.name = newName
        guardState.recordNameRead()
    }
}
