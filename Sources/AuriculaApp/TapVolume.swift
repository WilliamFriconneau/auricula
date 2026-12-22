// SPDX-License-Identifier: GPL-3.0-or-later
//
// Software volume for a screen that no hardware control answers: a Core Audio process tap
// (macOS 14.2+, the same documented pattern the limiter uses) plays the system sound again
// through the screen's audio device, at a gain the user chose. The tap mutes the original
// output, so what the user hears is only our copy. Only runs while the active output is such
// a screen; at rest the app costs nothing.
import CoreAudio
import Foundation
import AuriculaCore

/// Shared between the main thread and the real-time IO thread. 32-bit aligned values only.
final class GainShared {
    var gain: Float = 1
    var muted: Float = 0
    var inputPeak: Float = 0
    var callbacks: UInt64 = 0
}

@available(macOS 14.2, *)
final class TapVolume {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let ioQueue = DispatchQueue(label: "auricula.volume.io", qos: .userInteractive)
    let shared = GainShared()
    private(set) var outputUID: String?

    var isRunning: Bool { procID != nil }

    func start(outputUID: String) throws {
        stop()
        let exclude = TapVolume.ownProcessObject().map { [$0] } ?? []
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: exclude)
        desc.uuid = UUID()
        desc.name = "Auricula volume"
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped

        var tap = AudioObjectID(kAudioObjectUnknown)
        var st = AudioHardwareCreateProcessTap(desc, &tap)
        guard st == noErr else { throw TapLimiterError.status("AudioHardwareCreateProcessTap", st) }
        tapID = tap

        if let fmt = CA.get(tap, CA.address(kAudioTapPropertyFormat), AudioStreamBasicDescription()) {
            guard fmt.mFormatID == kAudioFormatLinearPCM, fmt.mFormatFlags & kAudioFormatFlagIsFloat != 0,
                  fmt.mBitsPerChannel == 32 else { stop(); throw TapLimiterError.unsupportedFormat }
        }

        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Auricula Volume",
            kAudioAggregateDeviceUIDKey: "auricula-volume-" + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: desc.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        var agg = AudioObjectID(kAudioObjectUnknown)
        st = AudioHardwareCreateAggregateDevice(composition as CFDictionary, &agg)
        guard st == noErr else { stop(); throw TapLimiterError.status("AudioHardwareCreateAggregateDevice", st) }
        aggregateID = agg

        let shared = self.shared
        var appliedGain: Float = -1
        var appliedMute: Float = -1
        var proc: AudioDeviceIOProcID?
        st = AudioDeviceCreateIOProcIDWithBlock(&proc, agg, ioQueue) { _, inInput, _, outOutput, _ in
            let input = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInput))
            let output = UnsafeMutableAudioBufferListPointer(outOutput)
            if shared.gain != appliedGain || shared.muted != appliedMute {
                appliedGain = shared.gain
                appliedMute = shared.muted
            }
            TapVolume.render(input: input, output: output, gain: appliedGain, muted: appliedMute,
                             shared: shared)
            shared.callbacks &+= 1
        }
        guard st == noErr, let proc else { stop(); throw TapLimiterError.status("AudioDeviceCreateIOProcID", st) }
        procID = proc
        // The first start triggers the system audio recording permission prompt.
        st = AudioDeviceStart(agg, proc)
        guard st == noErr else { stop(); throw TapLimiterError.status("AudioDeviceStart", st) }
        self.outputUID = outputUID
    }

    /// Copies the tap input into every output channel at `gain` (clamped: only attenuation,
    /// the software volume never amplifies above what the system already sends).
    static func render(input: UnsafeMutableAudioBufferListPointer,
                       output: UnsafeMutableAudioBufferListPointer, gain: Float, muted: Float,
                       shared: GainShared) {
        var srcA: UnsafeMutablePointer<Float>?, srcB: UnsafeMutablePointer<Float>?
        var srcStride = 1, srcFrames = 0, srcChannels = 0
        if let last = input.last, let data = last.mData {
            let ch = Int(last.mNumberChannels)
            if ch >= 2 {
                srcA = data.assumingMemoryBound(to: Float.self); srcB = srcA.map { $0 + 1 }
                srcStride = ch; srcChannels = 2; srcFrames = Int(last.mDataByteSize) / (4 * ch)
            } else if ch == 1 {
                srcB = data.assumingMemoryBound(to: Float.self)
                srcFrames = Int(last.mDataByteSize) / 4
                srcChannels = 1
                if input.count >= 2, let prev = input[input.count - 2].mData, input[input.count - 2].mNumberChannels == 1 {
                    srcA = prev.assumingMemoryBound(to: Float.self); srcChannels = 2
                } else { srcA = srcB }
            }
        }
        let g = muted > 0 ? 0 : min(max(gain, 0), 1)
        var peak: Float = 0
        for buffer in output {
            guard let data = buffer.mData else { continue }
            let ch = max(1, Int(buffer.mNumberChannels))
            let frames = Int(buffer.mDataByteSize) / (4 * ch)
            let dst = data.assumingMemoryBound(to: Float.self)
            guard let a = srcA, let b = srcB, srcChannels > 0 else {
                memset(data, 0, Int(buffer.mDataByteSize)); continue
            }
            let n = min(frames, srcFrames)
            for f in 0..<n {
                let left = a[f * srcStride] * g, right = b[f * srcStride] * g
                peak = max(peak, abs(left), abs(right))
                if ch == 1 {
                    dst[f] = (left + right) * 0.5
                } else {
                    dst[f * ch] = left
                    dst[f * ch + 1] = right
                    for k in 2..<ch { dst[f * ch + k] = 0 }
                }
            }
            if n < frames { memset(dst + n * ch, 0, (frames - n) * ch * 4) }
        }
        // A running maximum: the silence check in AppModel reads it once after a few seconds.
        if peak > shared.inputPeak { shared.inputPeak = peak }
    }

    private static func ownProcessObject() -> AudioObjectID? {
        var pid = getpid()
        var addr = CA.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var obj = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let st = AudioObjectGetPropertyData(CA.system, &addr, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &obj)
        return st == noErr && obj != kAudioObjectUnknown ? obj : nil
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown, let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
        outputUID = nil
    }

    deinit { stop() }
}
