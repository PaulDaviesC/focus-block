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

protocol SpeechSynthesizerControlling: AnyObject {
    var isSpeaking: Bool { get }
    func stopSpeakingImmediately()
    func speak(_ utterance: AVSpeechUtterance)
}

protocol SpeechPlaybackListener: AnyObject {
    func speechDidStart(_ utterance: AVSpeechUtterance)
    func speechDidEnd(_ utterance: AVSpeechUtterance)
}

protocol SpeechPlayback: AnyObject {
    var isSpeaking: Bool { get }
    var listener: SpeechPlaybackListener? { get set }
    func stopImmediately()
    func speak(_ utterance: AVSpeechUtterance)
}

/// Offline macOS speech. A new announcement interrupts the current one so rapid
/// toggles do not queue a backlog. Failures are ignored; the session continues.
final class SpeechAnnouncer: NSObject, SessionAnnouncing, @unchecked Sendable {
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
        if !engine.speak(announcement.spokenText) {
            chime.play()
        }
    }

    private func runOnMain(_ work: @escaping @Sendable () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

final class AVFoundationSpeechPlayback: NSObject, SpeechPlayback, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    weak var listener: SpeechPlaybackListener?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool {
        synthesizer.isSpeaking
    }

    func stopImmediately() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    func speak(_ utterance: AVSpeechUtterance) {
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        listener?.speechDidStart(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        listener?.speechDidEnd(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        listener?.speechDidEnd(utterance)
    }
}

/// Keeps only the latest utterance. `stopSpeaking` is a no-op on this Mac until
/// speech actually starts, so a stale utterance is also stopped in `speechDidStart`.
final class LiveSpeechSynthesizer: SpeechSynthesizerControlling, SpeechPlaybackListener, @unchecked Sendable {
    private let playback: SpeechPlayback
    private var desired: AVSpeechUtterance?
    private var current: AVSpeechUtterance?
    private var busy = false

    init(playback: SpeechPlayback = AVFoundationSpeechPlayback()) {
        self.playback = playback
        playback.listener = self
    }

    var isSpeaking: Bool {
        playback.isSpeaking || busy
    }

    func stopSpeakingImmediately() {
        desired = nil
        playback.stopImmediately()
    }

    func speak(_ utterance: AVSpeechUtterance) {
        desired = utterance
        if busy {
            playback.stopImmediately()
        } else {
            playDesired()
        }
    }

    func speechDidStart(_ utterance: AVSpeechUtterance) {
        if utterance !== current || desired !== current {
            playback.stopImmediately()
        }
    }

    func speechDidEnd(_ utterance: AVSpeechUtterance) {
        busy = false
        current = nil
        if let desired, desired !== utterance {
            playDesired()
        } else if desired === utterance {
            desired = nil
        }
    }

    private func playDesired() {
        guard let desired else {
            busy = false
            return
        }
        current = desired
        busy = true
        playback.speak(desired)
    }
}

final class SystemSpeechEngine: UtteranceSpeaking, @unchecked Sendable {
    private let synthesizer: SpeechSynthesizerControlling

    init(synthesizer: SpeechSynthesizerControlling = LiveSpeechSynthesizer()) {
        self.synthesizer = synthesizer
    }

    var isSpeaking: Bool {
        synthesizer.isSpeaking
    }

    func stopImmediately() {
        synthesizer.stopSpeakingImmediately()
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
