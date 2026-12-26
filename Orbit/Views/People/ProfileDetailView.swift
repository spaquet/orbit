import SwiftUI

/// Someone's public profile with everything this profile may do with it.
struct ProfileDetailView: View {
    let id: ProfileID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var sendsEmoji = false
    @State private var editedMeeting: Meeting?
    @State private var confirmsRemoval = false
    @State private var confirmsEnd = false
    @State private var confirmsBlock = false

    private var person: Person? { account.person(id) }
    private var isLive: Bool { account.live[id] != nil }

    var body: some View {
        if let card = account.card(id), !account.isBlocked(id) {
            Form {
                Section {
                    hero(card)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(.init())
                .listRowSeparator(.hidden)
                saving
                if (isLive || person?.isSaved == true), !card.bio.isEmpty {
                    Section("About") { Text(BioMarkup.attributed(card.bio)).lineSpacing(3) }
                }
                if person?.isSaved == true { meeting }
                Section {
                    LabeledContent("Profile ID", value: id.short)
                    LabeledContent("Meeting details") { Text(card.allowsMeetingDetails ? "Allowed" : "Private") }
                } footer: {
                    if person?.isSaved == true { Text("Saved for \(account.profile.card.name).") } else { Text("Not saved.") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(alignment: .top) { Aura().frame(height: 360).ignoresSafeArea() }
            .background(Color(.mist))
            .navigationTitle(card.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .primaryAction) { actions(card) } }
            .sheet(isPresented: $sendsEmoji) { SendEmojiView(id: id) }
            .sheet(item: $editedMeeting) { PlaceEditor(id: id, meeting: $0) }
        } else {
            ContentUnavailableView(
                "Profile unavailable", systemImage: "person.2", description: Text("This person is no longer nearby."))
        }
    }

    private func hero(_ card: ProfileCard) -> some View {
        VStack(spacing: 12) {
            Avatar(photo: account.photo(of: id), size: 117)
            Text(card.name).font(.title.bold()).multilineTextAlignment(.center)
            Label { ReachLabel(id: id) } icon: {
                Image(systemName: isLive ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                    .foregroundStyle(isLive ? Color(.liveTeal) : Color(.slate))
            }
            .font(.subheadline.weight(.medium))
            GlassEffectContainer {
                HStack(spacing: 10) {
                    primary
                    if isLive {
                        Button("Send Emoji", systemImage: "face.smiling") { sendsEmoji = true }.secondaryAction()
                    }
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var primary: some View {
        if person?.isConnected == true {
            Button("Message", systemImage: "bubble.left") { router.open(.person(id)) }.primaryAction()
        } else if isLive {
            ConnectButton(id: id)
        }
    }

    @ViewBuilder
    private var saving: some View {
        if isLive, person?.isSaved != true {
            Section {
                if account.canSaveDirectly(id) {
                    Button("Save", systemImage: "person.crop.circle.badge.plus") {
                        if account.saveDirectly(id) { model.toast = String(localized: "Saved to People Met") }
                    }
                } else {
                    Label("View only", systemImage: "eye")
                }
                SaveProfilesButton(id: id)
            } footer: {
                if !account.canSaveDirectly(id) {
                    Text(person?.isConnected == true
                        ? "Direct saving is off. You can save each other if you both agree."
                        : "Direct saving is off. After connecting, you can save each other if you both agree.")
                }
            }
        }
    }

    @ViewBuilder
    private var meeting: some View {
        if let last = person?.meetings.last {
            Section("Last meeting") {
                Label(last.date.formatted(date: .long, time: .shortened), systemImage: "calendar")
                if let place = last.place { Label(place, systemImage: "mappin.and.ellipse") }
                Button(last.place == nil ? "Add place" : "Edit place") { editedMeeting = last }
            }
        } else {
            Section {} footer: { Text("Meeting details are private.") }
        }
    }

    private func actions(_ card: ProfileCard) -> some View {
        Menu("Contact actions", systemImage: "ellipsis") {
            if person?.isConnected == true {
                Button("End connection", systemImage: "person.crop.circle.badge.xmark", role: .destructive) { confirmsEnd = true }
            }
            if person?.isSaved == true {
                Button("Remove contact", systemImage: "trash", role: .destructive) { confirmsRemoval = true }
            }
            Button("Block", systemImage: "hand.raised", role: .destructive) { confirmsBlock = true }
        }
        .confirmation(
            "End connection", isPresented: $confirmsEnd,
            message: "You’ll need to connect again to chat. You can still read this chat until its messages expire. Any saved contact stays in People Met."
        ) { account.endConnection(id) }
        .confirmation(
            "Remove contact", isPresented: $confirmsRemoval,
            message: "This erases the saved profile, meeting details, connection and chat on this device. You can’t recover them from a backup."
        ) {
            router.close(id)
            account.removePerson(id)
        }
        .confirmation(
            "Block", isPresented: $confirmsBlock,
            message: "This ends the connection and hides this person for this profile. They won’t be notified."
        ) {
            router.close(id)
            account.block(GroupMember(card))
        }
    }
}

/// Requests a connection, or shows where the request stands.
struct ConnectButton: View {
    let id: ProfileID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        if account.state.requests.contains(where: { $0.card.id == id && $0.kind == .connect }) {
            Button("Review request") { router.tab = .activity }.primaryAction()
        } else if account.outgoing[id] == .connect {
            Button("Request sent", systemImage: "checkmark") {}.secondaryAction().disabled(true)
        } else {
            Button("Connect", systemImage: "person.badge.plus") {
                Task {
                    if !(await account.requestConnection(id)) { model.toast = String(localized: "Not delivered. They may be out of reach.") }
                }
            }
            .primaryAction()
            .disabled(account.live[id] == nil)
        }
    }
}

/// Asks a connected person to save each other's profile.
struct SaveProfilesButton: View {
    let id: ProfileID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        if account.live[id] != nil, account.person(id)?.isConnected == true, account.person(id)?.isSaved != true {
            if account.state.requests.contains(where: { $0.card.id == id && $0.kind == .save }) {
                Button("Review save request") { router.tab = .activity }
            } else if account.outgoing[id] == .save {
                Text("Request sent").foregroundStyle(Color(.slate))
            } else {
                Button("Save profiles", systemImage: "person.2.badge.plus") {
                    Task {
                        if !(await account.requestSave(id)) { model.toast = String(localized: "Not delivered. They may be out of reach.") }
                    }
                }
            }
        }
    }
}

/// Sends one emoji without starting a conversation.
private struct SendEmojiView: View {
    let id: ProfileID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var other = ""
    @State private var isSending = false

    private static let emoji = ["👋", "😊", "❤️", "🙌", "✨", "🔥", "👏", "☕️", "🤝", "🌻", "😎", "👋🏽"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("Only \(account.name(of: id)) will see this interaction.")
                        .foregroundStyle(Color(.slate))
                        .multilineTextAlignment(.center)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 12) {
                        ForEach(Self.emoji, id: \.self) { emoji in
                            Button { send(emoji) } label: { Text(emoji).font(.largeTitle).frame(width: 60, height: 60) }
                                .buttonStyle(.plain)
                                .background(Color(.pebble), in: .rect(cornerRadius: 18))
                        }
                    }
                    HStack {
                        TextField("Another emoji", text: $other)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: other) { _, text in
                                // Keep the newest emoji only.
                                let last = text.last.map(String.init) ?? ""
                                let valid = TextRules.isSingleEmoji(last) ? last : ""
                                if valid != text { other = valid }
                            }
                        Button("Send") { send(other) }.disabled(other.isEmpty)
                    }
                }
                .padding(24)
                .disabled(isSending)
            }
            .navigationTitle("Send Emoji")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
        .presentationDetents([.medium, .large])
    }

    private func send(_ emoji: String) {
        isSending = true
        Task {
            let isDelivered = await account.sendEmoji(emoji, to: id)
            dismiss()
            model.toast = isDelivered
                ? String(localized: "\(emoji) sent") : String(localized: "Not delivered. They may be out of reach.")
        }
    }
}

private struct PlaceEditor: View {
    let id: ProfileID
    let meeting: Meeting
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var place = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Where did you meet?", text: $place).accessibilityLabel("Meeting place")
            }
            .orbitForm()
            .navigationTitle(meeting.place == nil ? "Add place" : "Edit place")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        account.setPlace(place, meeting: meeting.id, of: id)
                        dismiss()
                    }
                }
            }
            .onAppear { place = meeting.place ?? "" }
        }
        .presentationDetents([.medium])
    }
}
