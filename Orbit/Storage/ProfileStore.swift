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

    /// The store in the app's private Application Support folder.
    static func standard() -> ProfileStore {
        ProfileStore(root: .applicationSupportDirectory.appending(path: "Profiles", directoryHint: .isDirectory))
    }

    /// Identifiers of every profile folder, whether or not its keys can be read now.
    ///
    /// - Throws: An error when the folders exist but can't be listed. Never treat that as having no profiles.
    func ids() throws -> [UUID] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: root.path).compactMap(UUID.init(uuidString:))
    }

    /// Stores new keys and prepares an empty vault.
    func create(_ keys: ProfileKeys) throws -> (id: UUID, vault: Vault) {
        let id = UUID()
        try Keychain.save(keys.serialized, account: id.uuidString)
        return (id, try vault(id, keys))
    }

    /// Opens an existing profile.
    ///
    /// - Returns: `nil` when its keys no longer exist.
    func open(_ id: UUID) throws -> (keys: ProfileKeys, vault: Vault)? {
        guard let data = try Keychain.load(account: id.uuidString) else { return nil }
        let keys = try ProfileKeys(serialized: data)
        return (keys, try vault(id, keys))
    }

    /// Deletes the keys first, so an interruption leaves only unreadable files.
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
