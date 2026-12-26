import Foundation

/// What one local profile keeps about itself.
nonisolated struct LocalProfile: Codable, Identifiable, Hashable, Sendable {
    /// Local to this device. Unrelated to the public profile ID.
    let id: UUID
    var card: ProfileCard
    /// Private composer default. Never shared.
    var prefersEphemeral = false
}

/// Creates, lists and erases local profiles.
nonisolated struct ProfileStore {
    let root: URL

    static func standard() -> ProfileStore {
        ProfileStore(root: .applicationSupportDirectory.appending(path: "Profiles", directoryHint: .isDirectory))
    }

    func ids() -> [UUID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.compactMap(UUID.init(uuidString:))
    }

    func create(_ keys: ProfileKeys) throws -> (id: UUID, vault: Vault) {
        let id = UUID()
        try Keychain.save(keys.serialized, account: id.uuidString)
        return (id, try vault(id, keys))
    }

    func open(_ id: UUID) throws -> (keys: ProfileKeys, vault: Vault)? {
        guard let data = try Keychain.load(account: id.uuidString) else { return nil }
        let keys = try ProfileKeys(serialized: data)
        return (keys, try vault(id, keys))
    }

    func erase(_ id: UUID) {
        Keychain.remove(account: id.uuidString)
        try? FileManager.default.removeItem(at: directory(id))
    }

    private func vault(_ id: UUID, _ keys: ProfileKeys) throws -> Vault {
        try Vault(directory: directory(id), key: keys.storage)
    }

    private func directory(_ id: UUID) -> URL {
        root.appending(path: id.uuidString, directoryHint: .isDirectory)
    }
}
