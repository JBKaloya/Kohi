import AudioToolbox
import AVFoundation
import Foundation
import os

/// The two sounds of the timer: a short one three seconds before a change,
/// a fuller one at the change. On by default.
///
/// The ambient session is what the silent switch mutes, and it mixes with
/// music. While a note is being recorded the session belongs to the
/// microphone, so nothing plays: the phone would record its own beep.
@MainActor
final class BrewSound {
    static let key = "kohi.brew.sound"
    static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private var players: [GuidedClock.Cue: AVAudioPlayer] = [:]

    func prepare() {
        guard Self.isOn, players.isEmpty else { return }
        for (cue, tone) in [(GuidedClock.Cue.soon, Tone.soon), (.change, .change)] {
            guard let player = try? AVAudioPlayer(data: tone.wav()) else { continue }
            player.prepareToPlay()
            players[cue] = player
        }
    }

    func play(_ cue: GuidedClock.Cue, recording: Bool) {
        guard Self.isOn, !recording, let player = players[cue] else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            if session.category != .ambient {
                try session.setCategory(.ambient, options: [.mixWithOthers])
            }
            try session.setActive(true)
        } catch {
            Log.app.notice("brew sound session: \(error)")
        }
        player.currentTime = 0
        player.play()
    }

    func stop() {
        players.values.forEach { $0.stop() }
        players = [:]
    }

    /// Drawn rather than bundled: two sine tones with a soft end.
    nonisolated struct Tone: Sendable {
        var notes: [Double]
        var length: Double

        static let soon = Tone(notes: [880], length: 0.12)
        static let change = Tone(notes: [880, 1318.5], length: 0.18)

        func wav(rate: Int = 22_050) -> Data {
            var samples: [Int16] = []
            for note in notes {
                let count = Int(Double(rate) * length)
                for index in 0..<count {
                    let t = Double(index) / Double(rate)
                    let attack = min(t / 0.005, 1)
                    let release = min((length - t) / 0.05, 1)
                    let value = sin(2 * .pi * note * t) * attack * max(release, 0) * 0.5
                    samples.append(Int16(value * Double(Int16.max)))
                }
            }
            var data = Data()
            func put<T: FixedWidthInteger>(_ value: T) {
                withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
            }
            let size = samples.count * 2
            data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + size))
            data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16))
            put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2))
            put(UInt16(2)); put(UInt16(16))
            data.append(contentsOf: Array("data".utf8)); put(UInt32(size))
            samples.forEach { put($0) }
            return data
        }
    }
}
