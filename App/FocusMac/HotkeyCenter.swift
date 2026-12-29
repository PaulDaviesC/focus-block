import Foundation
import KeyboardShortcuts

@MainActor
enum HotkeyCenter {
    static func register(model: AppModel) {
        KeyboardShortcuts.onKeyDown(for: .toggleFocus) {
            Task { @MainActor in
                model.toggle()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .terminateFocus) {
            Task { @MainActor in
                model.terminateSession()
            }
        }
    }
}
