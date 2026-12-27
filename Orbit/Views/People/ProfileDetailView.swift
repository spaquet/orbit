import SwiftUI

/// Someone's public profile with everything this profile may do with it.
struct ProfileDetailView: View {
    let id: ProfileID
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var sendsEmoji = false
    @State private var editedMeeting: Meeting?
    @State private var showsDetails = false

    private var person: Person? { account.person(id) }
    private var isLive: Bool { account.live[id] != nil }

    var body: some View {
        if let card = account.card(id), !account.isBlocked(id) {
            CardForm {
                Section { hero(card).bareRow() }
                if isLive || person?.isSaved == true, !card.bio.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("About").font(.headline).accessibilityAddTraits(.isHeader)
                            Text(BioMarkup.attributed(card.bio)).lineSpacing(3)
                        }
                        .padding(.vertical, 4)
                    }
                }
                if person?.isSaved == true { meeting }
                Section { LabeledContent { Text(id.short) } label: { Label("Profile ID", systemImage: "number") } }
                Section {
                    Button("Contact actions") { showsDetails = true }.fontWeight(.medium).padding(.vertical, 8).bareRow()
                }
            }
            .orbitForm(backdrop: Aura().frame(height: 400).mask(fade))
            .navigationTitle(card.name)
            .navigationBarTitleDisplayMode(.inline)
            // The name is already below the portrait. The title still names this screen for the back button and VoiceOver.
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Profile details", systemImage: "info.circle") { showsDetails = true }
                }
            }
            .sheet(isPresented: $sendsEmoji) { SendEmojiView(id: id) }
            .sheet(item: $editedMeeting) { PlaceEditor(id: id, meeting: $0) }
            .sheet(isPresented: $showsDetails) { ContactDetailsView(card: card) }
        } else {
            ContentUnavailableView(
                "Profile unavailable", systemImage: "person.2", description: Text("This person is no longer nearby."))
        }
    }

    private var fade: some View {
        LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
    }

    private func hero(_ card: ProfileCard) -> some View {
        VStack(spacing: 12) {
            Avatar(photo: account.photo(of: id), size: 117).portraitRing()
            Text(card.name).font(.title.bold()).multilineTextAlignment(.center)
            HStack(spacing: 6) {
                Image(systemName: isLive ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                    .foregroundStyle(isLive ? Color(.liveTeal) : Color(.slate))
                    .accessibilityHidden(true)
                ReachLabel(id: id)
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
            saving
        }
        // Room for the outline of the buttons, which the row would clip.
        .padding(.horizontal, 2)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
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
            if account.canSaveDirectly(id) {
                Button("Save") {
                    if account.saveDirectly(id) { model.toast = String(localized: "Saved to People Met") }
                }
                .softAction()
            } else {
                Text(person?.isConnected == true
                    ? "View only · Direct saving is off. You can save each other if you both agree."
                    : "View only · Direct saving is off. After connecting, you can save each other if you both agree.")
                    .font(.footnote)
                    .foregroundStyle(Color(.slate))
                    .multilineTextAlignment(.center)
            }
        }
        SaveProfilesButton(id: id).padding(.vertical, 4)
    }

    @ViewBuilder
    private var meeting: some View {
        if let last = person?.meetings.last {
            Section {
                Label(last.date.formatted(date: .long, time: .shortened), systemImage: "calendar")
                if let place = last.place {
                    HStack {
                        Label(place, systemImage: "mappin.and.ellipse")
                        Spacer()
                        Button("Edit place", systemImage: "pencil") { editedMeeting = last }
                            .labelStyle(.iconOnly)
                    }
                } else {
                    Button("Add place") { editedMeeting = last }
                }
            } header: {
                SectionHeading("Last meeting")
            }
        } else {
            Section {} footer: { Text("Meeting details are private.") }
        }
    }
}

