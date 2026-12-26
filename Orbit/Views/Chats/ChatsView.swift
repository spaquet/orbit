import SwiftUI

/// Direct and group conversations, with the selected one beside the list when there is room.
struct ChatsView: View {
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.chatColumn) {
            List(selection: $router.chat) {
                if !account.groups.isEmpty {
                    Section("Groups") {
                        ForEach(account.groups) { group in
                            NavigationLink(value: Router.Chat.group(group.id)) {
                                GroupRow(
                                    summary: group.summary, detail: group.isActive ? nil : "No longer in group",
                                    showsAbout: group.isActive, thread: group.thread)
                            }
                        }
                    }
                }
                if !account.chats.isEmpty {
                    Section("Messages") {
                        ForEach(account.chats) { person in
                            NavigationLink(value: Router.Chat.person(person.id)) { row(person) }
                        }
                    }
                }
                if !account.chats.isEmpty || !account.groups.isEmpty {
                    Section { Button("Create group", systemImage: "plus") { router.sheet = .newGroup } }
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
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Join a group", systemImage: "qrcode") { router.sheet = .joinGroup }
                    Button("New conversation", systemImage: "square.and.pencil") { router.sheet = .newConversation }
                }
            }
        } detail: {
            NavigationStack(path: $router.chatPath) {
                detail.navigationDestination(for: ProfileID.self) { ProfileDetailView(id: $0) }
            }
        }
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

/// The latest message. Ephemeral text never appears here.
struct ChatPreview: View {
    let thread: UUID
    @Environment(Account.self) private var account

    var body: some View {
        let last = account.conversation(thread).messages.last { $0.author.map { !account.isBlocked($0.id) } ?? true }
        if let last {
            Text(last.isEphemeral ? String(localized: "Ephemeral message") : last.text)
        } else {
            Text("Start a conversation")
        }
    }
}

/// Marks a conversation with unread messages.
struct UnreadMark: View {
    var body: some View {
        Circle().fill(Color(.signal)).frame(width: 11, height: 11).accessibilityLabel("Unread")
    }
}

/// Lists approved connections only, saved or not. Also leads to a new group.
struct NewConversationView: View {
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        let people = account.chats.filter(\.isConnected)
        NavigationStack {
            List {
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
                Section { Button("Create group", systemImage: "plus") { router.sheet = .newGroup } }
            }
            .orbitForm()
            .navigationTitle("New conversation")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
    }
}
