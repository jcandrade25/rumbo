import AudioToolbox
import AVFoundation
import UIKit

/// Speaks the directions over the music. It holds the sound only while it speaks, so the music comes back by itself.
@MainActor
final class VoicePlayer: NSObject {
    static let shared = VoicePlayer()

    private let session = AVAudioSession.sharedInstance()
    private let mouth = AVSpeechSynthesizer()
    private var chime: AVAudioPlayer?
    private var pending: [String] = []
    private lazy var voice: AVSpeechSynthesisVoice? = {
        let wanted = ["es-CO", "es-MX", "es-US", "es-419", "es-AR", "es-CL", "es-ES"]
        func rank(_ v: AVSpeechSynthesisVoice) -> Int { v.quality.rawValue * 10 - (wanted.firstIndex(of: v.language) ?? 9) }
        return AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("es") && !$0.voiceTraits.contains(.isNoveltyVoice) }.max { rank($0) < rank($1) }
    }()

    override init() {
        super.init()
        mouth.delegate = self
        // As voice prompts, iOS also says when not to speak: see `promptStyle`.
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
    }

    /// `sound` goes first. `urgent` cuts off whatever is being said.
    func say(_ text: String, after sound: String? = nil, urgent: Bool = false) {
        guard !Preferences.muted else { return }
        Diagnostics.log("VOICE \(urgent ? "now" : "next") (\(text.count) letters)")
        // During a call or while Siri speaks, only the sound; while Siri listens, nothing.
        guard session.promptStyle == .normal else {
            if let sound { play(sound) }
            return
        }
        if urgent { hush() }
        guard take() else { return }
        pending.append(text)
        if let sound, !mouth.isSpeaking, ring(sound) { return }
        if chime?.isPlaying != true { speakPending() }
    }

    /// Only a sound.
    func play(_ sound: String) {
        guard !Preferences.muted, session.promptStyle != .none, take() else { return }
        if !ring(sound) { release() }
    }

    func stop() {
        hush()
        release()
    }

    private func hush() {
        pending = []
        chime?.stop()
        chime = nil
        if mouth.isSpeaking { mouth.stopSpeaking(at: .immediate) }
    }

    private func ring(_ sound: String) -> Bool {
        guard let file = Theme.file("sounds/\(sound).wav"), let player = try? AVAudioPlayer(contentsOf: file) else { return false }
        chime = player
        player.delegate = self
        return player.play()
    }

    private func speakPending() {
        let texts = pending
        pending = []
        for text in texts {
            let words = AVSpeechUtterance(string: text)
            words.voice = voice
            mouth.speak(words)
        }
    }

    private func take() -> Bool {
        do {
            try session.setActive(true)
            return true
        } catch { // a phone call has it
            Diagnostics.log("VOICE no sound: \(error.localizedDescription)")
            return false
        }
    }

    private func release() {
        guard !mouth.isSpeaking, chime?.isPlaying != true, pending.isEmpty else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func settle() {
        if pending.isEmpty { release() } else { speakPending() }
    }
}

extension VoicePlayer: AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.settle() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.settle() }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.settle() }
    }
}

/// The small sounds of the menus. They respect the silent switch.
@MainActor
enum Touch {
    private static var sounds: [String: SystemSoundID] = [:]
    private static let tap = UIImpactFeedbackGenerator(style: .light)

    static func play(_ name: String) {
        tap.impactOccurred()
        guard !Preferences.quietTouches else { return }
        if sounds[name] == nil, let file = Theme.file("sounds/\(name).wav") {
            var sound: SystemSoundID = 0
            AudioServicesCreateSystemSoundID(file as CFURL, &sound)
            sounds[name] = sound
        }
        if let sound = sounds[name] { AudioServicesPlaySystemSound(sound) }
    }
}
