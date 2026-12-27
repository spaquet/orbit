import SwiftUI

/// Group details for everyone, with settings for admins.
struct GroupAccessView: View {
    let id: GroupID
    /// Whether this is a pane beside the chat, instead of a page of its own.
    let isBesideChat: Bool
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var isEditing = false
    @State private var isInviting = false

    private var editButton: some View {
        Button("Edit group", systemImage: "pencil") { isEditing = true }
            .labelStyle(.iconOnly)
            .tint(.accentColor)
    }

    var body: some View {
        if let group = account.state.groups[id], group.isActive {
            let isAdmin = account.isAdmin(group)
            CardForm {
                Section {
                    GroupHeader(summary: group.summary, role: isAdmin ? "You’re an admin" : "Member")
                    // A pane may share the chat's navigation bar, so its actions stay out of the toolbar.
                    if isAdmin, isBesideChat { editButton.frame(minHeight: 44).bareRow() }
                }
                Section {
                    if group.summary.isPrivate {
                        NavigationLink(value: Router.ChatPage.members(id)) { Label("Members", systemImage: "person.2") }
                    }
                    if isAdmin {
                        NavigationLink(value: Router.ChatPage.bannedPeople(id)) { Label("Banned people", systemImage: "lock") }
                    }
                    NavigationLink(value: Router.ChatPage.messagePrivacy(id)) { Label("Message privacy", systemImage: "lock") }
                } footer: {
                    if !group.summary.isPrivate { Text("Anyone nearby can read messages and see who posts.") }
                }
                if !group.summary.isPrivate {
                    // Members of a private group leave from the member list.
                    Section { LeaveGroupButton(id: id).bareRow() }
                } else if isAdmin {
                    Section {
                        Button { isInviting = true } label: {
                            Label { Text("Invite in person").foregroundStyle(Color.primary) } icon: { Image(systemName: "qrcode") }
                        }
                        Toggle("Allow requests", isOn: Binding { group.state.allowsRequests } set: { account.change(id, .allowRequests($0)) })
                    } footer: {
                        Text("While requests are on, anyone nearby can see the image and name. Only admins can grant access.")
                    }
                    if !group.applicants.isEmpty {
                        Section {
                            GroupRow(summary: group.summary)
                            ForEach(group.applicants) { ApplicantRows(applicant: $0, group: id) }
                        } header: {
                            SectionHeading("Requests")
                        }
                    }
                }
                if isAdmin, !isBesideChat {
                    Section {
                        Button("Open group chat") { router.open(.group(id)) }
                            .primaryAction()
                            .bareRow()
                    }
                }
            }
            .orbitForm()
            .navigationTitle("Group access")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isAdmin, !isBesideChat {
                    ToolbarItem(placement: .primaryAction) { editButton }
                        .sharedBackgroundVisibility(.hidden)
                }
            }
            .sheet(isPresented: $isEditing) { GroupEditor(group: group) }
            .sheet(isPresented: $isInviting) { InviteView(id: id) }
            .coversChat(isEditing || isInviting)
        }
    }
}

/// People asking to join, with a decision for each.
struct ApplicantRows: View {
    let applicant: GroupApplicant
    let group: GroupID
    @Environment(Account.self) private var account

    var body: some View {
        InteractionRow(id: applicant.id, title: applicant.member.name, detail: "Wants to join")
        DecisionButtons(accept: "Approve") { account.answer(applicant, in: group, approve: $0) }
    }
}

/// Visible to members of a private group only.
struct MembersView: View {
    let id: GroupID
    @Environment(Account.self) private var account

    var body: some View {
        if let group = account.state.groups[id], group.isActive {
            CardForm {
                Section { GroupHeader(summary: group.summary) }
                Section {
                    LabeledContent { role(account.id, group) } label: {
                        HStack(spacing: 13) {
                            Avatar(photo: account.image(account.profile.card.photo), size: 40)
                            Text("You")
                        }
                    }
                    ForEach(members(group)) { member in
                        MemberMenu(member: member, group: id) {
                            LabeledContent { role(member.id, group) } label: {
                                HStack(spacing: 13) {
                                    Avatar(photo: account.photo(of: member.id), size: 40)
                                    Text(member.name)
                                }
                            }
                            .contentShape(.rect)
                        }
                    }
                }
                Section { LeaveGroupButton(id: id).bareRow() }
            }
            .orbitForm()
            .navigationTitle("Members")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func members(_ group: OrbitGroup) -> [GroupMember] {
        group.state.members.filter { $0.id != account.id && !account.isBlocked($0.id) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func role(_ id: ProfileID, _ group: OrbitGroup) -> Text {
        group.state.isAdmin(id) ? Text("Admin") : Text("Member")
    }
}

/// Lets admins lift a ban.
struct BannedPeopleView: View {
    let id: GroupID
    @Environment(Account.self) private var account

    var body: some View {
        let group = account.state.groups[id]
        CardForm {
            if let group { Section { GroupHeader(summary: group.summary) } }
            Section {
                if group?.state.bans.isEmpty != false { Text("No banned people.").foregroundStyle(Color(.slate)) }
                ForEach(group?.state.bans ?? [], id: \.self) { banned in
                    HStack {
                        // Another admin may have banned someone this phone never met.
                        Text(group?.bannedNames[banned] ?? String(localized: "Profile \(banned.short)"))
                        Spacer()
                        Button("Lift ban") { account.change(id, .liftBan(banned)) }
                    }
                }
            } footer: {
                Text("Lifting a ban doesn’t add them back to the group.")
            }
        }
        .orbitForm()
        .navigationTitle("Banned people")
        .navigationBarTitleDisplayMode(.inline)
    }
}
