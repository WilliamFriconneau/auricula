// SPDX-License-Identifier: GPL-3.0-or-later
import CoreAudio
import Foundation
import AuriculaCore

struct AudioDevice: Identifiable, Equatable {
    let id: AudioObjectID
    let uid: String
    let name: String
    let transport: UInt32
    let hasOutput: Bool
    let hasInput: Bool
    /// Demo data only: a fixed key that does not derive from any hardware identifier.
    var demoKey: DeviceKey? = nil

    var isBluetooth: Bool {
        transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }
    var key: DeviceKey { demoKey ?? DeviceKey(coreAudioUID: uid) }

    var inputInfo: InputDeviceInfo {
        let t: InputDeviceInfo.Transport
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: t = .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: t = .bluetooth
        case kAudioDeviceTransportTypeUSB: t = .usb
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeAutoAggregate: t = .virtual
        default: t = .other
        }
        return InputDeviceInfo(id: id, uid: uid, name: name, transport: t, isAlive: CA.isAlive(id))
    }
}

/// Thin wrappers over the HAL property API.
enum CA {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func get<T>(_ object: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var a = addr
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &a, 0, nil, &size, $0) }
        return status == noErr ? value : nil
    }

    @discardableResult
    static func set<T>(_ object: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ value: T) -> OSStatus {
        var a = addr
        var v = value
        return withUnsafePointer(to: &v) { AudioObjectSetPropertyData(object, &a, 0, nil, UInt32(MemoryLayout<T>.size), $0) }
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var a = address(selector)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &a, 0, nil, &size, $0) }
        guard status == noErr, let v = value else { return nil }
        return v.takeRetainedValue() as String
    }

    static func array(_ object: AudioObjectID, _ addr: AudioObjectPropertyAddress, qualifier: [UInt8]? = nil) -> [AudioObjectID] {
        var a = addr
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func hasStreams(_ id: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
        var a = address(kAudioDevicePropertyStreams, scope)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr && size > 0
    }

    static func isAlive(_ id: AudioObjectID) -> Bool {
        (get(id, address(kAudioDevicePropertyDeviceIsAlive), UInt32(0)) ?? 0) != 0
    }

    static func devices() -> [AudioDevice] {
        array(system, address(kAudioHardwarePropertyDevices)).compactMap { id in
            guard let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
            return AudioDevice(id: id, uid: uid,
                               name: string(id, kAudioObjectPropertyName) ?? uid,
                               transport: get(id, address(kAudioDevicePropertyTransportType), UInt32(0)) ?? 0,
                               hasOutput: hasStreams(id, scope: kAudioObjectPropertyScopeOutput),
                               hasInput: hasStreams(id, scope: kAudioObjectPropertyScopeInput))
        }
    }

    static func defaultDevice(input: Bool) -> AudioObjectID? {
        let sel = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        let id = get(system, address(sel), AudioObjectID(0)) ?? 0
        return id == 0 ? nil : id
    }

    @discardableResult
    static func setDefaultInput(_ id: AudioObjectID) -> OSStatus {
        set(system, address(kAudioHardwarePropertyDefaultInputDevice), id)
    }

    @discardableResult
    static func setDefaultOutput(_ id: AudioObjectID) -> OSStatus {
        set(system, address(kAudioHardwarePropertyDefaultOutputDevice), id)
    }

    // MARK: Mute

    static func muted(_ id: AudioObjectID) -> Bool? {
        guard let v = get(id, address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput,
                                      kAudioObjectPropertyElementMain), UInt32(0)) else { return nil }
        return v != 0
    }

    @discardableResult
    static func setMuted(_ id: AudioObjectID, _ on: Bool) -> OSStatus {
        set(id, address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput), UInt32(on ? 1 : 0))
    }


    // MARK: Volume

    /// Volume elements to use: main if settable, else channels 1 and 2.
    static func volumeElements(_ id: AudioObjectID) -> [AudioObjectPropertyElement] {
        var a = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain)
        if AudioObjectHasProperty(id, &a) { return [kAudioObjectPropertyElementMain] }
        return [1, 2].filter { el in
            var b = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, el)
            return AudioObjectHasProperty(id, &b)
        }
    }

    /// Whether the Mac can set this output's volume, on every element it uses.
    static func canSetVolume(_ id: AudioObjectID) -> Bool {
        let elements = volumeElements(id)
        return !elements.isEmpty && elements.allSatisfy { el in
            var a = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, el)
            var settable = DarwinBoolean(false)
            return AudioObjectIsPropertySettable(id, &a, &settable) == noErr && settable.boolValue
        }
    }

    static func volumeScalar(_ id: AudioObjectID) -> Float32? {
        let values = volumeElements(id).compactMap {
            get(id, address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, $0), Float32(0))
        }
        return values.max()
    }

    static func setVolumeScalar(_ id: AudioObjectID, _ v: Float32) {
        for el in volumeElements(id) {
            set(id, address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, el), v)
        }
    }

    /// Device volume relative to its maximum, in dB (<= 0). Uses the device's own dB scale when it
    /// publishes one; otherwise an estimated taper (see LevelMath).
    static func volumeDB(_ id: AudioObjectID) -> Double? {
        // With a balance set, channels differ: the limit must hold for the loudest one.
        LevelMath.loudestVolumeDB(volumeElements(id).map { volumeDB(id, element: $0) })
    }

    private static func volumeDB(_ id: AudioObjectID, element el: AudioObjectPropertyElement) -> Double? {
        guard let scalar = get(id, address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, el),
                               Float32(0)) else { return nil }
        if let db = get(id, address(kAudioDevicePropertyVolumeDecibels, kAudioObjectPropertyScopeOutput, el), Float32(0)),
           let range = get(id, address(kAudioDevicePropertyVolumeRangeDecibels, kAudioObjectPropertyScopeOutput, el),
                           AudioValueRange(mMinimum: 0, mMaximum: 0)),
           range.mMaximum > range.mMinimum {
            return min(0, Double(db) - range.mMaximum)
        }
        return LevelMath.estimatedVolumeDB(fromScalar: Double(scalar))
    }

    /// Scalar matching a dB value below max, using the device's own conversion when available.
    static func scalar(forVolumeDB db: Double, device id: AudioObjectID) -> Float32 {
        let el = volumeElements(id).first ?? kAudioObjectPropertyElementMain
        if let range = get(id, address(kAudioDevicePropertyVolumeRangeDecibels, kAudioObjectPropertyScopeOutput, el),
                           AudioValueRange(mMinimum: 0, mMaximum: 0)),
           range.mMaximum > range.mMinimum {
            var value = Float32(max(range.mMinimum, range.mMaximum + db))
            var a = address(kAudioDevicePropertyVolumeDecibelsToScalar, kAudioObjectPropertyScopeOutput, el)
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr { return value }
        }
        return Float32(LevelMath.estimatedScalar(fromVolumeDB: db))
    }

    // MARK: Listeners

    final class Listener {
        private let object: AudioObjectID
        private var addr: AudioObjectPropertyAddress
        private let block: AudioObjectPropertyListenerBlock

        private let queue: DispatchQueue

        /// The handler runs on `queue` (the main queue by default).
        init?(_ object: AudioObjectID, _ addr: AudioObjectPropertyAddress, queue: DispatchQueue = .main,
              _ handler: @escaping () -> Void) {
            self.object = object
            self.addr = addr
            self.queue = queue
            block = { _, _ in handler() }
            guard AudioObjectAddPropertyListenerBlock(object, &self.addr, queue, block) == noErr else { return nil }
        }

        deinit { AudioObjectRemovePropertyListenerBlock(object, &addr, queue, block) }
    }
}

extension CA {
    /// Whether the output publishes its own dB scale: without it a threshold run means nothing.
    static func hasDecibelScale(_ id: AudioObjectID) -> Bool {
        let elements = volumeElements(id)
        return !elements.isEmpty && elements.allSatisfy { el in
            var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeDecibels,
                                               mScope: kAudioObjectPropertyScopeOutput, mElement: el)
            return AudioObjectHasProperty(id, &a)
        }
    }
}
