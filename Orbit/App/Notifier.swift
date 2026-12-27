import Observation
import UserNotifications

/// Local alerts with generic text. Names, groups and content never reach the system.
@Observable
final class Notifier: NSObject {
    /// The person's answer to the system prompt for notifications.
    enum Access {
        case notAsked, allowed, denied
    }

    /// Where a tapped alert leads. Checked again before anything opens.
    struct Target: Equatable {
        let profile: UUID
        /// Nil for Activity.
        let thread: UUID?
    }

    private(set) var access = Access.notAsked
    var opened: Target?
    /// Threads with an alert that nobody has read yet, so a busy group alerts once.
    @ObservationIgnored private var announced: Set<UUID> = []
    /// Runs every change to alerts and the badge, in order.
    ///
    /// - Important: Keep these calls off the main thread. Removing alerts waits for a reply from the system's notification
    ///   service, and the app freezes for as long as that service is busy. Keep the queue serial too, or an alert could be
    ///   posted after the call that clears it.
    @ObservationIgnored private let queue = DispatchQueue(label: "notifier", qos: .userInitiated)

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        Task { await refresh() }
    }

    /// Reads the current permission, which can change in Settings at any time.
    func refresh() async {
        access = switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    /// Shows the system prompt the first time and updates ``access``.
    func request() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refresh()
    }

    /// Shows a generic local alert.
    ///
    /// - Parameters:
    ///   - alert: What happened. Its text never names a person or a group.
    ///   - profile: The local profile that received it. A tap is ignored once another profile is active.
    ///   - badge: The number of pending items for the app icon.
    func post(_ alert: Alert, profile: UUID, badge: Int) {
        let (title, thread): (String, UUID?) = switch alert {
        case .interaction: (String(localized: "New interaction"), nil)
        case .message(let thread): (String(localized: "New message"), thread)
        case .groupMessage(let thread): (String(localized: "New group message"), thread)
        case .groupActivity: (String(localized: "New group activity"), nil)
        case .accessRequest: (String(localized: "New access request"), nil)
        case .report: (String(localized: "New group report"), nil)
        }
        setBadge(badge)
        if case .groupMessage(let thread) = alert, !announced.insert(thread).inserted { return }
        queue.async {
            let content = UNMutableNotificationContent()
            content.title = title
            content.sound = .default
            content.badge = badge as NSNumber
            content.threadIdentifier = thread?.uuidString ?? "activity"
            content.userInfo = ["profile": profile.uuidString, "thread": thread?.uuidString ?? ""]
            // One alert per conversation. A newer one replaces it.
            let request = UNNotificationRequest(identifier: thread?.uuidString ?? "activity", content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }

    /// Removes the alert of a conversation, or of Activity when `thread` is nil.
    func clear(_ thread: UUID?, badge: Int) {
        if let thread { announced.remove(thread) }
        let id = [thread?.uuidString ?? "activity"]
        queue.async {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: id)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: id)
        }
        setBadge(badge)
    }

    /// Removes every alert and the badge, such as when another profile becomes active.
    func clearAll() {
        announced = []
        opened = nil
        queue.async {
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        }
        setBadge(0)
    }

    /// Updates the number on the app icon without showing an alert.
    func setBadge(_ count: Int) {
        queue.async { UNUserNotificationCenter.current().setBadgeCount(count) }
    }
}

/// The system can call these methods outside the main actor. They are `nonisolated` and move only the parsed target to it.
extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let profile = (info["profile"] as? String).flatMap(UUID.init(uuidString:)) {
            let target = Target(profile: profile, thread: (info["thread"] as? String).flatMap(UUID.init(uuidString:)))
            Task { @MainActor in self.opened = target }
        }
        completionHandler()
    }
}
