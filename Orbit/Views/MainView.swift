import SwiftUI

/// The four tabs. Each shows related panes side by side when there is room.
struct MainView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.isSceneCaptured) private var isCaptured
    @State private var router = Router()

    var body: some View {
        if let account = model.account {
            tabs(account)
                .environment(account)
                .environment(router)
                .sheet(item: $router.sheet) { sheet in
                    SheetContent(sheet: sheet).environment(account).environment(router)
                }
                .onChange(of: account.localID) { router.reset() }
                .onChange(of: openThread) { old, new in
                    // !!!: Workaround. End the visit when the selection changes, never in the chat's `onDisappear`. Folding or
                    // resizing rebuilds the chat view, and a message being read would then vanish without the person leaving.
                    if let old { account.conversation(old).endVisit() }
                    if let new { account.lookUpThread(new) }
                }
                .onChange(of: isWatching ? openThread : nil, initial: true) { _, thread in
                    account.visibleThread = thread
                    if let thread { account.markRead(thread) }
                }
                .onChange(of: isWatching && router.tab == .activity, initial: true) { _, isVisible in
                    account.isActivityVisible = isVisible
                    if isVisible { account.activitySeen() }
                }
                .onChange(of: model.notifier.opened, initial: true) { _, target in open(target, in: account) }
                .onDisappear {
                    if let openThread { account.conversation(openThread).endVisit() }
                }
        } else {
            ContentUnavailableView {
                Label("Profile unavailable", systemImage: "lock")
            } description: {
                Text("Orbit couldn’t open this profile. Nothing was erased. Restart your device and try again.")
            } actions: {
                ForEach(model.profiles) { profile in
                    Button("Open \(profile.card.name)") { model.select(profile.id) }.secondaryAction()
                }
            }
        }
    }

    private var openThread: UUID? { model.account.flatMap(router.openThread) }

    /// Whether someone can currently see the selected tab.
    private var isWatching: Bool { phase == .active && !model.lock.isLocked && !isCaptured && !router.isCovered }

    @ViewBuilder
    private func tabs(_ account: Account) -> some View {
        let tabs = TabView(selection: $router.tab) {
            Tab("People", systemImage: "person.2", value: Router.Tab.people) { PeopleView() }
            Tab("Chats", systemImage: "bubble.left.and.bubble.right", value: Router.Tab.chats) { ChatsView() }
                .badge(account.state.unread.count)
            Tab("Activity", systemImage: "bell", value: Router.Tab.activity) { ActivityView() }
                // An empty badge draws a dot. VoiceOver reads the value instead.
                .badge(account.hasActivity ? Text(verbatim: " ") : nil)
                .accessibilityValue(account.hasActivity ? Text("New activity") : Text(verbatim: ""))
            Tab("Profile", systemImage: "person.crop.circle", value: Router.Tab.profile) { MyProfilesView() }
        }
        // The tab bar stays at the bottom of iPhone Duo in both postures. The device type never changes while Orbit runs, so
        // this choice can't rebuild the tabs.
        if UIDevice.current.userInterfaceIdiom == .phone {
            tabs.tabViewStyle(.tabBarOnly)
        } else {
            tabs.tabViewStyle(.sidebarAdaptable)
        }
    }

    /// Follows a tapped alert only within the active profile and only while its target still exists.
    private func open(_ target: Notifier.Target?, in account: Account) {
        guard let target else { return }
        model.notifier.opened = nil
        guard target.profile == account.localID else { return }
        guard let thread = target.thread else {
            router.sheet = nil
            router.tab = .activity
            return
        }
        if let person = account.state.people.values.first(where: { $0.thread == thread }) {
            router.open(.person(person.id))
        } else if let group = account.state.groups.values.first(where: { $0.thread == thread }) {
            router.open(.group(group.id))
        }
    }
}

private struct SheetContent: View {
    let sheet: Router.Sheet

    var body: some View {
        switch sheet {
        case .createProfile: ProfileEditor(isNew: true)
        case .editProfile: ProfileEditor(isNew: false)
        case .newConversation: NewConversationView()
        case .newGroup: GroupEditor()
        case .joinGroup: JoinGroupView()
        case .mesh: NavigationStack { MeshStatusView().closeButton() }
        }
    }
}
