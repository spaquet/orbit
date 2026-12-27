import SwiftUI

/// Who can read messages and for how long.
struct MessagePrivacyView: View {
    var group: GroupSummary?

    var body: some View {
        CardForm {
            if let group {
                Section {
                    Text(group.isPrivate
                        ? "Only members of this private group can read its end-to-end encrypted messages."
                        : "Anyone on the mesh can join this public group and read messages.")
                }
            }
            Section {
                LabeledContent { Text("Up to 90 days") } label: { Label("Standard", systemImage: "calendar") }
                LabeledContent { Text("First viewing") } label: { Label("Ephemeral", systemImage: "timer") }
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("The sender chooses for each message. Standard messages are deleted 90 days after they were sent.")
                    Text("Unread ephemeral messages are deleted 24 hours after they were sent. After reading, they disappear when you leave.")
                    if group != nil { Text("Each person in the group reads independently.") }
                    Text("Orbit hides its content while the screen is recorded or shared. It cannot prevent screenshots.")
                }
            }
        }
        .orbitForm()
        .navigationTitle("Message privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Notification permission and an example of what an alert reveals.
struct NotificationSettingsView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        CardForm {
            Section {
                LabeledContent("Local alerts", value: status)
                if model.notifier.access == .notAsked {
                    Button("Review notifications") { Task { await model.notifier.request() } }
                } else {
                    Button("Open Settings") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
                }
            } footer: {
                Text("Generic alerts keep names and messages private. Unread items stay in Orbit.")
            }
            Section {
                Label {
                    Text("Orbit").fontWeight(.semibold)
                    Text("New interaction")
                } icon: {
                    Image(systemName: "bell")
                }
            } header: {
                SectionHeading("Example")
            }
            Section {} footer: {
                Text("Alerts in the background depend on iOS letting Orbit receive over Bluetooth.")
            }
        }
        .orbitForm()
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var status: String {
        switch model.notifier.access {
        case .notAsked: String(localized: "Not set up")
        case .allowed: String(localized: "Allowed")
        case .denied: String(localized: "Off")
        }
    }
}

/// The state of Bluetooth, direct links and relaying.
struct MeshStatusView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account

    private var isOn: Bool { model.radio.status == .on }

    var body: some View {
        CardForm {
            if !isOn, model.radio.status != .starting {
                Section { BluetoothProblem() }
            }
            Section {
                LabeledContent { Text(isOn ? "On" : "Off") } label: { Label("Bluetooth", systemImage: "antenna.radiowaves.left.and.right") }
                LabeledContent {
                    if model.isSharing { Text(account.nearMe.count, format: .number) } else { Text("Hidden") }
                } label: {
                    Label("People directly linked", systemImage: "dot.radiowaves.left.and.right")
                }
                LabeledContent { Text(isOn ? "Automatic" : "Off") } label: { Label("Live relay", systemImage: "arrow.triangle.2.circlepath") }
            } footer: {
                Text("Rings show connections, not physical distance. Relays never save undelivered messages. Bluetooth activity can be detected.")
            }
        }
        .orbitForm()
        .navigationTitle("Bluetooth mesh")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// People blocked by the selected profile.
struct BlockedPeopleView: View {
    @Environment(Account.self) private var account

    var body: some View {
        CardForm {
            Section {
                if account.state.blocked.isEmpty { Text("No blocked people.").foregroundStyle(Color(.slate)) }
                ForEach(account.state.blocked) { person in
                    HStack {
                        Text(person.name)
                        Spacer()
                        Button("Unblock") { account.unblock(person.id) }.accessibilityLabel("Unblock \(person.name)")
                    }
                }
            } header: {
                Text("Only for \(account.profile.card.name)").headerNote()
            } footer: {
                Text("After unblocking, you need to connect again to chat.")
            }
        }
        .orbitForm()
        .navigationTitle("Blocked people")
        .navigationBarTitleDisplayMode(.inline)
    }
}
