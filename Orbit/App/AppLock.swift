import LocalAuthentication
import Observation

/// Requires Face ID, Touch ID or the device passcode on launch and after every return from the background.
@Observable
final class AppLock {
    /// What the cover shows while Orbit can't be opened.
    enum State {
        case locked, failed, passcodeMissing, unlocked
    }

    private(set) var state = State.locked
    /// Content is built only after the first successful unlock of this launch.
    private(set) var hasUnlocked = false
    private var isAuthenticating = false

    var isLocked: Bool { state != .unlocked }

    /// Requires authentication again. Called when every window has left the foreground.
    func lock() {
        // !!!: Workaround. Keep this guard. The system passcode screen can move Orbit out of the foreground, and locking
        // again at that moment would restart the prompt it belongs to.
        guard !isAuthenticating else { return }
        state = .locked
    }

    /// Setup itself has nothing to protect, so finishing it starts an unlocked session.
    func unlockAfterSetup() {
        state = .unlocked
        hasUnlocked = true
    }

    /// Prompts once when Orbit appears. After a failure, the person taps Try again.
    func authenticateIfNeeded() async {
        if state == .locked || state == .passcodeMissing { await authenticate() }
    }

    /// Shows the system prompt and updates ``state`` with the result. Does nothing while a prompt is already visible.
    func authenticate() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            state = error?.code == LAError.passcodeNotSet.rawValue ? .passcodeMissing : .failed
            return
        }
        let success = try? await context.evaluatePolicy(
            .deviceOwnerAuthentication, localizedReason: String(localized: "Unlock your profiles and chats."))
        if success == true { unlockAfterSetup() } else { state = .failed }
    }
}
