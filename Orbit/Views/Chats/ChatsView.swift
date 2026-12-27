import SwiftUI

/// Direct and group conversations, with the selected one beside the list when there is room.
struct ChatsView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.chatColumn) {
            CardList(selection: $router.chat) {
                if !account.groups.isEmpty {
                    Section {
                        ForEach(account.groups) { group in
                            NavigationLink(value: Router.Chat.group(group.id)) {
                                GroupRow(
                                    summary: group.summary, detail: group.isActive ? nil : "No longer in group",
                                    showsAbout: group.isActive, thread: group.thread)
                            }
                            .selectableRow(router.chat == .group(group.id))
                        }
                    } header: {
                        SectionHeading("Groups")
                    }
                }
                if !account.chats.isEmpty {
                    Section {
                        ForEach(account.chats) { person in
                            NavigationLink(value: Router.Chat.person(person.id)) { row(person) }
                                .selectableRow(router.chat == .person(person.id))
                        }
                    } header: {
                        SectionHeading("Messages")
                    }
                }
                if !account.chats.isEmpty || !account.groups.isEmpty {
                    Section { Button("Create group", systemImage: "plus") { router.sheet = .newGroup }.softAction().bareRow() }
                }
            }
            .listStyle(.insetGrouped)
            .orbitForm()
            .overlay {
                if account.chats.isEmpty, account.groups.isEmpty {
                    ContentUnavailableView {
                        Label("No chats yet", systemImage: "bubble.left")
                    } description: {
                        Text("Meet people nearby or create a group.")
                    } actions: {
                        Button("Create group") { router.sheet = .newGroup }.secondaryAction()
                    }
                }
            }
            .navigationTitle("Chats")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Join a group", systemImage: "qrcode") { router.sheet = .joinGroup }
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) {
                    Button("New conversation", systemImage: "square.and.pencil") { router.sheet = .newConversation }
                }
            }
        } detail: {
            NavigationStack(path: $router.chatPath) {
                detail.navigationDestination(for: Router.ChatPage.self) { ChatPageView(page: $0) }
            }
            .id(router.chatStack)
            // !!!: Workaround. Keep the inspector outside the conversation's navigation stack, and empty without room for it.
            // Attached to the conversation, SwiftUI put its toolbar in the conversation's bar, where it replaced the group's name.
            .inspector(isPresented: Binding { router.showsGroupAccess && router.hasRoomBesideChat } set: { router.showsGroupAccess = $0 }) {
                if router.hasRoomBesideChat, case .group(let id) = router.chat {
                    NavigationStack(path: $router.accessPath) {
                        GroupAccessView(id: id, isBesideChat: true)
                            .navigationDestination(for: Router.ChatPage.self) { ChatPageView(page: $0) }
                    }
                    .environment(model)
                    .environment(account)
                    .environment(router)
                    .inspectorColumnWidth(min: 300, ideal: 386, max: 420)
                }
            }
        }
        .onChange(of: width, initial: true) { _, width in router.hasRoomBesideChat = width == .regular }
        .onChange(of: hasLostGroup) { _, isLost in if isLost { router.closeGroupAccess() } }
    }

    /// Whether the selected group can no longer be read, so its pages must close.
    private var hasLostGroup: Bool {
        guard case .group(let id) = router.chat else { return false }
        return account.state.groups[id]?.isActive != true
    }

    @ViewBuilder
    private var detail: some View {
        switch router.chat {
        case .person(let id): PersonChatView(id: id).id(id)
        case .group(let id): GroupChatView(id: id).id(id)
        case nil: ContentUnavailableView("No selection", systemImage: "bubble.left", description: Text("Select a conversation."))
        }
    }

    private func row(_ person: Person) -> some View {
        HStack(spacing: 13) {
            Avatar(photo: account.photo(of: person.id), isLive: account.live[person.id]?.hops == 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.card.name).fontWeight(.semibold).lineLimit(1)
                Group {
                    if person.connection == .ended { Text("Connection ended") } else { ChatPreview(thread: person.thread) }
                }
                .font(.subheadline)
                .foregroundStyle(Color(.slate))
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            if account.state.unread.contains(person.thread) { UnreadMark() }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A page opened from a conversation or from Group access.
struct ChatPageView: View {
    let page: Router.ChatPage
    @Environment(Account.self) private var account

    var body: some View {
        switch page {
        case .profile(let id): ProfileDetailView(id: id)
        case .groupAccess(let id): GroupAccessView(id: id, isBesideChat: false)
        case .members(let id): MembersView(id: id)
        case .bannedPeople(let id): BannedPeopleView(id: id)
        case .messagePrivacy(let id): MessagePrivacyView(group: account.state.groups[id]?.summary)
        }
    }
}

/// The latest message. Ephemeral text never appears here.
struct ChatPreview: View {
    let thread: UUID
    @Environment(Account.self) private var account

    var body: some View {
        let last = account.conversation(thread).messages.last { $0.author.map { !account.isBlocked($0.id) } ?? true }
        if let last {
            Text(last.isEphemeral ? String(localized: "Ephemeral message") : last.text.replacing("\n", with: " "))
        } else {
            Text("Start a conversation")
        }
    }
}

/// Marks a conversation with unread messages.
struct UnreadMark: View {
    var body: some View {
        Circle().fill(Color(.cobalt)).frame(width: 11, height: 11).accessibilityLabel("Unread")
    }
}

/// Lists approved connections only, saved or not. Also leads to a new group.
struct NewConversationView: View {
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        let people = account.chats.filter(\.isConnected)
        NavigationStack {
            CardForm {
                Section {
                    ForEach(people) { person in
                        Button { router.open(.person(person.id)) } label: {
                            PersonRow(id: person.id, name: person.card.name).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    if people.isEmpty { Text("Connect with someone in People to start a chat.") }
                }
                Section { Button("Create group") { router.sheet = .newGroup }.primaryAction().bareRow() }
            }
            .orbitForm()
            .navigationTitle("New conversation")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
    }
}
