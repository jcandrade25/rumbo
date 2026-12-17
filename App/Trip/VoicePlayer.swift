import AudioToolbox
import AVFoundation
import UIKit

/// Speaks the directions over the music. It holds the sound only while it speaks, so the music comes back by itself.
///
/// All of it happens on a thread of its own: iOS can take seconds to hand over the sound or to find its voice, and has been
/// seen not to come back at all. On the main thread that stops the map, and iOS closes an app that keeps the car waiting.
final class VoicePlayer: NSObject, @unchecked Sendable {
    static let shared = VoicePlayer()

    /// What is below is only used from here.
    private let queue = DispatchQueue(label: "voice", qos: .userInitiated)
    private let session = AVAudioSession.sharedInstance()
    private var chime: AVAudioPlayer?
    private var pending: [String] = []
    private lazy var mouth: AVSpeechSynthesizer = {
        let mouth = AVSpeechSynthesizer()
        mouth.delegate = self
        return mouth
    }()
    private lazy var voice: AVSpeechSynthesisVoice? = {
        let wanted = ["es-CO", "es-MX", "es-US", "es-419", "es-AR", "es-CL", "es-ES"]
        func rank(_ v: AVSpeechSynthesisVoice) -> Int { v.quality.rawValue * 10 - (wanted.firstIndex(of: v.language) ?? 9) }
        return AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("es") && !$0.voiceTraits.contains(.isNoveltyVoice) }.max { rank($0) < rank($1) }
    }()

    override init() {
        super.init()
        // As voice prompts, iOS also says when not to speak: see `promptStyle`.
        queue.async { [session] in
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        }
    }

    /// `sound` goes first. `urgent` cuts off whatever is being said.
    func say(_ text: String, after sound: String? = nil, urgent: Bool = false) {
        guard !Preferences.muted else { return }
        Diagnostics.log("VOICE \(urgent ? "now" : "next") (\(text.count) letters)")
        inTime { $0.speak(text, after: sound, urgent: urgent) }
    }

    /// Only a sound.
    func play(_ sound: String) {
        guard !Preferences.muted else { return }
        inTime { $0.sound(sound) }
    }

    func stop() {
        queue.async { [self] in
            hush()
            release()
        }
    }

    /// When the sound has kept iOS busy, what was to be said in the meantime is no longer true.
    private func inTime(_ action: @escaping @Sendable (VoicePlayer) -> Void) {
        let asked = Date()
        queue.async { [self] in
            let late = -asked.timeIntervalSinceNow
            if late < 4 { action(self) } else { Diagnostics.log("VOICE \(Int(late)) s late, not said") }
        }
    }

    // MARK: On the thread of the voice

    private func speak(_ text: String, after sound: String?, urgent: Bool) {
        // During a call or while Siri speaks, only the sound; while Siri listens, nothing.
        guard session.promptStyle == .normal else {
            if let sound { self.sound(sound) }
            return
        }
        if urgent { hush() }
        guard take() else { return }
        pending.append(text)
        if let sound, !mouth.isSpeaking, ring(sound) { return }
        if chime?.isPlaying != true { speakPending() }
    }

    private func sound(_ name: String) {
        guard session.promptStyle != .none, take() else { return }
        if !ring(name) { release() }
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
        queue.async { [self] in
            if pending.isEmpty { release() } else { speakPending() }
        }
    }
}

extension VoicePlayer: AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { settle() }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { settle() }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { settle() }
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
