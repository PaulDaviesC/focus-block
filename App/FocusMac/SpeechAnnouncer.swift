import AppKit
import AVFoundation
import FocusCore
import Foundation

protocol UtteranceSpeaking: AnyObject {
    var isSpeaking: Bool { get }
    func stopImmediately()
    /// Returns `false` when speech cannot start, so the caller can fall back to a chime.
    func speak(_ text: String) -> Bool
}

protocol ChimePlaying: AnyObject {
    func play()
}

/// Offline macOS speech. A new announcement interrupts the current one so rapid
/// toggles do not queue a backlog. Failures are ignored; the session continues.
final class SpeechAnnouncer: NSObject, SessionAnnouncing, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let engine: UtteranceSpeaking
    private let chime: ChimePlaying

    init(
        engine: UtteranceSpeaking = SystemSpeechEngine(),
        chime: ChimePlaying = SystemChime()
    ) {
        self.engine = engine
        self.chime = chime
        super.init()
    }

    func announce(_ announcement: SessionAnnouncement) {
        runOnMain { [weak self] in
            self?.announceOnMain(announcement)
        }
    }

    func stop() {
        runOnMain { [weak self] in
            self?.engine.stopImmediately()
        }
    }

    private func announceOnMain(_ announcement: SessionAnnouncement) {
        engine.stopImmediately()
        if !engine.speak(announcement.spokenText) {
            chime.play()
        }
    }

    private func runOnMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

final class SystemSpeechEngine: NSObject, UtteranceSpeaking, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool {
        synthesizer.isSpeaking
    }

    func stopImmediately() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    func speak(_ text: String) -> Bool {
        guard let voice = preferredVoice() else { return false }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
        return true
    }

    private func preferredVoice() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(language: "en-US")
            ?? AVSpeechSynthesisVoice.speechVoices().first
    }
}

final class SystemChime: ChimePlaying {
    func play() {
        NSSound(named: "Tink")?.play()
    }
}
