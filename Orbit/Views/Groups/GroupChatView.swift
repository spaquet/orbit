import SwiftUI

/// A group conversation. Its header and info button open Group access.
struct GroupChatView: View {
    let id: GroupID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        if let group = account.state.groups[id], group.isActive {
            ChatView(
                thread: group.thread, isPublic: !group.summary.isPrivate, group: id, canSend: model.isVisible,
                send: { account.sendText($0, ephemeral: $1, to: id) },
                retry: { account.retry($0, to: id) }
            ) {
                if !group.summary.about.isEmpty { Text(group.summary.about).font(.subheadline) }
            } closing: {} replacement: {}
            .navigationTitle(group.summary.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Button { router.toggleGroupAccess(id) } label: {
                        HStack(spacing: 9) {
                            Avatar(photo: account.image(group.summary.image), size: 39, fallback: .group)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(group.summary.name).font(.headline).lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(group.summary.accessTitle)
                                    if !model.isVisible { Text("· Offline") }
                                }
                                .font(.caption.weight(.medium))
                                .foregroundStyle(model.isVisible ? Color(.liveTeal) : Color(.slate))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens group access")
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) {
                    Button("Group access", systemImage: "info.circle") { router.toggleGroupAccess(id) }
                }
            }
        } else {
            lostAccess
        }
    }

    private var lostAccess: some View {
        ContentUnavailableView {
            Label("You no longer have access to this group.", systemImage: "lock")
        } actions: {
            Button("Back to Chats") { router.chat = nil }.secondaryAction()
            if account.state.groups[id] != nil {
                Button("Remove from Chats", role: .destructive) {
                    router.chat = nil
                    account.discard(id)
                }
            }
        }
        .background(Color(.mist))
        .navigationTitle("Group chat")
        .navigationBarTitleDisplayMode(.inline)
    }
}
