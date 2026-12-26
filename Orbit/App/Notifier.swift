import Observation
import UserNotifications

/// Local alerts with generic text. Names, groups and content never reach the system.
@Observable
final class Notifier: NSObject {
    enum Access {
        case notAsked, allowed, denied
    }

    private(set) var access = Access.notAsked

    override init() {
        super.init()
        Task { await refresh() }
    }

    func refresh() async {
        access = switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func request() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refresh()
    }
}
