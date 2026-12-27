import SwiftUI

/// A one-to-one conversation. It becomes read-only after the connection ends.
struct PersonChatView: View {
    let id: ProfileID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var showsPrivacy = false
    @State private var confirmsDelete = false

    var body: some View {
        if let person = account.person(id), person.connection != .none {
            ChatView(
                thread: person.thread, isPublic: false, canSend: account.live[id] != nil,
                send: { account.sendText($0, ephemeral: $1, to: id) },
                retry: { account.retry($0, to: id) },
                isEnded: !person.isConnected
            ) {
                SaveProfilesButton(id: id).font(.subheadline.weight(.medium))
            } replacement: {
                ended
            }
            .navigationTitle(person.card.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Button { router.chatPath = [.profile(id)] } label: {
                        HStack(spacing: 9) {
                            Avatar(photo: account.photo(of: id), size: 39, isLive: account.live[id]?.hops == 1)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(person.card.name).font(.headline).lineLimit(1)
                                ReachLabel(id: id).font(.caption.weight(.medium))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the profile")
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) {
                    Button("Message privacy", systemImage: "info.circle") { showsPrivacy = true }
                }
            }
            .sheet(isPresented: $showsPrivacy) { NavigationStack { MessagePrivacyView().closeButton() } }
            .coversChat(showsPrivacy)
            .task(id: account.live[id] == nil) {
                // Look again a few times, less often each time, while this chat is open.
                for wait in [0, 20, 60, 180] {
                    guard account.live[id] == nil, (try? await Task.sleep(for: .seconds(wait))) != nil else { return }
                    account.lookUp(id)
                }
            }
        } else {
            ContentUnavailableView("No conversation", systemImage: "bubble.left", description: Text("Select someone from People."))
        }
    }

    private var ended: some View {
        VStack(spacing: 12) {
            Text("Connection ended").font(.headline)
            HStack(spacing: 10) {
                ConnectButton(id: id)
                Button("Delete chat", role: .destructive) { confirmsDelete = true }.secondaryAction()
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding()
        .confirmation(
            "Delete chat", isPresented: $confirmsDelete,
            message: "This erases the chat on this device. The other person’s copy stays."
        ) {
            router.chat = nil
            account.deleteChat(id)
        }
    }
}
