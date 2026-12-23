// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Decides whether the volume must be lowered. Pure and event driven: it only ever answers
/// "write this value" when the volume is above the cap, and never rewrites when the device did not
/// move since the last attempt (a device that rounds or ignores the write must not start a fight).
public struct VolumeCapGovernor: Sendable {
    /// Scalar distance above the cap that is still tolerated (device rounding).
    public static let tolerance: Float = 0.01
    /// Safety net: more writes than this within one second pause the cap.
    public static let maxWritesPerSecond = 20
    public static let pauseSeconds: TimeInterval = 5

    private var lastCurrent: Float?
    private var stamps: [TimeInterval] = []
    private var pausedUntil: TimeInterval = 0
    public private(set) var trips = 0

    public init() {}

    /// Forget the previous attempt (device or settings changed).
    public mutating func reset() {
        lastCurrent = nil
        stamps.removeAll()
        pausedUntil = 0
    }

    /// The scalar to write, or nil to leave the volume alone.
    public mutating func decide(current: Float, cap: Float, now: TimeInterval) -> Float? {
        guard current > cap + Self.tolerance else { lastCurrent = nil; return nil }
        if now < pausedUntil { return nil }
        // Same reading as before our last write: the device may hold this value, or the volume was
        // raised again before we looked. Do not insist at once, but try again a second later.
        if let last = lastCurrent, abs(last - current) < 0.0001, now - (stamps.last ?? -.infinity) < 1 { return nil }
        stamps.removeAll { now - $0 > 1 }
        if stamps.count >= Self.maxWritesPerSecond {
            pausedUntil = now + Self.pauseSeconds
            trips += 1
            stamps.removeAll()
            return nil
        }
        stamps.append(now)
        lastCurrent = current
        return cap
    }
}

/// Runs the governor against a device, entirely on its own serial queue so that Core Audio calls
/// and their notifications never touch the main thread.
public final class VolumeCapEngine: @unchecked Sendable {
    public struct Device: Sendable {
        public var read: @Sendable () -> Float?
        public var capScalar: @Sendable () -> Float?
        public var write: @Sendable (Float) -> Void
        public init(read: @escaping @Sendable () -> Float?, capScalar: @escaping @Sendable () -> Float?,
                    write: @escaping @Sendable (Float) -> Void) {
            self.read = read
            self.capScalar = capScalar
            self.write = write
        }
    }

    public let queue: DispatchQueue
    private var governor = VolumeCapGovernor()
    private var device: Device?
    private let clock: @Sendable () -> TimeInterval
    /// Called on `queue` when the safety net paused the cap.
    public var onPause: (@Sendable () -> Void)?
    public private(set) var writeCount = 0
    /// How long the volume may stay above the cap before the cap counts as not holding.
    public static let holdDelay: TimeInterval = 1
    private var aboveSince: TimeInterval?
    /// False when the cap has no effect: unreadable volume, or a volume that stays above the cap
    /// whatever is written. Read it on `queue`.
    public private(set) var isHolding = true

    public init(label: String = "auricula.volumecap",
                clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        queue = DispatchQueue(label: label, qos: .utility)
        self.clock = clock
    }

    /// Replace the device (nil stops the cap). Safe to call from any thread.
    public func configure(_ device: Device?) {
        queue.async { [self] in
            self.device = device
            governor.reset()
            aboveSince = nil
            isHolding = true
            if device != nil { evaluate() }
        }
    }

    /// Call from a volume notification delivered on `queue`.
    public func evaluate() {
        guard let device else { return }
        guard let current = device.read(), let cap = device.capScalar() else { isHolding = false; return }
        defer { noteHolding(cap: cap) }
        let before = governor.trips
        if let target = governor.decide(current: current, cap: cap, now: clock()) {
            writeCount += 1
            device.write(target)
        } else if governor.trips != before {
            onPause?()
        }
    }

    private func noteHolding(cap: Float) {
        guard let after = device?.read() else { isHolding = false; return }
        guard after > cap + VolumeCapGovernor.tolerance else { aboveSince = nil; isHolding = true; return }
        let now = clock()
        let since = aboveSince ?? now
        aboveSince = since
        if now - since >= Self.holdDelay { isHolding = false }
    }
}

/// Detects a main thread that stopped answering: the app pings it from a background timer.
public struct HangDetector: Sendable {
    public let limit: TimeInterval
    private var lastPong: TimeInterval

    public init(limit: TimeInterval = 8, now: TimeInterval) {
        self.limit = limit
        lastPong = now
    }

    public mutating func pong(at now: TimeInterval) { lastPong = now }
    public func isHung(at now: TimeInterval) -> Bool { now - lastPong > limit }
}
