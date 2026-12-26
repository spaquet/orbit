import Foundation
import Observation

/// App-wide state: local profiles, which one is selected, and whether it is shared.
@Observable
final class OrbitModel {
    let lock = AppLock()
    let radio = BluetoothRadio()
    let notifier = Notifier()
    var toast: String?

    private(set) var profiles: [LocalProfile] = []
    private(set) var selectedID: UUID?
    private(set) var isSharing = false
    @ObservationIgnored private let store = ProfileStore.standard()
    @ObservationIgnored private var vaults: [UUID: Vault] = [:]

    private enum Setting {
        static let selected = "selectedProfile"
    }

    init() {
        let ids = store.ids()
        if ids.isEmpty { Keychain.removeAll() }
        for id in ids {
            guard let (_, vault) = try? store.open(id),
                  let profile = try? vault.load(LocalProfile.self, from: "profile") else { continue }
            vaults[id] = vault
            profiles.append(profile)
        }
        profiles.sort { $0.card.name.localizedStandardCompare($1.card.name) == .orderedAscending }
        let saved = UserDefaults.standard.string(forKey: Setting.selected).flatMap(UUID.init(uuidString:))
        selectedID = profiles.first { $0.id == saved }?.id ?? profiles.first?.id
        if selectedID != nil, radio.status != .notAsked { radio.activate() }
    }

    var selected: LocalProfile? { profiles.first { $0.id == selectedID } }

    func photo(of profile: LocalProfile) -> Data? {
        profile.card.photo.flatMap { try? vaults[profile.id]?.loadData("image-" + $0.hex) }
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
        vaults[id] = vault
        profiles.append(profile)
        selectedID = id
        UserDefaults.standard.set(id.uuidString, forKey: Setting.selected)
        isSharing = sharing && radio.status == .on
    }
}
