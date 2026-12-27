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

    /// A page opened from a conversation or from Group access.
    enum ChatPage: Hashable {
        case profile(ProfileID), groupAccess(GroupID), members(GroupID), bannedPeople(GroupID), messagePrivacy(GroupID)
    }

    /// What an item in Activity leads to.
    enum ActivityItem: Hashable {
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
            closeChatPages()
            if chat != oldValue { closeGroupAccess() }
            Self.follow(chat != nil, &chatColumn)
        }
    }
    var activity: ActivityItem? {
        didSet {
            activityPath = []
            Self.follow(activity != nil, &activityColumn)
        }
    }
    var setting: Setting? { didSet { Self.follow(setting != nil, &settingColumn) } }

    /// The column shown when only one fits. Going back also clears the selection.
    ///
    /// - Important: Each selection and its column update each other in `didSet`. Keep the comparisons in both directions,
    ///   because they are what ends the cycle.
    var peopleColumn = NavigationSplitViewColumn.sidebar { didSet { if peopleColumn == .sidebar, person != nil { person = nil } } }
    var chatColumn = NavigationSplitViewColumn.sidebar {
        didSet {
            guard chatColumn == .sidebar, chat != nil else { return }
            // !!!: Workaround. SwiftUI also reports the list when Back only closes a page above the conversation, before it
            // updates `chatPath`. Clearing the selection then would skip the conversation and return to the list.
            if chatPath.isEmpty { chat = nil } else { chatColumn = .detail }
        }
    }
    var activityColumn = NavigationSplitViewColumn.sidebar {
        didSet {
            guard activityColumn == .sidebar, activity != nil else { return }
            // !!!: Workaround. See `chatColumn`.
            if activityPath.isEmpty { activity = nil } else { activityColumn = .detail }
        }
    }
    var settingColumn = NavigationSplitViewColumn.sidebar { didSet { if settingColumn == .sidebar, setting != nil { setting = nil } } }

    /// Pages opened from a group in Activity, above its Group access.
    var activityPath: [ChatPage] = []
    /// Pages opened from a conversation, above it.
    var chatPath: [ChatPage] = []
    /// Identifies the navigation stack of the conversation. See ``closeChatPages()``.
    private(set) var chatStack = 0
    /// Whether Group access is open beside the conversation. Without room there, it is a page in ``chatPath``.
    var showsGroupAccess = false
    /// Pages opened inside Group access while it is beside the conversation.
    var accessPath: [ChatPage] = []
    /// Whether Group access fits beside the conversation. Folding or resizing moves its open pages to the other place.
    var hasRoomBesideChat = false {
        didSet {
            guard hasRoomBesideChat != oldValue else { return }
            if hasRoomBesideChat, case .groupAccess = chatPath.first {
                accessPath = Array(chatPath.dropFirst())
                chatPath = []
                showsGroupAccess = true
            } else if !hasRoomBesideChat, showsGroupAccess, case .group(let id) = chat {
                chatPath = [.groupAccess(id)] + accessPath
                showsGroupAccess = false
                accessPath = []
            }
        }
    }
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

    /// Opens Group access of the selected group, or closes it when it is already beside the conversation.
    func toggleGroupAccess(_ id: GroupID) {
        guard hasRoomBesideChat else { return chatPath = [.groupAccess(id)] }
        accessPath = []
        showsGroupAccess.toggle()
    }

    /// Returns to the conversation from Group access and the pages it opened.
    func closeGroupAccess() {
        showsGroupAccess = false
        accessPath = []
        if case .groupAccess = chatPath.first { closeChatPages() }
    }

    /// Closes the pages above the conversation.
    ///
    /// - Important: Workaround. Always close them through this method. On a narrow screen, SwiftUI keeps showing a page after code
    ///   empties the path, so the stack is replaced. Otherwise Orbit would treat the hidden conversation as visible, and mark its
    ///   messages as read.
    private func closeChatPages() {
        guard !chatPath.isEmpty else { return }
        chatPath = []
        chatStack += 1
    }

    /// Leaves every view of a profile that was removed or blocked.
    func close(_ id: ProfileID) {
        if person == id { person = nil }
        if activity == .person(id) { activity = nil }
        closeChatPages()
        if chat == .person(id) { chat = nil }
    }

    /// Leaves the view of a group that was left or deleted.
    func closeGroup(_ id: GroupID) {
        closeGroupAccess()
        if chat == .group(id) { chat = nil }
        if activity == .group(id) { activity = nil }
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
