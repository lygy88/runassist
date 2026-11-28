import Foundation
import AVFoundation

/// 中文语音播报
enum Speech {
    private static let synth = AVSpeechSynthesizer()

    static func say(_ text: String) {
        // 同一句话 10 秒内不重复念
        let now = Date()
        if let last = lastSpoken, let t = lastTime,
           last == text, now.timeIntervalSince(t) < 10 {
            return
        }
        lastSpoken = text
        lastTime = now

        // 播报时短暂切到播放模式，保证能从扬声器/耳机出来
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord,
                                 mode: .voicePrompt,
                                 options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true, options: [])

        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.52
        u.pitchMultiplier = 1.0
        synth.speak(u)
    }

    private static var lastSpoken: String?
    private static var lastTime: Date?
}
