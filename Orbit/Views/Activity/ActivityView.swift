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
            CardList(selection: $router.activity) {
                day("Today") { Calendar.current.isDateInToday($0) }
                day("Earlier") { !Calendar.current.isDateInToday($0) }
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
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Notification settings", systemImage: "bell") {
                        router.setting = .notifications
                        router.tab = .profile
                    }
                }
            }
        } detail: {
            NavigationStack(path: $router.activityPath) {
                detail.navigationDestination(for: Router.ChatPage.self) { ChatPageView(page: $0) }
            }
        }
        .onChange(of: hasLostGroup) { _, isLost in if isLost { router.activity = nil } }
    }

    /// Whether the selected group can no longer be read, so its pages must close.
    private var hasLostGroup: Bool {
        guard case .group(let id) = router.activity else { return false }
        return account.state.groups[id]?.isActive != true
    }

    @ViewBuilder
    private var detail: some View {
        switch router.activity {
        case .person(let id): ProfileDetailView(id: id).id(id)
        case .group(let id): GroupAccessView(id: id, isBesideChat: false).id(id)
        case nil: ContentUnavailableView("No selection", systemImage: "bell", description: Text("Select an interaction."))
        }
    }

    /// Everything from one period: decisions about groups first, then people, then updates.
    @ViewBuilder
    private func day(_ title: LocalizedStringKey, _ includes: @escaping (Date) -> Bool) -> some View {
        let groups = account.adminGroups
        let reports = groups.flatMap { group in account.visibleReports(group).filter { includes($0.date) }.map { (group: group, report: $0) } }
        let applicants = groups.flatMap { group in group.applicants.filter { includes($0.date) }.map { (group: group, applicant: $0) } }
        let emoji = account.state.emoji.filter { includes($0.date) }.reversed()
        let requests = account.state.requests.filter { includes($0.date) }.reversed()
        let events = account.state.events.filter { includes($0.date) }.reversed()
        // Sent requests only last while sharing, so they always belong to today.
        let sent = includes(.now) ? account.outgoing.sorted { account.name(of: $0.key) < account.name(of: $1.key) } : []
        if !(reports.isEmpty && applicants.isEmpty && emoji.isEmpty && requests.isEmpty && events.isEmpty && sent.isEmpty) {
            Section {} header: { SectionHeading(title) }
            ForEach(reports, id: \.report.id) { ReportSection(group: $0.group, report: $0.report) }
            ForEach(Array(emoji)) { event in Section { emojiRow(event) } }
            ForEach(Array(requests)) { request in Section { requestRows(request) } }
            ForEach(sent, id: \.key) { id, kind in Section { sentRow(id, kind) } }
            ForEach(applicants, id: \.applicant.id) { item in
                Section {
                    GroupAccessLink(group: item.group)
                    ApplicantRows(applicant: item.applicant, group: item.group.id)
                }
            }
            if !events.isEmpty {
                Section { ForEach(Array(events)) { eventRow($0) } } header: { SectionHeading("Updates") }
            }
        }
    }

    private func emojiRow(_ event: EmojiEvent) -> some View {
        NavigationLink(value: Router.ActivityItem.person(event.card.id)) {
            InteractionRow(
                id: event.card.id, title: String(localized: "\(event.card.name) sent you \(event.emoji)"),
                detail: account.person(event.card.id)?.isConnected == true ? "Profile interaction" : "Not connected",
                date: event.date)
        }
        .selectableRow(router.activity == .person(event.card.id))
    }

    @ViewBuilder
    private func requestRows(_ request: IncomingRequest) -> some View {
        let isReachable = account.live[request.card.id] != nil
        NavigationLink(value: Router.ActivityItem.person(request.card.id)) {
            InteractionRow(
                id: request.card.id, title: request.card.name,
                detail: request.kind == .connect ? "Wants to connect" : "Wants to save both profiles")
        }
        .selectableRow(router.activity == .person(request.card.id))
        .listRowSeparator(.hidden)
        VStack(alignment: .leading, spacing: 14) {
            Group {
                if !isReachable {
                    Text("Out of reach. You can accept when this person is nearby.")
                } else {
                    Text(request.kind == .connect
                        ? "Accept to chat without saving either profile."
                        : "Accept to save each other’s profiles. Your settings stay the same for everyone else.")
                }
            }
            .font(.footnote)
            .foregroundStyle(Color(.slate))
            DecisionButtons(accept: "Accept", canAccept: isReachable) { accepts in
                if !account.answer(request, accept: accepts) {
                    model.toast = String(localized: "They need to be nearby to accept.")
                }
            }
        }
    }

    private func sentRow(_ id: ProfileID, _ kind: IncomingRequest.Kind) -> some View {
        LabeledContent {
            Text("Request sent")
        } label: {
            Label {
                Text(account.name(of: id))
                Text(kind == .connect ? "Connect" : "Save profiles")
            } icon: {
                Image(systemName: "person.2")
            }
        }
    }

    private func eventRow(_ event: ActivityEvent) -> some View {
        LabeledContent {
            Text(event.date, format: .relative(presentation: .named)).font(.caption)
        } label: {
            Text(event.name)
            Text(event.kind.title)
        }
    }
}

/// A group that opens its Group access page.
private struct GroupAccessLink: View {
    let group: OrbitGroup
    @Environment(Router.self) private var router

    var body: some View {
        NavigationLink(value: Router.ActivityItem.group(group.id)) { GroupRow(summary: group.summary) }
            .selectableRow(router.activity == .group(group.id))
            .accessibilityHint("Opens group access")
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
            Button(decline) { decide(false) }.secondaryAction()
            Button(accept) { decide(true) }.primaryAction().disabled(!canAccept)
        }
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
    @State private var confirmsBan = false

    var body: some View {
        Section {
            GroupAccessLink(group: group)
            LabeledContent { Text(report.reported.name) } label: { Label("Reported person", systemImage: "person.crop.circle") }
            LabeledContent { Text(report.reporter.name) } label: { Label("Reported by", systemImage: "person.2") }
            LabeledContent { Text(report.reason.title) } label: { Label("Reason", systemImage: "bell") }
                .listRowSeparator(.hidden, edges: .bottom)
            HStack(spacing: 10) {
                Button("Dismiss") { account.resolve(report, in: group.id) }.secondaryAction()
                Button("Ban", role: .destructive) { confirmsBan = true }.tint(Color(.signal)).secondaryAction()
            }
        } header: {
            SectionHeading("Group report")
        }
        .confirmation(
            "Ban", isPresented: $confirmsBan,
            message: MemberMenu<EmptyView>.banMessage(report.reported.name, isPrivate: group.summary.isPrivate)
        ) { account.ban(report.reported, in: group.id) }
    }
}
