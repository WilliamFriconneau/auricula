// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum NothingGuardError: UserFacingError, Equatable {
    case unknownModel
    case commandNotAllowed(UInt16)
    case readRequired(UInt16)
    case unsupported

    public var message: UserMessage {
        switch self {
        case .unknownModel: return "Unknown Nothing / CMF model: read-only."
        case .commandNotAllowed(let c): return UserMessage("Command %@ is not allowed.", hex16(c))
        case .readRequired(let c): return UserMessage("Setting %@ must be read first: changes are blocked.", hex16(c))
        case .unsupported: return "Not supported by this model."
        }
    }
}

/// Same rule as for RACE: a write needs a known model and a successful read of the same
/// feature since the previous write.
public struct NothingWriteGuard: Sendable {
    public var model: NothingModel?
    public private(set) var freshReads: Set<UInt16> = []

    public init(model: NothingModel? = nil) { self.model = model }

    public mutating func recordRead(_ command: UInt16) { freshReads.insert(command) }

    public mutating func consume(write: UInt16) {
        if let r = NothingCommand.requiredRead(for: write) { freshReads.remove(r) }
    }

    public func authorize(_ command: UInt16) throws {
        guard NothingCommand.allowed.contains(command) else { throw NothingGuardError.commandNotAllowed(command) }
        guard NothingCommand.isWrite(command) else { return }
        guard model != nil else { throw NothingGuardError.unknownModel }
        guard let read = NothingCommand.requiredRead(for: command) else { throw NothingGuardError.commandNotAllowed(command) }
        guard freshReads.contains(read) else { throw NothingGuardError.readRequired(read) }
    }
}

public struct NothingDeviceState: Equatable, Sendable {
    public var model: NothingModel?
    public var firmware: String?
    public var battery: [NothingBatteryEntry] = []
    public var anc: NothingANCState?
    public var eqIndex: UInt8?
    public var lowLatency: Bool?
    public var inEar: Bool?

    public init(model: NothingModel? = nil, firmware: String? = nil, battery: [NothingBatteryEntry] = [],
                anc: NothingANCState? = nil, eqIndex: UInt8? = nil, lowLatency: Bool? = nil, inEar: Bool? = nil) {
        self.model = model
        self.firmware = firmware
        self.battery = battery
        self.anc = anc
        self.eqIndex = eqIndex
        self.lowLatency = lowLatency
        self.inEar = inEar
    }
}

public final class NothingDevice: @unchecked Sendable {
    private let transport: ByteTransport
    private let lock = NSLock()
    private var parser = NothingStreamParser()
    private var opId: UInt8 = 0
    private var waiter: (op: UInt8, cmd: UInt16, cont: CheckedContinuation<NothingFrame, Error>)?
    public private(set) var guardState: NothingWriteGuard
    public private(set) var state = NothingDeviceState()
    public var onUpdate: ((NothingDeviceState) -> Void)?
    /// Spacing between initial reads (about 100 ms in the reference client).
    public var readSpacing: TimeInterval = 0.1

    public init(transport: ByteTransport, model: NothingModel?) {
        self.transport = transport
        guardState = NothingWriteGuard(model: model)
        state.model = model
        transport.onBytes = { [weak self] in self?.receive($0) }
    }

    func receive(_ bytes: [UInt8]) {
        lock.lock()
        let frames = parser.feed(bytes)
        lock.unlock()
        for f in frames { handle(f) }
    }

    private func handle(_ f: NothingFrame) {
        lock.lock()
        if let w = waiter, f.opId == w.op, f.command == NothingFrame.responseCommand(for: w.cmd) {
            waiter = nil
            lock.unlock()
            w.cont.resume(returning: f)
            return
        }
        lock.unlock()
        if f.command == NothingCommand.batteryNotification, let b = NothingDecode.battery(f.payload) {
            state.battery = b; onUpdate?(state)
        } else if NothingCommand.ancNotifications.contains(f.command) {
            state.anc = NothingDecode.anc(f.payload, previous: state.anc); onUpdate?(state)
        }
    }

    private func nextOp() -> UInt8 {
        opId = opId == 255 ? 1 : opId + 1
        return opId
    }

    private var writeArmed = false

