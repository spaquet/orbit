import CryptoKit
import Foundation

/// Encrypted files of one local profile. Destroying the profile's key makes them unreadable.
nonisolated struct Vault {
    let directory: URL
    private let key: SymmetricKey

    /// Opens a folder, creating it when needed, and excludes it from backups.
    init(directory: URL, key: SymmetricKey) throws {
        self.directory = directory
        self.key = key
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    /// Encrypts a value and replaces the file of that name.
    func save<T: Encodable>(_ value: T, as name: String) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        // !!!: Workaround. A property list needs an array or dictionary at its root, so single values fail to encode.
        // Stored files depend on this wrapper. Removing it makes them unreadable.
        try saveData(encoder.encode(["value": value]), as: name)
    }

    /// Decrypts a value.
    ///
    /// - Returns: `nil` when the file doesn't exist.
    /// - Throws: An error when the file exists but can't be read, decrypted or decoded.
    func load<T: Decodable>(_ type: T.Type, from name: String) throws -> T? {
        guard let data = try loadData(name) else { return nil }
        return try PropertyListDecoder().decode([String: T].self, from: data)["value"]
    }

    /// Encrypts raw bytes, such as an image.
    func saveData(_ data: Data, as name: String) throws {
        // Binding the name prevents one file from standing in for another.
        let sealed = try ChaChaPoly.seal(data, using: key, authenticating: Data(name.utf8)).combined
        // !!!: Keep this protection level. Messages can arrive while the device is locked, and `.complete` would make every
        // write fail then. The content is encrypted with a key of its own as well.
        try sealed.write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Decrypts raw bytes. Returns `nil` when the file doesn't exist.
    func loadData(_ name: String) throws -> Data? {
        let url = url(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let box = try ChaChaPoly.SealedBox(combined: Data(contentsOf: url))
        return try ChaChaPoly.open(box, using: key, authenticating: Data(name.utf8))
    }

    /// Deletes a file. A missing file is not an error.
    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: url(name))
    }

    private func url(_ name: String) -> URL {
        directory.appending(path: name, directoryHint: .notDirectory)
    }
}
