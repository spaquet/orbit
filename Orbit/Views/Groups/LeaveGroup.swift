import SwiftUI

/// Leaves after a confirmation. The last admin chooses a successor first.
struct LeaveGroupButton: View {
    let id: GroupID
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var confirmsLeave = false
    @State private var choosesSuccessor = false

    var body: some View {
        Button("Leave group", role: .destructive) {
            if account.state.groups[id].map(account.isLastAdmin) == true { choosesSuccessor = true } else { confirmsLeave = true }
        }
        .fontWeight(.medium)
        .padding(.vertical, 8)
        .confirmation("Leave group", isPresented: $confirmsLeave, message: "You’ll lose access to future messages.") {
            router.closeGroup(id)
            account.leave(id)
        }
        .sheet(isPresented: $choosesSuccessor) {
            NavigationStack {
                SuccessorView(id: id, isDeletingProfile: false) { router.closeGroup(id) }.closeButton()
            }
        }
    }
}

/// Hands the group to another admin, or deletes it when nobody can take over.
struct SuccessorView: View {
    let id: GroupID
    let isDeletingProfile: Bool
    /// Called once this profile no longer holds the group.
    let onDone: () -> Void
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var waitingFor: GroupMember?
    @State private var confirmsDelete = false
    @State private var handover: Task<Void, Never>?

    var body: some View {
        CardForm {
            if let group = account.state.groups[id] {
                Section { GroupHeader(summary: group.summary) }
                if let waitingFor {
                    Section {
                        HStack(spacing: 13) {
                            Avatar(photo: account.photo(of: waitingFor.id), size: 40)
                            Text(waitingFor.name)
                            Spacer()
                            ProgressView()
                            Button("Cancel", systemImage: "xmark", role: .cancel) {
                                handover?.cancel()
                                self.waitingFor = nil
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                    } footer: {
                        Text("You’ll leave once their phone confirms.")
                    }
                } else {
                    candidates(group)
                }
            }
        }
        .orbitForm()
        .navigationTitle(waitingFor == nil ? "Choose a new admin" : "Waiting for confirmation")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { handover?.cancel() }
        .confirmation(
            "Delete group", isPresented: $confirmsDelete, message: "This permanently deletes the group. You can’t undo this."
        ) {
            account.deleteGroup(id)
            finish()
        }
    }

    @ViewBuilder
    private func candidates(_ group: OrbitGroup) -> some View {
        let people = account.successors(group)
        Section {
            ForEach(people) { person in
                Button { handOver(to: person) } label: {
                    HStack(spacing: 13) {
                        Avatar(photo: account.photo(of: person.id), size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name)
                            ReachLabel(id: person.id).font(.subheadline)
                        }
                        Spacer()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(account.live[person.id] == nil)
            }
            if people.isEmpty {
                Text(group.summary.isPrivate ? "No other members are available." : "No reachable posters are available.")
                    .foregroundStyle(Color(.slate))
            }
        } header: {
            Text(isDeletingProfile
                ? "You’re the last admin. Choose someone before deleting your profile, or go back to delete anyway."
                : "You’re the last admin. Choose someone to take over before you leave.")
                .headerNote()
        } footer: {
            if !people.isEmpty { Text("They need to be nearby to confirm.") }
        }
        if people.isEmpty {
            Section { Button("Delete group", role: .destructive) { confirmsDelete = true } }
        }
    }

    private func handOver(to person: GroupMember) {
        waitingFor = person
        handover = Task {
            let isDone = await account.handOver(id, to: person)
            guard !Task.isCancelled else { return }
            waitingFor = nil
            if isDone { finish() } else { model.toast = String(localized: "No confirmation. You’re still an admin.") }
        }
    }

    private func finish() {
        dismiss()
        onDone()
    }
}
