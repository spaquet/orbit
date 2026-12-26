import Foundation
import Observation

/// App-wide state: local profiles, which one is selected, and whether it is shared.
@Observable
final class OrbitModel {
    let lock = AppLock()
    let radio: BluetoothRadio
    let notifier = Notifier()
    var toast: String?

    private(set) var profiles: [LocalProfile] = []
    /// The selected profile with its own contacts, chats and groups.
    private(set) var account: Account?
    /// The person's choice. Bluetooth can still be off.
    private(set) var isSharing = false
    @ObservationIgnored private let mesh: Mesh
    @ObservationIgnored private var isDeleting = false
    @ObservationIgnored private let store = ProfileStore.standard()

    private enum Setting {
        static let selected = "selectedProfile"
        static let sharing = "isSharing"
    }

    init() {
        radio = BluetoothRadio()
        mesh = Mesh(links: radio)
        let ids = store.ids()
        if ids.isEmpty { Keychain.removeAll() }
        for id in ids {
            guard let (_, vault) = try? store.open(id),
                  let profile = try? vault.load(LocalProfile.self, from: "profile") else { continue }
            profiles.append(profile)
        }
        sortProfiles()
        let saved = UserDefaults.standard.string(forKey: Setting.selected).flatMap(UUID.init(uuidString:))
        let selected = profiles.first { $0.id == saved }
        // Sharing continues only for the profile it was turned on for.
        isSharing = selected != nil && UserDefaults.standard.bool(forKey: Setting.sharing)
        load(selected ?? profiles.first)
        startMesh()
    }

    /// Whether people nearby can see the selected profile right now.
    var isVisible: Bool { isSharing && radio.status == .on }

    // MARK: Profiles

    private func sortProfiles() {
        profiles.sort { $0.card.name.localizedStandardCompare($1.card.name) == .orderedAscending }
    }

    private func load(_ profile: LocalProfile?) {
        account = nil
        notifier.clearAll()
        UserDefaults.standard.set(profile?.id.uuidString, forKey: Setting.selected)
        guard let profile, let (keys, vault) = try? store.open(profile.id) else { return }
        let account = Account(profile: profile, keys: keys, vault: vault, mesh: mesh)
        account.onAlert = { [weak self] in self?.notify($0) }
        account.onResolved = { [weak self] in self?.resolve($0) }
        self.account = account
        notifier.setBadge(account.pendingCount)
    }

    func photo(of profile: LocalProfile) -> Data? {
        if profile.id == account?.localID { return account?.image(profile.card.photo) }
        guard let hash = profile.card.photo, let (_, vault) = try? store.open(profile.id) else { return nil }
        return try? vault.loadData("image-" + hash.hex)
    }

    /// Adds a profile and selects it. Sharing starts off unless the person asked for it.
    func createProfile(_ draft: ProfileDraft, sharing: Bool = false) throws {
        let keys = ProfileKeys()
        let (id, vault) = try store.create(keys)
        var card = ProfileCard(noiseKey: keys.noiseKey, signingKey: keys.signingKey, name: "")
        draft.apply(to: &card)
        let profile = LocalProfile(id: id, card: card, prefersEphemeral: draft.prefersEphemeral)
        do {
            if let photo = draft.photo, let hash = card.photo { try vault.saveData(photo, as: "image-" + hash.hex) }
            try vault.save(profile, as: "profile")
        } catch {
            store.erase(id)
            throw error
        }
        profiles.append(profile)
        sortProfiles()
        select(id, sharing: sharing && radio.status == .on)
    }

    /// Changes the active profile. The previous one disappears from people nearby.
    func select(_ id: UUID, sharing: Bool = false) {
        guard id != account?.localID, let profile = profiles.first(where: { $0.id == id }) else { return }
        account?.endVisits()
        account?.stopSharing()
        mesh.stop()
        load(profile)
        setSharing(sharing)
    }

    func updateProfile(_ draft: ProfileDraft) throws {
        guard let account else { return }
        var profile = account.profile
        let oldPhoto = profile.card.photo
        draft.apply(to: &profile.card)
        profile.prefersEphemeral = draft.prefersEphemeral
        profile.card.photo = try account.storeImage(draft.photo)
        try account.vault.save(profile, as: "profile")
        account.profile = profile
        if oldPhoto != profile.card.photo { account.dropImage(oldPhoto) }
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) { profiles[index] = profile }
        sortProfiles()
        if isSharing { mesh.cardChanged() }
    }

    /// Erases the selected profile with everything it holds on this device.
    func deleteProfile() async {
        guard let account, !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        let id = account.localID
        if isVisible, !account.live.isEmpty {
            // Give reachable admins a moment to learn that this member left.
            account.leaveAllGroups()
            try? await Task.sleep(for: .seconds(1))
        }
        guard self.account?.localID == id else { return }
        account.stopSharing()
        mesh.stop()
        store.erase(id)
        profiles.removeAll { $0.id == id }
        load(profiles.first)
        setSharing(false)
    }

    // MARK: Sharing

    func setSharing(_ shares: Bool) {
        isSharing = shares && account != nil
        UserDefaults.standard.set(isSharing, forKey: Setting.sharing)
        if !isSharing { account?.stopSharing() }
        startMesh()
    }

    /// Takes part as the shared profile, or relays without any identity.
    private func startMesh() {
        guard let account, radio.status != .notAsked || isSharing else { return }
        mesh.run(as: isSharing ? account.keys : nil, delegate: isSharing ? account : nil)
    }

    /// Bluetooth keeps working in the background as far as iOS allows. Everything readable is cleared.
    func enterBackground() {
        account?.endVisits()
        PhotoCache.clear()
        radio.setInBackground(true)
    }

    func enterForeground() {
        radio.setInBackground(false)
        account?.purge()
        Task { await notifier.refresh() }
    }

    // MARK: Alerts

    private func notify(_ alert: Alert) {
        guard let account else { return }
        let isAboutActivity = switch alert {
        case .message, .groupMessage: false
        default: true
        }
        if isAboutActivity, account.isActivityVisible {
            account.activitySeen()
            notifier.setBadge(account.pendingCount)
        } else {
            notifier.post(alert, profile: account.localID, badge: account.pendingCount)
        }
    }

    private func resolve(_ thread: UUID?) {
        guard let account else { return }
        if thread != nil || !account.hasActivity {
            notifier.clear(thread, badge: account.pendingCount)
        } else {
            notifier.setBadge(account.pendingCount)
        }
    }
}
