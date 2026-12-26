import SwiftUI

struct ChatsView: View {
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.chatColumn) {
            List(selection: $router.chat) {
                if !account.chats.isEmpty {
                    Section("Messages") {
                        ForEach(account.chats) { person in
                            NavigationLink(value: Router.Chat.person(person.id)) { row(person) }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .orbitForm()
            .overlay {
                if account.chats.isEmpty {
                    ContentUnavailableView("No chats yet", systemImage: "bubble.left", description: Text("Connect with people nearby to start a chat."))
                }
            }
            .navigationTitle("Chats")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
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
        default: ContentUnavailableView("No selection", systemImage: "bubble.left", description: Text("Select a conversation."))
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

struct UnreadMark: View {
    var body: some View {
        Circle().fill(Color(.signal)).frame(width: 11, height: 11).accessibilityLabel("Unread")
    }
}

/// Lists approved connections only.
struct NewConversationView: View {
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        let people = account.chats.filter(\.isConnected)
        NavigationStack {
            List(people) { person in
                Button { router.open(.person(person.id)) } label: { PersonRow(id: person.id, name: person.card.name) }
                    .buttonStyle(.plain)
            }
            .orbitForm()
            .overlay {
                if people.isEmpty {
                    ContentUnavailableView("No connections yet", systemImage: "person.2", description: Text("Connect with someone in People to start a chat."))
                }
            }
            .navigationTitle("New conversation")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
    }
}
