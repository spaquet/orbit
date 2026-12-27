import SwiftUI

/// Group details for everyone, with settings for admins.
struct GroupAccessView: View {
    let id: GroupID
    /// Whether this is a sheet above the chat, instead of a pane beside it.
    let isSheet: Bool
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var isEditing = false
    @State private var isInviting = false

    var body: some View {
        if let group = account.state.groups[id], group.isActive {
            let isAdmin = account.isAdmin(group)
            Form {
                Section {
                    GroupHeader(summary: group.summary, role: isAdmin ? "You’re an admin" : "Member")
                    // A pane shares the chat's navigation bar, so its actions stay out of the toolbar.
                    if isAdmin, !isSheet { Button("Edit group", systemImage: "pencil") { isEditing = true } }
                }
                Section {
                    if group.summary.isPrivate {
                        NavigationLink { MembersView(id: id) } label: { Label("Members", systemImage: "person.2") }
                    }
                    if isAdmin {
                        NavigationLink { BannedPeopleView(id: id) } label: { Label("Banned people", systemImage: "hand.raised") }
                    }
                    NavigationLink { MessagePrivacyView(group: group.summary) } label: { Label("Message privacy", systemImage: "lock") }
                }
                if isAdmin, group.summary.isPrivate {
                    Section {
                        Button("Invite in person", systemImage: "qrcode") { isInviting = true }.disabled(!model.isVisible)
                        Toggle("Allow requests", isOn: Binding { group.state.allowsRequests } set: { account.change(id, .allowRequests($0)) })
                    } footer: {
                        Text(model.isVisible
                            ? "While requests are on, anyone nearby can see the image and name. Only admins can grant access."
                            : "Share your profile to invite people. While requests are on, anyone nearby can see the image and name.")
                    }
                    ForEach(group.applicants) { applicant in
                        Section("Request") { ApplicantRows(applicant: applicant, group: id) }
                    }
                }
                Section {
                    LeaveGroupButton(id: id)
                } footer: {
                    if !group.summary.isPrivate { Text("Anyone nearby can read messages and see who posts.") }
                }
            }
            .orbitForm()
            .navigationTitle("Group access")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isSheet {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .close) { router.showsGroupAccess = false } }
                    if isAdmin { ToolbarItem(placement: .primaryAction) { Button("Edit") { isEditing = true } } }
                }
            }
            .sheet(isPresented: $isEditing) { GroupEditor(group: group) }
            .sheet(isPresented: $isInviting) { InviteView(id: id) }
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
private struct MembersView: View {
    let id: GroupID
    @Environment(Account.self) private var account

    var body: some View {
        if let group = account.state.groups[id], group.isActive {
            Form {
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
                Section { LeaveGroupButton(id: id) }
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

private struct BannedPeopleView: View {
    let id: GroupID
    @Environment(Account.self) private var account

    var body: some View {
        let group = account.state.groups[id]
        Form {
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
