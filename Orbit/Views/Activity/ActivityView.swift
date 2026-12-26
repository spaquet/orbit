import SwiftUI

/// Emoji, requests and group events for the active profile.
struct ActivityView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    private var isEmpty: Bool {
        account.state.requests.isEmpty && account.state.emoji.isEmpty && account.outgoing.isEmpty
    }

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.activityColumn) {
            List(selection: $router.activity) {
                requests
                sent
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