    func request(_ command: UInt16, _ payload: [UInt8] = [], timeout: TimeInterval = 2) async throws -> NothingFrame {
        guard NothingCommand.allowed.contains(command) else { throw NothingGuardError.commandNotAllowed(command) }
        if NothingCommand.isWrite(command), !writeArmed { throw NothingGuardError.readRequired(command) }
        return try await withCheckedThrowingContinuation { cont in
            lock.lock()
            if waiter != nil {
                lock.unlock()
                cont.resume(throwing: TransportError.refused("Another request is in progress."))
                return
            }
            let op = nextOp()
            waiter = (op, command, cont)
            parser = NothingStreamParser()
            lock.unlock()
            do { try transport.send(NothingFrame(command: command, opId: op, payload: payload).encoded()) } catch {
                fail(op: op, error: error); return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.fail(op: op, error: TransportError.timeout)
            }
        }
    }

    private func fail(op: UInt8, error: Error) {
        lock.lock()
        guard let w = waiter, w.op == op else { lock.unlock(); return }
        waiter = nil
        lock.unlock()
        w.cont.resume(throwing: error)
    }

    private func read(_ command: UInt16) async throws -> [UInt8] {
        let r = try await request(command)
        // An empty or unreadable answer is not a read: it must not allow a write.
        guard NothingDecode.isReadable(command, r.payload) else { throw TransportError.unexpectedAnswer }
        guardState.recordRead(command)
        return r.payload
    }

    private func pause() async { try? await Task.sleep(nanoseconds: UInt64(readSpacing * 1_000_000_000)) }

    /// Read-only pass. Sends no write.
    @discardableResult
    public func readAll() async throws -> NothingDeviceState {
        state.firmware = NothingDecode.ascii(try await read(NothingCommand.readFirmware))
        await pause()
        if let b = try? await read(NothingCommand.readBattery) { state.battery = NothingDecode.battery(b) ?? [] }
        guard let model = guardState.model else { return state }
        if model.ancLevel != 0 {
            await pause()
            if let p = try? await read(NothingCommand.readANC) { state.anc = NothingDecode.anc(p, previous: state.anc) }
        }
        await pause()
        let eqRead = model.eqFamily == .cmf ? NothingCommand.readListeningMode : NothingCommand.readEQ
        if let p = try? await read(eqRead) { state.eqIndex = NothingDecode.eqIndex(p) }
        await pause()
        if let p = try? await read(NothingCommand.readLowLatency) { state.lowLatency = NothingDecode.lowLatency(p) }
        if model.hasInEar {
            await pause()
            if let p = try? await read(NothingCommand.readInEar) { state.inEar = NothingDecode.inEar(p) }
        }
        return state
    }

    /// Guarded write, then re-read of the same feature (which also re-arms the guard).
    private func write(_ command: UInt16, _ payload: [UInt8]) async throws -> [UInt8] {
        try guardState.authorize(command)
        guard let readBack = NothingCommand.requiredRead(for: command) else {
            throw NothingGuardError.commandNotAllowed(command)
        }
        guardState.consume(write: command)
        writeArmed = true
        defer { writeArmed = false }
        _ = try await request(command, payload)
        writeArmed = false
        return try await read(readBack)
    }

    public func setANC(_ mode: NothingANCMode) async throws {
        guard guardState.model?.supportedANCModes.contains(mode) == true else { throw NothingGuardError.unsupported }
        let p = try await write(NothingCommand.writeANC, NothingEncode.anc(mode))
        state.anc = NothingDecode.anc(p, previous: state.anc)
        try confirm(NothingDecode.anc(p, previous: nil) == NothingDecode.anc(NothingEncode.anc(mode), previous: nil))
    }

    /// An answer to the write is not enough: the value read back must be the one asked for.
    private func confirm(_ matches: Bool) throws {
        guard matches else { throw TransportError.refused("The new value was not confirmed when read back.") }
    }

    public func setEQ(_ index: UInt8) async throws {
        guard let model = guardState.model, model.eqPresets.contains(where: { $0.0 == index }) else {
            throw NothingGuardError.unsupported
        }
        let cmd = model.eqFamily == .cmf ? NothingCommand.writeListeningMode : NothingCommand.writeEQ
        state.eqIndex = NothingDecode.eqIndex(try await write(cmd, NothingEncode.eq(index)))
        try confirm(state.eqIndex == index)
    }

    public func setLowLatency(_ on: Bool) async throws {
        state.lowLatency = NothingDecode.lowLatency(try await write(NothingCommand.writeLowLatency, NothingEncode.lowLatency(on)))
        try confirm(state.lowLatency == on)
    }

    public func setInEar(_ on: Bool) async throws {
        guard guardState.model?.hasInEar == true else { throw NothingGuardError.unsupported }
        state.inEar = NothingDecode.inEar(try await write(NothingCommand.writeInEar, NothingEncode.inEar(on)))
        try confirm(state.inEar == on)
    }
}
