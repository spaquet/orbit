import SwiftUI

/// A group conversation, with Group access beside it when there is room.
struct GroupChatView: View {
    let id: GroupID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        @Bindable var router = router
        if let group = account.state.groups[id], group.isActive {
            ChatView(
                thread: group.thread, isPublic: !group.summary.isPrivate, group: id, canSend: model.isVisible,
                send: { account.sendText($0, ephemeral: $1, to: id) },
                retry: { account.retry($0, to: id) }
            ) {
                if !group.summary.about.isEmpty { Text(group.summary.about).font(.subheadline) }
            } replacement: {}
            .navigationTitle(group.summary.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Button { router.showsGroupAccess.toggle() } label: {
                        HStack(spacing: 9) {
                            Avatar(photo: account.image(group.summary.image), size: 34, fallback: .group)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(group.summary.name).font(.headline).lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(group.summary.accessTitle)
                                    if !model.isVisible { Text("· Offline") }
                                }
                                .font(.caption)
                                .foregroundStyle(Color(.slate))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens group access")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Group access", systemImage: "info.circle") { router.showsGroupAccess.toggle() }
                }
            }
            // Without room beside the chat, the inspector is a sheet above it.
            .coversChat(width == .compact && router.showsGroupAccess)
            .inspector(isPresented: $router.showsGroupAccess) {
                NavigationStack { GroupAccessView(id: id) }
                    .environment(account)
                    .environment(router)
                    .environment(model)
                    .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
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
        .navigationTitle("Group chat")
        .navigationBarTitleDisplayMode(.inline)
    }
}
