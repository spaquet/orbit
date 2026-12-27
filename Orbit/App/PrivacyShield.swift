import SwiftUI
import UIKit

/// Covers every window above sheets and alerts while Orbit is locked, inactive or being captured.
///
/// iOS reports a still screenshot only after it happened, so this cannot prevent one.
final class PrivacyShield {
    private let lock: AppLock
    /// Setup shows system prompts before there is anything to hide.
    private let hasProfiles: () -> Bool
    private var covers: [ObjectIdentifier: CoverWindow] = [:]

    /// Starts covering windows as their scenes connect.
    ///
    /// - Parameters:
    ///   - lock: The lock that decides whether content may be visible.
    ///   - hasProfiles: Whether setup is complete. Until then, nothing is covered.
    init(lock: AppLock, hasProfiles: @escaping () -> Bool) {
        self.lock = lock
        self.hasProfiles = hasProfiles
        let center = NotificationCenter.default
        observe(center, UIScene.willConnectNotification) { $0.attach($1) }
        observe(center, UIScene.didDisconnectNotification) { $0.covers[ObjectIdentifier($1)] = nil }
        observe(center, UIScene.willDeactivateNotification) { $0.update($1, isActive: false) }
        observe(center, UIScene.didActivateNotification) { $0.update($1, isActive: true) }
        observe(center, UIScene.didEnterBackgroundNotification) { shield, _ in
            let isVisible = UIApplication.shared.connectedScenes.contains {
                $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
            }
            if !isVisible { shield.lock.lock() }
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor @Sendable (PrivacyShield, UIWindowScene) -> Void) {
        // !!!: Workaround. Keep `queue: nil` with `assumeIsolated`. UIKit posts scene notifications on the main thread, so the
        // cover appears before iOS takes the app switcher snapshot. A `Task` or an operation queue would run too late.
        center.addObserver(forName: name, object: nil, queue: nil) { [weak self] notification in
            let scene = notification.object as? UIWindowScene
            MainActor.assumeIsolated {
                if let self, let scene { action(self, scene) }
            }
        }
    }

    private func attach(_ scene: UIWindowScene) {
        guard covers[ObjectIdentifier(scene)] == nil else { return }
        covers[ObjectIdentifier(scene)] = CoverWindow(scene: scene, lock: lock, hasProfiles: hasProfiles)
    }

    private func update(_ scene: UIWindowScene, isActive: Bool) {
        attach(scene)
        covers[ObjectIdentifier(scene)]?.status.isActive = isActive
    }
}

@Observable
private final class CoverStatus {
    var isActive = false
    var isCaptured = false
}

private final class CoverWindow: UIWindow {
    let status = CoverStatus()
    private let lock: AppLock
    private let hasProfiles: () -> Bool

    init(scene: UIWindowScene, lock: AppLock, hasProfiles: @escaping () -> Bool) {
        self.lock = lock
        self.hasProfiles = hasProfiles
        super.init(windowScene: scene)
        // !!!: Workaround. A window of its own is the only way to cover sheets, alerts and menus. A SwiftUI overlay stays below them.
        windowLevel = .alert + 1
        rootViewController = UIHostingController(rootView: CoverView(lock: lock, status: status))
        status.isActive = scene.activationState == .foregroundActive
        status.isCaptured = scene.traitCollection.sceneCaptureState == .active
        scene.registerForTraitChanges([UITraitSceneCaptureState.self]) { [weak self] (scene: UIWindowScene, _) in
            self?.status.isCaptured = scene.traitCollection.sceneCaptureState == .active
        }
        track()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Re-evaluates visibility whenever an observed value changes.
    private func track() {
        let isCovered = withObservationTracking {
            // !!!: Read every value before combining them. `||` skips the rest once one is true, and a skipped value isn't
            // observed. While locked, Orbit would miss becoming active and never show the unlock prompt.
            let (isCaptured, isActive, isLocked) = (status.isCaptured, status.isActive, lock.isLocked)
            return isCaptured || (hasProfiles() && (isLocked || !isActive))
        } onChange: { [weak self] in
            // !!!: Workaround. `onChange` runs once and before the new value is stored, so read again in the next turn.
            Task { @MainActor in self?.track() }
        }
        // !!!: Workaround. The keyboard has its own window above this one and would keep showing a draft and its suggestions.
        if isCovered, isHidden { windowScene?.windows.forEach { $0.endEditing(true) } }
        isHidden = !isCovered
        if isCovered, status.isActive, !status.isCaptured, lock.isLocked {
            Task { [weak self] in
                // !!!: Workaround. iOS gives Orbit the keyboard about 0.3 seconds after it becomes active. If the system passcode
                // screen is already open by then, it stays visible but receives no typing.
                try? await Task.sleep(for: .milliseconds(600))
                guard let self, status.isActive else { return }
                await lock.authenticateIfNeeded()
            }
        }
    }
}

private struct CoverView: View {
    let lock: AppLock
    let status: CoverStatus
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 14) {
            if status.isCaptured {
                message("eye.slash", "Content hidden", "Stop recording, sharing or mirroring your screen to return to Orbit.")
            } else if !status.isActive {
                Image(.orbitMark).resizable().scaledToFit().frame(width: 96)
                Text("Orbit").font(.title2.bold())
            } else {
                switch lock.state {
                case .locked, .unlocked:
                    message("lock", "Orbit is locked", "Use Face ID, Touch ID or your device passcode to continue.")
                    button("Unlock", action: unlock)
                case .failed:
                    message("lock", "Unlock failed", "Try again with biometrics or your device passcode.")
                    button("Try again", action: unlock)
                case .passcodeMissing:
                    message("lock", "Set a passcode", "Set a device passcode in Settings before opening Orbit.")
                    button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                }
            }
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.mist).ignoresSafeArea())
    }

    private func unlock() {
        Task {
            // !!!: Workaround. The tap gives this window the keyboard. If that happens after the system passcode screen opens, the
            // screen receives no typing.
            try? await Task.sleep(for: .milliseconds(200))
            await lock.authenticate()
        }
    }

    @ViewBuilder
    private func message(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        Image(systemName: symbol).font(.system(size: 44)).foregroundStyle(.primary).accessibilityHidden(true)
        Text(title).font(.title2.bold())
        Text(detail).foregroundStyle(Color(.slate))
    }

    private func button(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, action: action).primaryAction().frame(maxWidth: 310).padding(.top, 8)
    }
}
