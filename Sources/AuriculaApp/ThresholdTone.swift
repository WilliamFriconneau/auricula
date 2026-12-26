// SPDX-License-Identifier: GPL-3.0-or-later
import AVFoundation
import AuriculaCore

/// Three short pulses of one frequency on the current output, at a given total gain.
/// The device volume is set once to `testVolumeDB` and restored when the test ends.
@MainActor
final class ThresholdTone {
    static let testVolumeDB = -30.0
    /// The signal never exceeds this, whatever the volume the device really took.
    static let maxSignalDBFS = -10.0

    private let device: AudioObjectID
    private let previous: Float32
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)

    init?(device: AudioObjectID) {
        guard CA.canSetVolume(device), CA.hasDecibelScale(device), let previous = CA.volumeScalar(device)
        else { return nil }
        self.device = device
        self.previous = previous
        guard let format else { return nil }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        CA.setVolumeScalar(device, CA.scalar(forVolumeDB: Self.testVolumeDB, device: device))
        do { try engine.start() } catch { CA.setVolumeScalar(device, previous); return nil }
    }

    /// Plays the pulses and returns the gain really used, nil if the output changed meanwhile.
    func play(frequency: Int, gain: Double) -> Double? {
        guard CA.defaultDevice(input: false) == device, let volume = CA.volumeDB(device), let format,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 57_600),
              let channels = buffer.floatChannelData else { return nil }
        let signal = min(Self.maxSignalDBFS, gain - volume)
        let amplitude = LevelMath.linear(fromDB: signal)
        buffer.frameLength = buffer.frameCapacity
        // 1.2 s: three pulses of 250 ms, each with a 20 ms fade so that no click gives it away.
        for i in 0..<Int(buffer.frameLength) {
            let t = Double(i) / format.sampleRate
            let inPulse = t.truncatingRemainder(dividingBy: 0.4)
            let fade = max(0, min(1, min(inPulse, 0.25 - inPulse) / 0.02))
            let value = Float(amplitude * fade * sin(2 * .pi * Double(frequency) * t))
            channels[0][i] = value
            channels[1][i] = value
        }
        player.stop()
        player.scheduleBuffer(buffer)
        player.play()
        return volume + signal
    }

    func stop() {
        player.stop()
        engine.stop()
        CA.setVolumeScalar(device, previous)
    }
}
