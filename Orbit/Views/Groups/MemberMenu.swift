import SwiftUI

/// Everything this profile may do with a participant, from a member row or a message's author.
struct MemberMenu<Content: View>: View {
    let member: GroupMember
    let group: GroupID
    @ViewBuilder let label: Content

    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var action: Action?
    @State private var isReporting = false
    @State private var showsProfile = false

    private enum Action {
        case promote, remove, ban
    }

    var body: some View {
        let state = account.state.groups[group]?.state
        let isAdmin = account.state.groups[group].map(account.isAdmin) ?? false
        let isPrivate = state?.summary.isPrivate == true
        let canAct = isAdmin && state?.isBanned(member.id) == false
        Menu {
            Section(state?.isAdmin(member.id) == true ? "\(member.name) · Admin" : "\(member.name)") {
                if account.live[member.id] != nil || account.person(member.id)?.isSaved == true {
                    Button("View profile", systemImage: "person.crop.circle") { showsProfile = true }
                }
                Button("Report", systemImage: "exclamationmark.bubble") { isReporting = true }
            }
            if canAct {
                if state?.isAdmin(member.id) == false, state?.admits(member.id) == true {
                    Button("Make admin", systemImage: "star") { action = .promote }
                }
                if isPrivate, state?.isMember(member.id) == true {
                    Button("Remove member", systemImage: "person.badge.minus", role: .destructive) { action = .remove }
                }
                Button("Ban", systemImage: "hand.raised", role: .destructive) { action = .ban }
            }
        } label: {
            label
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Actions for \(member.name)")
        .confirmation(
            "Make admin", isPresented: isPresented(.promote), role: .confirm,
            message: "\(member.name) will be able to manage group settings and members."
        ) { account.change(group, .promote(member)) }
        .confirmation(
            "Remove member", isPresented: isPresented(.remove),
            message: "\(member.name) will lose access to future messages. They can ask to join again."
        ) { account.change(group, .remove(member.id)) }
        .confirmation(
            "Ban", isPresented: isPresented(.ban), message: Self.banMessage(member.name, isPrivate: isPrivate)
        ) { account.ban(member, in: group) }
        .sheet(isPresented: $isReporting) { ReportView(member: member, group: group) }
        .sheet(isPresented: $showsProfile) {
            NavigationStack { ProfileDetailView(id: member.id).closeButton() }
        }
        .coversChat(isReporting || showsProfile)
    }

    private func isPresented(_ value: Action) -> Binding<Bool> {
        Binding { action == value } set: { if !$0 { action = nil } }
    }

    /// What a ban does and doesn't prevent, shown before confirming.
    static func banMessage(_ name: String, isPrivate: Bool) -> LocalizedStringKey {
        isPrivate
            ? "\(name) can’t post, request access or rejoin until an admin lifts the ban. They could return with a new profile."
            : "\(name) can’t post or rejoin until an admin lifts the ban. They can still read messages and could return with a new profile."
    }
}

/// Sends a report to the reachable admins. Nothing is queued.
private struct ReportView: View {
    let member: GroupMember
    let group: GroupID
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason?
    @State private var progress = Progress.choosing
    @State private var confirmsBlock = false

    private enum Progress {
        case choosing, sending, sent, failed
    }

    var body: some View {
        NavigationStack {
            Form {
                switch progress {
                case .choosing: choices
                case .sending: Section { HStack(spacing: 12) { ProgressView(); Text("Sending…") } }
                case .sent: Section { Label("Sent", systemImage: "checkmark") }
                case .failed:
                    Section {
                        Text("No admin is nearby. Your report wasn’t sent.")
                        Button("Block", role: .destructive) { confirmsBlock = true }
                    }
                }
            }
            .orbitForm()
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
                if progress == .choosing {
                    ToolbarItem(placement: .confirmationAction) { Button("Send report", action: send).disabled(reason == nil) }
                }
            }
            .confirmation(
                "Block", isPresented: $confirmsBlock,
                message: "This ends the connection and hides this person for this profile. They won’t be notified."
            ) {
                dismiss()
                account.block(member)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var choices: some View {
        Section {
            Picker("Reason", selection: $reason) {
                ForEach(ReportReason.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text(member.name).font(.headline).foregroundStyle(.primary).textCase(nil)
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Admins will see your name, this person and the reason. Messages aren’t included. This person won’t be told.")
                if account.state.groups[group]?.state.isAdmin(member.id) == true { Text("Only other admins receive this report.") }
            }
        }
    }

    private func send() {
        guard let reason else { return }
        progress = .sending
        Task { progress = await account.report(member, reason: reason, in: group) ? .sent : .failed }
    }
}
