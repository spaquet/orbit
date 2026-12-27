import SwiftUI

/// A group conversation, with Group access beside it when there is room.
struct GroupChatView: View {
    let id: GroupID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var width
    @State private var isInviting = false

    var body: some View {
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
                ToolbarItemGroup(placement: .primaryAction) {
                    if group.summary.isPrivate, account.isAdmin(group) {
                        Button("Invite in person", systemImage: "qrcode") { isInviting = true }
                    }
                    Button("Group access", systemImage: "info.circle") { router.showsGroupAccess.toggle() }
                }
            }
            // !!!: Workaround. Use a sheet when there is no room beside the chat, and leave the inspector empty. SwiftUI adds the
            // toolbar of an inspector's content to the chat, where its buttons did nothing and replaced the group's name.
            .sheet(isPresented: showsAccess(asSheet: true)) { access(isSheet: true) }
            .coversChat(width == .compact && router.showsGroupAccess)
            .sheet(isPresented: $isInviting) { InviteView(id: id) }
            .coversChat(isInviting)
            .inspector(isPresented: showsAccess(asSheet: false)) {
                if width != .compact {
                    access(isSheet: false).inspectorColumnWidth(min: 300, ideal: 340, max: 420)
                }
            }
        } else {
            lostAccess
        }
    }

    private func access(isSheet: Bool) -> some View {
        NavigationStack { GroupAccessView(id: id, isSheet: isSheet) }
            .environment(account)
            .environment(router)
            .environment(model)
    }

    /// Shows Group access in one form at a time. Folding or resizing moves it to the other form without closing it.
    private func showsAccess(asSheet: Bool) -> Binding<Bool> {
        Binding {
            router.showsGroupAccess && (width == .compact) == asSheet
        } set: { isShown in
            // The form that no longer fits also reports that it closed. Ignore it, so Group access stays open.
            if (width == .compact) == asSheet { router.showsGroupAccess = isShown }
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
