import SwiftUI

/// Emoji, requests and group events for the active profile.
struct ActivityView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    private var isEmpty: Bool {
        account.state.requests.isEmpty && account.state.emoji.isEmpty && account.outgoing.isEmpty
            && account.state.events.isEmpty && account.adminGroups.allSatisfy { $0.applicants.isEmpty && account.visibleReports($0).isEmpty }
    }

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.activityColumn) {
            List(selection: $router.activity) {
                reports
                requests
                applicants
                sent
                events
                emoji
                if !isEmpty {
                    Section {} footer: { Text("Alerts on your lock screen hide names, emoji and message content.") }
                }
            }
            .listStyle(.insetGrouped)
            .orbitForm()
            .overlay {
                if isEmpty {
                    ContentUnavailableView("All caught up", systemImage: "bell", description: Text("New interactions will appear here."))
                }
            }
            .navigationTitle("Activity")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Notification settings", systemImage: "bell.badge") {
                        router.setting = .notifications
                        router.tab = .profile
                    }
                }
            }
        } detail: {
            NavigationStack {
                if let id = router.activity {
                    ProfileDetailView(id: id).id(id)
                } else {
                    ContentUnavailableView("No selection", systemImage: "bell", description: Text("Select an interaction."))
                }
            }
        }
    }

    private var reports: some View {
        ForEach(account.adminGroups) { group in
            ForEach(account.visibleReports(group)) { report in ReportSection(group: group, report: report) }
        }
    }

    private var applicants: some View {
        ForEach(account.adminGroups) { group in
            ForEach(group.applicants) { applicant in
                Section {
                    Button { router.open(.group(group.id)) } label: { GroupRow(summary: group.summary) }.buttonStyle(.plain)
                    ApplicantRows(applicant: applicant, group: group.id)
                }
            }
        }
    }

    @ViewBuilder
    private var events: some View {
        if !account.state.events.isEmpty {
            Section("Updates") {
                ForEach(account.state.events.reversed()) { event in
                    LabeledContent {
                        Text(event.date, format: .relative(presentation: .named)).font(.caption)
                    } label: {
                        Text(event.name)
                        Text(event.kind.title)
                    }
                }
            }
        }
    }

    private var requests: some View {
        ForEach(account.state.requests.reversed()) { request in
            Section {
                NavigationLink(value: request.card.id) {
                    InteractionRow(
                        id: request.card.id, title: request.card.name,
                        detail: request.kind == .connect ? "Wants to connect" : "Wants to save both profiles")
                }
                DecisionButtons(accept: "Accept", canAccept: account.live[request.card.id] != nil) { accepts in
                    if !account.answer(request, accept: accepts) {
                        model.toast = String(localized: "They need to be nearby to accept.")
                    }
                }
            } footer: {
                if account.live[request.card.id] == nil {
                    Text("Out of reach. You can accept when this person is nearby.")
                } else {
                    Text(request.kind == .connect
                        ? "Accept to chat without saving either profile."
                        : "Accept to save each other’s profiles. Your settings stay the same for everyone else.")
                }
            }
        }
    }

    @ViewBuilder
    private var sent: some View {
        let outgoing = account.outgoing.sorted { account.name(of: $0.key) < account.name(of: $1.key) }
        if !outgoing.isEmpty {
            Section("Sent") {
                ForEach(outgoing, id: \.key) { id, kind in
                    LabeledContent {
                        Text("Request sent")
                    } label: {
                        Text(account.name(of: id))
                        Text(kind == .connect ? "Connect" : "Save profiles")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emoji: some View {
        if !account.state.emoji.isEmpty {
            Section("Emoji") {
                ForEach(account.state.emoji.reversed()) { event in
                    NavigationLink(value: event.card.id) {
                        InteractionRow(
                            id: event.card.id, title: String(localized: "\(event.card.name) sent you \(event.emoji)"),
                            detail: account.person(event.card.id)?.isConnected == true ? "Profile interaction" : "Not connected",
                            date: event.date)
                    }
                }
            }
        }
    }
}

/// A person and what they did.
struct InteractionRow: View {
    let id: ProfileID
    let title: String
    let detail: LocalizedStringKey
    var date: Date?
    @Environment(Account.self) private var account

    var body: some View {
        HStack(spacing: 13) {
            Avatar(photo: account.photo(of: id), isLive: account.live[id]?.hops == 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.subheadline).foregroundStyle(Color(.slate))
            }
            Spacer(minLength: 8)
            if let date {
                Text(date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(Color(.slate))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Accept and decline, side by side. The closure receives `true` for accept.
struct DecisionButtons: View {
    let accept: LocalizedStringKey
    var decline: LocalizedStringKey = "Decline"
    var canAccept = true
    let decide: (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(decline) { decide(false) }.buttonStyle(.bordered)
            Button(accept) { decide(true) }.buttonStyle(.borderedProminent).tint(Color(.cobalt)).disabled(!canAccept)
        }
        .buttonSizing(.flexible)
        .controlSize(.large)
        .fontWeight(.semibold)
    }
}

private extension ActivityEvent.Kind {
    var title: LocalizedStringKey {
        switch self {
        case .connected: "You’re now connected"
        case .saved: "You saved each other’s profiles"
        case .joined: "You can now read and post"
        case .declined: "Your request was declined"
        case .removed: "You no longer have access to this group"
        case .closed: "This group was deleted"
        case .promoted: "You’re now an admin"
        }
    }
}

private struct ReportSection: View {
    let group: OrbitGroup
    let report: GroupReport
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var confirmsBan = false

    var body: some View {
        Section("Group report") {
            Button { router.open(.group(group.id)) } label: { GroupRow(summary: group.summary) }.buttonStyle(.plain)
            LabeledContent("Reported person", value: report.reported.name)
            LabeledContent("Reported by", value: report.reporter.name)
            LabeledContent("Reason") { Text(report.reason.title) }
            HStack(spacing: 10) {
                Button("Dismiss") { account.resolve(report, in: group.id) }.buttonStyle(.bordered)
                Button("Ban", role: .destructive) { confirmsBan = true }.buttonStyle(.bordered)
            }
            .buttonSizing(.flexible)
            .controlSize(.large)
            .fontWeight(.semibold)
        }
        .confirmation(
            "Ban", isPresented: $confirmsBan,
            message: MemberMenu<EmptyView>.banMessage(report.reported.name, isPrivate: group.summary.isPrivate)
        ) { account.ban(report.reported, in: group.id) }
    }
}
