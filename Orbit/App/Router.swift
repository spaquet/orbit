import Observation
import SwiftUI

/// Navigation of one window. It lives above the adaptive layout, so folding or resizing keeps every selection and draft.
@Observable
final class Router {
    /// The four tabs of ``MainView``.
    enum Tab: Hashable {
        case people, chats, activity, profile
    }

    /// A conversation that can be selected.
    enum Chat: Hashable {
        case person(ProfileID), group(GroupID)
    }

    /// A settings page beside the list of profiles.
    enum Setting: Hashable {
        case notifications, privacy, mesh, blocked
    }

    /// The sheet shown above every tab.
    enum Sheet: Hashable, Identifiable {
        case createProfile, editProfile, newConversation, newGroup, joinGroup, mesh
        var id: Self { self }
    }

    var tab = Tab.people
    var sheet: Sheet?

    var person: ProfileID? { didSet { Self.follow(person != nil, &peopleColumn) } }
    var chat: Chat? {
        didSet {
            chatPath = []
            if chat != oldValue { showsGroupAccess = false }
            Self.follow(chat != nil, &chatColumn)
        }
    }
    var activity: ProfileID? { didSet { Self.follow(activity != nil, &activityColumn) } }
    var setting: Setting? { didSet { Self.follow(setting != nil, &settingColumn) } }

    /// The column shown when only one fits. Going back also clears the selection.
    ///
    /// - Important: Each selection and its column update each other in `didSet`. Keep the comparisons in both directions,
    ///   because they are what ends the cycle.
    var peopleColumn = NavigationSplitViewColumn.sidebar { didSet { if peopleColumn == .sidebar, person != nil { person = nil } } }
    var chatColumn = NavigationSplitViewColumn.sidebar { didSet { if chatColumn == .sidebar, chat != nil { chat = nil } } }
    var activityColumn = NavigationSplitViewColumn.sidebar { didSet { if activityColumn == .sidebar, activity != nil { activity = nil } } }
    var settingColumn = NavigationSplitViewColumn.sidebar { didSet { if settingColumn == .sidebar, setting != nil { setting = nil } } }

    /// Profiles opened from a conversation.
    var chatPath: [ProfileID] = []
    var showsGroupAccess = false
    /// Unsent text, kept in memory only.
    var drafts: [UUID: String] = [:]
    /// Lifetime chosen for the next message, when it differs from the profile's default.
    var lifetimes: [UUID: Bool] = [:]

    /// Sheets currently above a conversation or Activity. See ``SwiftUICore/View/coversChat(_:)``.
    var covers: Set<UUID> = []
    /// Whether a sheet hides the selected tab, so nothing below it can be read.
    var isCovered: Bool { sheet != nil || !covers.isEmpty }

    private static func follow(_ hasSelection: Bool, _ column: inout NavigationSplitViewColumn) {
        let target: NavigationSplitViewColumn = hasSelection ? .detail : .sidebar
        if column != target { column = target }
    }

    /// Shows a conversation and closes any sheet above it.
    func open(_ chat: Chat) {
        sheet = nil
        self.chat = chat
        tab = .chats
    }

    /// Leaves every view of a profile that was removed or blocked.
    func close(_ id: ProfileID) {
        if person == id { person = nil }
        if activity == id { activity = nil }
        chatPath = []
        if chat == .person(id) { chat = nil }
    }

    /// Leaves the view of a group that was left or deleted.
    func closeGroup(_ id: GroupID) {
        showsGroupAccess = false
        if chat == .group(id) { chat = nil }
    }

    /// Forgets the previous profile's selections. The current tab stays.
    func reset() {
        sheet = nil
        person = nil
        chat = nil
        activity = nil
        drafts = [:]
        lifetimes = [:]
    }

    /// The conversation on screen in this window.
    func openThread(in account: Account) -> UUID? {
        guard tab == .chats, chatPath.isEmpty else { return nil }
        return switch chat {
        case .person(let id): account.state.people[id]?.thread
        case .group(let id): account.state.groups[id]?.thread
        case nil: nil
        }
    }
}
