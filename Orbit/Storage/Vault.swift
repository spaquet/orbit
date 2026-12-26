import CryptoKit
import Foundation

/// Encrypted files of one local profile. Destroying the profile's key makes them unreadable.
nonisolated struct Vault {
    let directory: URL
    private let key: SymmetricKey

    init(directory: URL, key: SymmetricKey) throws {
        self.directory = directory
        self.key = key
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    func save<T: Encodable>(_ value: T, as name: String) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        // A wrapper keeps the root a dictionary, as property lists require.
        try saveData(encoder.encode(["value": value]), as: name)
    }

    func load<T: Decodable>(_ type: T.Type, from name: String) throws -> T? {
        guard let data = try loadData(name) else { return nil }
        return try PropertyListDecoder().decode([String: T].self, from: data)["value"]
    }

    func saveData(_ data: Data, as name: String) throws {
        // Binding the name prevents one file from standing in for another.
        let sealed = try ChaChaPoly.seal(data, using: key, authenticating: Data(name.utf8)).combined
        // Messages can arrive while the device is locked, so files open after the first unlock.
        try sealed.write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func loadData(_ name: String) throws -> Data? {
        let url = url(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let box = try ChaChaPoly.SealedBox(combined: Data(contentsOf: url))
        return try ChaChaPoly.open(box, using: key, authenticating: Data(name.utf8))
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: url(name))
    }

    private func url(_ name: String) -> URL {
        directory.appending(path: name, directoryHint: .notDirectory)
    }
}
