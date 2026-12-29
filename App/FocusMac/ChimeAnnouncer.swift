import AppKit
import FocusCore
import Foundation

protocol ChimePlaying: AnyObject {
    func play(named name: String)
    func stop()
}

/// Plays a short built-in macOS chime for each session change. A new cue stops
/// the current one so rapid toggles do not stack. Missing sounds are ignored.
final class ChimeAnnouncer: NSObject, SessionAnnouncing, @unchecked Sendable {
    private let player: ChimePlaying

    init(player: ChimePlaying = SystemChimePlayer()) {
        self.player = player
        super.init()
    }

    func announce(_ announcement: SessionAnnouncement) {
        runOnMain { [weak self] in
            guard let self else { return }
            self.player.stop()
            self.player.play(named: announcement.chimeSoundName)
        }
    }

    func stop() {
        runOnMain { [weak self] in
            self?.player.stop()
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

final class SystemChimePlayer: ChimePlaying, @unchecked Sendable {
    private var current: NSSound?

    func play(named name: String) {
        current?.stop()
        guard let sound = NSSound(named: NSSound.Name(name)) else { return }
        current = sound
        sound.play()
    }

    func stop() {
        current?.stop()
        current = nil
    }
}
