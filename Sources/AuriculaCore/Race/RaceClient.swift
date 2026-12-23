// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Byte pipe to the headphones (BLE GATT or RFCOMM). Implemented by the app layer and by test fakes.
public protocol ByteTransport: AnyObject {
    func send(_ bytes: [UInt8]) throws
    var onBytes: (([UInt8]) -> Void)? { get set }
}

public enum TransportError: UserFacingError, Equatable {
    case timeout
    case notConnected
    case refused(UserMessage)
    case unexpectedAnswer

    public var message: UserMessage {
        switch self {
        case .timeout: return "No answer from the device."
        case .notConnected: return "Not connected."
        case .refused(let why): return why
        case .unexpectedAnswer: return "Unexpected answer from the device."
        }
    }
}

/// Serialises RACE requests (one in flight), matches answers, forwards unsolicited frames.
public final class RaceClient: @unchecked Sendable {
    private let transport: ByteTransport
    private let lock = NSLock()
    private var parser = RaceStreamParser()
    private var waiter: (id: Int, match: (RaceFrame) -> Bool, cont: CheckedContinuation<RaceFrame, Error>)?
    private var nextId = 0
    private var busy = false
    private var queue: [CheckedContinuation<Void, Never>] = []

    /// Indications and frames nobody waited for.
    public var onUnsolicited: ((RaceFrame) -> Void)?
    /// Every outgoing frame passes here first; throwing blocks the send.
    public var outgoingFilter: (RaceFrame) throws -> Void = RaceCommandPolicy.validate

    public init(transport: ByteTransport) {
        self.transport = transport
        transport.onBytes = { [weak self] bytes in self?.receive(bytes) }
    }

    func receive(_ bytes: [UInt8]) {
        lock.lock()
        let frames = parser.feed(bytes)
        lock.unlock()
        for frame in frames { dispatch(frame) }
    }

    private func dispatch(_ frame: RaceFrame) {
        lock.lock()
        if let w = waiter, w.match(frame) {
            waiter = nil
            lock.unlock()
            w.cont.resume(returning: frame)
            return
        }
        lock.unlock()
        onUnsolicited?(frame)
    }

    private func acquire() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            lock.lock()
            if !busy { busy = true; lock.unlock(); c.resume() } else { queue.append(c); lock.unlock() }
        }
    }

    private func release() {
        lock.lock()
        if queue.isEmpty { busy = false; lock.unlock() } else { let c = queue.removeFirst(); lock.unlock(); c.resume() }
    }

    /// Default matcher: a 0x5B response to the same command (and same sub-command for 0x2100).
    public static func defaultMatch(for frame: RaceFrame) -> (RaceFrame) -> Bool {
        let sub = frame.payload.first
        return { r in
            guard r.type == .response, r.command == frame.command else { return false }
            if frame.command == RaceCommand.vendor { return r.payload.first == sub }
            return true
        }
    }

    public func transact(_ frame: RaceFrame, timeout: TimeInterval = 2.0,
                         match: ((RaceFrame) -> Bool)? = nil) async throws -> RaceFrame {
        try outgoingFilter(frame)
        await acquire()
        defer { release() }
        let matcher = match ?? RaceClient.defaultMatch(for: frame)
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<RaceFrame, Error>) in
            lock.lock()
            nextId += 1
            let id = nextId
            waiter = (id, matcher, cont)
            // Left-overs of an earlier, truncated answer must not be glued to this one.
            parser = RaceStreamParser()
            lock.unlock()
            do {
                try transport.send(frame.encoded())
            } catch {
                failWaiter(id: id, error: error)
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.failWaiter(id: id, error: TransportError.timeout)
            }
        }
    }

    private func failWaiter(id: Int, error: Error) {
        lock.lock()
        guard let w = waiter, w.id == id else { lock.unlock(); return }
        waiter = nil
        lock.unlock()
        w.cont.resume(throwing: error)
    }
}
