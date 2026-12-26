// SPDX-License-Identifier: GPL-3.0-or-later
//
// Real output limiter built on Core Audio process taps (macOS 14.2+), following Apple's
// documented pattern: a CATapDescription, AudioHardwareCreateProcessTap, and a private
// aggregate device that holds the tap as an input and the headphone as its output.
// The tap mutes the original process output (mutedWhenTapped), so what the user hears is
// the limited signal written by our IOProc.
import CoreAudio
import Foundation
import AuriculaCore

/// Shared between the main thread and the real-time IO thread. 32-bit aligned values only.
final class LimiterShared {
    var ceilingDBFS: Float = 0
    /// Output volume last read, for the level display.
    var volumeDB: Float = 0
    var inputPeak: Float = 0
    var outputPeak: Float = 0
    var minGain: Float = 1
    var callbacks: UInt64 = 0
}

enum TapLimiterError: UserFacingError {
    case status(String, OSStatus)
    case unsupportedFormat

    var message: UserMessage {
        switch self {
        case .status(let what, let s): return UserMessage("%@ failed (error %@).", what, String(s))
        case .unsupportedFormat: return "Unsupported audio format."
        }
    }
}

@available(macOS 14.2, *)
final class TapLimiter {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let ioQueue = DispatchQueue(label: "auricula.limiter.io", qos: .userInteractive)
    let shared = LimiterShared()
    private(set) var outputUID: String?
    /// The equalizer curve. The IO block runs on `ioQueue`, so it is read and changed there only.
    private final class CurveBox { var curve = EqualizerCurve() }
    private let box = CurveBox()

    func setEqualizer(_ new: EqualizerCurve) {
        ioQueue.async { [box] in box.curve = new }
    }

    var isRunning: Bool { procID != nil }

    /// Own process object, excluded from the tap so our own output is not tapped again.
    private static func ownProcessObject() -> AudioObjectID? {
        var pid = getpid()
        var addr = CA.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var obj = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let st = AudioObjectGetPropertyData(CA.system, &addr, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &obj)
        return st == noErr && obj != kAudioObjectUnknown ? obj : nil
    }

    func start(outputUID: String) throws {
        stop()
        let exclude = TapLimiter.ownProcessObject().map { [$0] } ?? []
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: exclude)
        desc.uuid = UUID()
        desc.name = "Auricula limiter"
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped

        var tap = AudioObjectID(kAudioObjectUnknown)
        var st = AudioHardwareCreateProcessTap(desc, &tap)
        guard st == noErr else { throw TapLimiterError.status("AudioHardwareCreateProcessTap", st) }
        tapID = tap

        // Check the tap delivers Float32 PCM.
        if let fmt = CA.get(tap, CA.address(kAudioTapPropertyFormat), AudioStreamBasicDescription()) {
            guard fmt.mFormatID == kAudioFormatLinearPCM, fmt.mFormatFlags & kAudioFormatFlagIsFloat != 0,
                  fmt.mBitsPerChannel == 32 else { stop(); throw TapLimiterError.unsupportedFormat }
        }

        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Auricula Limiter",
            kAudioAggregateDeviceUIDKey: "auricula-limiter-" + UUID().uuidString,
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

        let rate = CA.get(agg, CA.address(kAudioDevicePropertyNominalSampleRate), Float64(48_000)) ?? 48_000
        var limiter = EqualizedLimiter(sampleRate: rate, releaseSeconds: 0.15)
        let shared = self.shared
        var appliedCeiling: Float = 1

        var proc: AudioDeviceIOProcID?
        st = AudioDeviceCreateIOProcIDWithBlock(&proc, agg, ioQueue) { [box] _, inInput, _, outOutput, _ in
            let input = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInput))
            let output = UnsafeMutableAudioBufferListPointer(outOutput)
            if shared.ceilingDBFS != appliedCeiling {
                appliedCeiling = shared.ceilingDBFS
                limiter.limiter.setCeiling(dbfs: Double(appliedCeiling))
            }
            if limiter.curve != box.curve { limiter.setCurve(box.curve) }
            TapLimiter.render(input: input, output: output, limiter: &limiter)
            shared.inputPeak = limiter.limiter.lastInputPeak
            shared.outputPeak = limiter.limiter.lastOutputPeak
            shared.minGain = limiter.limiter.lastMinGain
            shared.callbacks &+= 1
        }
        guard st == noErr, let proc else { stop(); throw TapLimiterError.status("AudioDeviceCreateIOProcID", st) }
        procID = proc
        // The first start triggers the system audio recording permission prompt.
        st = AudioDeviceStart(agg, proc)
        guard st == noErr else { stop(); throw TapLimiterError.status("AudioDeviceStart", st) }
        self.outputUID = outputUID
    }

    /// Copies the tap (the last input channels of the aggregate) through the limiter into
    /// every output channel. Real-time safe: no allocation.
    static func render(input: UnsafeMutableAudioBufferListPointer, output: UnsafeMutableAudioBufferListPointer,
                       limiter: inout EqualizedLimiter) {
        // Tap stream: last input buffer (stereo interleaved) or last two mono buffers.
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
        // The filters keep a memory of what they played: they must run once per block, so with an
        // equalizer the other output streams get a copy of the first one, or silence.
        var first: AudioBuffer?
        for buffer in output {
            guard let data = buffer.mData else { continue }
            let ch = max(1, Int(buffer.mNumberChannels))
            let frames = Int(buffer.mDataByteSize) / (4 * ch)
            let dst = data.assumingMemoryBound(to: Float.self)
            guard let a = srcA, let b = srcB, srcChannels > 0 else {
                memset(data, 0, Int(buffer.mDataByteSize)); continue
            }
            if !limiter.curve.isFlat, let done = first {
                if done.mNumberChannels == buffer.mNumberChannels && done.mDataByteSize == buffer.mDataByteSize,
                   let source = done.mData {
                    memcpy(data, source, Int(buffer.mDataByteSize))
                } else {
                    memset(data, 0, Int(buffer.mDataByteSize))
                }
                continue
            }
            first = buffer
            let n = min(frames, srcFrames)
            limiter.process(frames: n, channels: 2,
                            input: { f, c in c == 0 ? a[f * srcStride] : b[f * srcStride] },
                            output: { f, c, v in
                                if ch == 1 { if c == 0 { dst[f] = v } else { dst[f] = (dst[f] + v) * 0.5 } }
                                else if c < ch { dst[f * ch + c] = v; if c == 1 { for k in 2..<max(2, ch) { dst[f * ch + k] = 0 } } }
                            })
            if n < frames { memset(dst + n * ch, 0, (frames - n) * ch * 4) }
        }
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

/// True if another process is currently playing audio (macOS 14.2+ process objects).
@available(macOS 14.2, *)
func otherProcessIsPlaying() -> Bool {
    let me = getpid()
    for obj in CA.array(CA.system, CA.address(kAudioHardwarePropertyProcessObjectList)) {
        let pid = CA.get(obj, CA.address(kAudioProcessPropertyPID), pid_t(0)) ?? 0
        guard pid != me else { continue }
        if (CA.get(obj, CA.address(kAudioProcessPropertyIsRunningOutput), UInt32(0)) ?? 0) != 0 { return true }
    }
    return false
}