/// Identity, meeting permission and every action that ends contact with someone.
private struct ContactDetailsView: View {
    let card: ProfileCard
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRemoval = false
    @State private var confirmsEnd = false
    @State private var confirmsBlock = false

    private var id: ProfileID { card.id }

    var body: some View {
        let person = account.person(id)
        NavigationStack {
            CardForm {
                Section {
                    LabeledContent { Text(id.short) } label: { Label("Profile ID", systemImage: "number") }
                    LabeledContent { Text(card.allowsMeetingDetails ? "Allowed" : "Private") } label: {
                        Label("Meeting details", systemImage: "lock")
                    }
                    if person?.isSaved == true { Button("Remove contact", role: .destructive) { confirmsRemoval = true } }
                    if person?.isConnected == true { Button("End connection", role: .destructive) { confirmsEnd = true } }
                    Button("Block", role: .destructive) { confirmsBlock = true }
                } footer: {
                    if person?.isSaved == true { Text("Saved for \(account.profile.card.name).") } else { Text("Not saved.") }
                }
                .listRowBackground(Color(.cloud))
            }
            .orbitForm()
            .navigationTitle("Profile details")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
        .compactSheet()
        .confirmation(
            "End connection", isPresented: $confirmsEnd,
            message: "You’ll need to connect again to chat. You can still read this chat until its messages expire. Any saved contact stays in People Met."
        ) {
            dismiss()
            account.endConnection(id)
        }
        .confirmation(
            "Remove contact", isPresented: $confirmsRemoval,
            message: "This erases the saved profile, meeting details, connection and chat on this device. You can’t recover them from a backup."
        ) {
            dismiss()
            router.close(id)
            account.removePerson(id)
        }
        .confirmation(
            "Block", isPresented: $confirmsBlock,
            message: "This ends the connection and hides this person for this profile. They won’t be notified."
        ) {
            dismiss()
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
            Button("Connect") {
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
        if account.live[id] != nil, account.person(id)?.isConnected == true, account.person(id)?.savedEachOther != true {
            if account.state.requests.contains(where: { $0.card.id == id && $0.kind == .save }) {
                Button("Review save request") { router.tab = .activity }.fontWeight(.medium)
            } else if account.outgoing[id] == .save {
                Text("Request sent").foregroundStyle(Color(.slate))
            } else {
                Button("Save profiles") {
                    Task {
                        if !(await account.requestSave(id)) { model.toast = String(localized: "Not delivered. They may be out of reach.") }
                    }
                }
                .fontWeight(.medium)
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
                    LazyVGrid(columns: Array(repeating: GridItem(), count: 4), spacing: 4) {
                        ForEach(Self.emoji, id: \.self) { emoji in
                            Button { send(emoji) } label: { Text(emoji).font(.largeTitle).frame(maxWidth: .infinity, minHeight: 60).contentShape(.rect) }
                                .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        TextField("Another emoji", text: $other)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color(.cloud), in: .rect(cornerRadius: 16))
                            .onChange(of: other) { _, text in
                                // Keep the newest emoji only.
                                let last = text.last.map(String.init) ?? ""
                                let valid = TextRules.isSingleEmoji(last) ? last : ""
                                if valid != text { other = valid }
                            }
                        Button("Send") { send(other) }.fontWeight(.semibold).disabled(other.isEmpty)
                    }
                }
                .padding(24)
                .disabled(isSending)
            }
            .navigationTitle("Send Emoji")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
        }
        .compactSheet()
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
            CardForm {
                Section {
                    TextField("Where did you meet?", text: $place).accessibilityLabel("Meeting place").listRowBackground(Color(.cloud))
                }
                Section {
                    Button("Save") {
                        account.setPlace(place, meeting: meeting.id, of: id)
                        dismiss()
                    }
                    .primaryAction()
                    .bareRow()
                }
            }
            .orbitForm()
            .navigationTitle(meeting.place == nil ? "Add place" : "Edit place")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .onAppear { place = meeting.place ?? "" }
        }
        .compactSheet()
    }
}
