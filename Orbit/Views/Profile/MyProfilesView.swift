import SwiftUI

/// Local profiles, sharing and settings.
struct MyProfilesView: View {
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.settingColumn) {
            CardList(selection: $router.setting) {
                Section {
                    ForEach(model.profiles) { profile in
                        Button { model.select(profile.id) } label: { row(profile) }.buttonStyle(.plain)
                    }
                }
                Section {
                    Toggle("Share this profile", isOn: Binding { model.isSharing } set: { shares in
                        model.setSharing(shares)
                        model.toast = shares
                            ? (model.isVisible ? String(localized: "Your profile is visible nearby") : String(localized: "Sharing starts when Bluetooth is on"))
                            : String(localized: "Your profile is hidden")
                    })
                } footer: {
                    Text("Switching profiles stops sharing. Contacts, chats and interactions stay separate.")
                }
                Section {
                    NavigationLink(value: Router.Setting.notifications) { Label("Notifications", systemImage: "bell") }
                        .selectableRow(router.setting == .notifications)
                    NavigationLink(value: Router.Setting.privacy) { Label("Message privacy", systemImage: "lock") }
                        .selectableRow(router.setting == .privacy)
                    NavigationLink(value: Router.Setting.mesh) { Label("Bluetooth mesh", systemImage: "antenna.radiowaves.left.and.right") }
                        .selectableRow(router.setting == .mesh)
                    NavigationLink(value: Router.Setting.blocked) { Label("Blocked people", systemImage: "hand.raised") }
                        .selectableRow(router.setting == .blocked)
                } header: {
                    SectionHeading("Preferences")
                }
            }
            .listStyle(.insetGrouped)
            .orbitForm()
            .navigationTitle("My profiles")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Edit profile", systemImage: "pencil") { router.sheet = .editProfile }
                        .labelStyle(.iconOnly)
                    Button("Add profile", systemImage: "plus") { router.sheet = .createProfile }
                }
            }
        } detail: {
            NavigationStack {
                switch router.setting {
                case .notifications: NotificationSettingsView()
                case .privacy: MessagePrivacyView()
                case .mesh: MeshStatusView()
                case .blocked: BlockedPeopleView()
                case nil:
                    let card = account.profile.card
                    ProfilePreview(name: card.name, bio: card.bio, photo: account.image(card.photo))
                }
            }
        }
    }

    private func row(_ profile: LocalProfile) -> some View {
        let isSelected = profile.id == account.localID
        return HStack(spacing: 13) {
            Avatar(photo: model.photo(of: profile))
            VStack(alignment: .leading, spacing: 3) {
                Text(profile.card.name).fontWeight(.semibold)
                Text(status(isSelected)).font(.subheadline)
                    .foregroundStyle(isSelected && model.isVisible ? Color(.liveTeal) : Color(.slate))
            }
            Spacer()
            if isSelected { Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func status(_ isSelected: Bool) -> LocalizedStringKey {
        guard isSelected else { return "Inactive" }
        if model.isVisible { return "Sharing now" }
        return model.isSharing ? "Waiting for Bluetooth" : "Selected · Hidden"
    }
}
