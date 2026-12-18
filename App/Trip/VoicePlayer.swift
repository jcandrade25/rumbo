import AudioToolbox
import AVFoundation
import RumboKit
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
    private var chime: AVAudioPlayer? // only while it rings
    private var pending: [String] = []
    /// The files of the lines of the game, its sound and then its clip, one at a time; and the one that sounds.
    private var lines = LineQueue<URL>()
    private var linePlayer: AVAudioPlayer?
    /// Which clip of each moment comes next. Unlike the rest, only used on the main thread, where the lines are asked for.
    private var deck = LineDeck()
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

    /// Finds the voice before there is anything to say.
    func prepare() {
        guard !Preferences.muted else { return }
        queue.async { [self] in _ = voice }
    }

    /// `sound` goes first. `urgent` cuts off whatever is being said.
    func say(_ text: String, after sound: String? = nil, urgent: Bool = false) {
        guard !Preferences.muted else { return }
        Diagnostics.log("VOICE \(urgent ? "now" : "next") (\(text.count) letters)")
        inTime { $0.speak(text, after: sound, urgent: urgent) }
    }

    /// Whether a voice of the game says the turns instead of Siri.
    var speaksLines: Bool { !Preferences.voice.isEmpty }

    /// A line of the voice of the game for that moment. `sound` goes first; `urgent` cuts off whatever is being said.
    func line(_ line: VoiceLine, after sound: String?, urgent: Bool = false) {
        guard !Preferences.muted else { return }
        let voice = Preferences.voice, clip = VoiceBook.clip(line, of: voice, deck: &deck)
        Diagnostics.log("VOICE line \(line.rawValue) (\(voice))\(clip == nil ? " none" : "")")
        inTime { $0.play(clip: clip, after: sound, urgent: urgent) }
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
            _ = voice // the first time iOS may take long to find it, and how late this is counts from then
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
        if chime == nil { speakPending() }
    }

    private func play(clip: URL?, after sound: String?, urgent: Bool) {
        // During a call or while Siri speaks, only the sound; while Siri listens, nothing.
        guard session.promptStyle == .normal else {
            if let sound { self.sound(sound) }
            return
        }
        if urgent { hush() }
        guard take() else { return }
        let files = [sound.flatMap { Theme.file("sounds/\($0).wav") }, clip].compactMap { $0 }
        // A line that comes while another sounds waits for it: two never sound at once, and none is lost.
        if let first = lines.add(files, urgent: urgent) { start(first) } else if lines.isIdle { release() }
    }

    /// One file of the lines; when it ends, or if it cannot play, the next one, and after the last the music comes back.
    private func start(_ file: URL) {
        guard let player = try? AVAudioPlayer(contentsOf: file), player.play() else { return next() }
        linePlayer = player
        queue.asyncAfter(deadline: .now() + player.duration + 0.1) { [self] in
            guard linePlayer === player else { return }
            next()
        }
    }

    private func next() {
        linePlayer = nil
        if let file = lines.ended() { start(file) } else { release() }
    }

    private func sound(_ name: String) {
        guard session.promptStyle != .none, take() else { return }
        if !ring(name) { release() }
    }

    private func hush() {
        pending = []
        lines.clear()
        linePlayer?.stop()
        linePlayer = nil
        chime?.stop()
        chime = nil
        if mouth.isSpeaking { mouth.stopSpeaking(at: .immediate) }
    }

    private func ring(_ sound: String) -> Bool {
        guard let file = Theme.file("sounds/\(sound).wav"), let player = try? AVAudioPlayer(contentsOf: file), player.play() else { return false }
        chime = player
        // By its length: the player gives its own notice of the end only to a thread that waits for it, and this one does not.
        queue.asyncAfter(deadline: .now() + player.duration + 0.1) { [self] in
            guard chime === player else { return }
            chime = nil
            settle()
        }
        return true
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
        guard !mouth.isSpeaking, chime == nil, linePlayer == nil, lines.isIdle, pending.isEmpty else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func settle() {
        guard chime == nil else { return }
        if pending.isEmpty { release() } else { speakPending() }
    }
}

extension VoicePlayer: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Diagnostics.log("VOICE said")
        queue.async { self.settle() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        queue.async { self.settle() }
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
