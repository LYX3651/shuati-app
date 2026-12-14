import Foundation
import AVFoundation
import UIKit

/// 实时合成的音效（无需音频资源文件）
final class SoundManager {
    static let shared = SoundManager()

    enum Effect: CaseIterable {
        case tap, select, correct, wrong, complete, favorite, swipe
    }

    private var players: [Effect: AVAudioPlayer] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for e in Effect.allCases {
            if let p = try? AVAudioPlayer(data: SoundManager.synthesize(e)) {
                p.prepareToPlay()
                players[e] = p
            }
        }
    }

    func play(_ e: Effect) {
        guard SettingsStore.shared.soundEnabled, let p = players[e] else { return }
        p.stop()
        p.currentTime = 0
        p.play()
    }

    // MARK: - 合成

    private struct Note {
        var freq: Double
        var start: Double
        var duration: Double
        var amp: Double
        var endFreq: Double? = nil
    }

    private static func synthesize(_ e: Effect) -> Data {
        switch e {
        case .tap:
            return render([Note(freq: 1400, start: 0, duration: 0.035, amp: 0.25, endFreq: 900)], length: 0.05, harmonic: 0.1)
        case .select:
            return render([Note(freq: 880, start: 0, duration: 0.06, amp: 0.25, endFreq: 1100)], length: 0.08, harmonic: 0.2)
        case .correct:
            return render([
                Note(freq: 1046.5, start: 0, duration: 0.22, amp: 0.35),
                Note(freq: 1568.0, start: 0.09, duration: 0.45, amp: 0.35)
            ], length: 0.6, harmonic: 0.25)
        case .wrong:
            return render([
                Note(freq: 311.1, start: 0, duration: 0.16, amp: 0.38, endFreq: 290),
                Note(freq: 233.1, start: 0.13, duration: 0.3, amp: 0.38, endFreq: 210)
            ], length: 0.48, harmonic: 0.45)
        case .complete:
            return render([
                Note(freq: 523.25, start: 0.00, duration: 0.30, amp: 0.3),
                Note(freq: 659.25, start: 0.10, duration: 0.30, amp: 0.3),
                Note(freq: 783.99, start: 0.20, duration: 0.30, amp: 0.3),
                Note(freq: 1046.5, start: 0.30, duration: 0.70, amp: 0.35),
                Note(freq: 1318.5, start: 0.30, duration: 0.70, amp: 0.2)
            ], length: 1.1, harmonic: 0.2)
        case .favorite:
            return render([
                Note(freq: 1318.5, start: 0, duration: 0.12, amp: 0.25),
                Note(freq: 1760.0, start: 0.06, duration: 0.25, amp: 0.25)
            ], length: 0.35, harmonic: 0.15)
        case .swipe:
            return render([Note(freq: 600, start: 0, duration: 0.09, amp: 0.12, endFreq: 1200)], length: 0.1, harmonic: 0.0)
        }
    }

    private static func render(_ notes: [Note], length: Double, harmonic: Double) -> Data {
        let sr = 44_100.0
        let count = Int(length * sr)
        var samples = [Double](repeating: 0, count: count)
        for note in notes {
            let startIdx = Int(note.start * sr)
            let n = Int(note.duration * sr)
            var phase = 0.0
            for i in 0..<n {
                let idx = startIdx + i
                if idx >= count { break }
                let t = Double(i) / sr
                let progress = Double(i) / Double(max(n, 1))
                let f = note.endFreq.map { note.freq + ($0 - note.freq) * progress } ?? note.freq
                phase += 2 * Double.pi * f / sr
                let attack = min(1, t / 0.006)
                let decay = exp(-4.5 * progress)
                let env = attack * decay
                let v = sin(phase) + harmonic * sin(2 * phase) + harmonic * 0.4 * sin(3 * phase)
                samples[idx] += v * env * note.amp
            }
        }
        let peak = samples.map { abs($0) }.max() ?? 1
        let scale = peak > 0.95 ? 0.95 / peak : 1
        var pcm = Data(capacity: count * 2)
        for s in samples {
            var v = Int16(max(-1, min(1, s * scale)) * 32_000).littleEndian
            withUnsafeBytes(of: &v) { pcm.append(contentsOf: $0) }
        }
        return wav(pcm: pcm, sampleRate: Int(sr))
    }

    private static func wav(pcm: Data, sampleRate: Int) -> Data {
        var d = Data()
        func append32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func append16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8))
        append32(UInt32(36 + pcm.count))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8))
        append32(16)
        append16(1)
        append16(1)
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate * 2))
        append16(2)
        append16(16)
        d.append(contentsOf: Array("data".utf8))
        append32(UInt32(pcm.count))
        d.append(pcm)
        return d
    }
}

enum Haptics {
    private static var enabled: Bool { SettingsStore.shared.hapticsEnabled }

    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    static func light() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

enum Feedback {
    static func tap() { SoundManager.shared.play(.tap); Haptics.light() }
    static func select() { SoundManager.shared.play(.select); Haptics.selection() }
    static func correct() { SoundManager.shared.play(.correct); Haptics.success() }
    static func wrong() { SoundManager.shared.play(.wrong); Haptics.error() }
    static func complete() { SoundManager.shared.play(.complete); Haptics.success() }
    static func favorite() { SoundManager.shared.play(.favorite); Haptics.medium() }
    static func swipe() { SoundManager.shared.play(.swipe); Haptics.selection() }
}
