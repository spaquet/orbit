import LocalAuthentication
import Observation

/// Requires Face ID, Touch ID or the device passcode on launch and after every return from the background.
@Observable
final class AppLock {
    enum State {
        case locked, failed, passcodeMissing, unlocked
    }

    private(set) var state = State.locked
    /// Content is built only after the first successful unlock of this launch.
    private(set) var hasUnlocked = false
    private var isAuthenticating = false

    var isLocked: Bool { state != .unlocked }

    func lock() {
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
