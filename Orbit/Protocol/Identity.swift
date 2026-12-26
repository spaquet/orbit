import CryptoKit
import Foundation

/// Hash of a profile's two public keys. Compare the full value, never the short form.
nonisolated struct ProfileID: FixedBytes {
    static let count = 32
    let bytes: Data

    init(checked: Data) { bytes = checked }

    /// Derives the ID from both public keys, so neither can be exchanged separately.
    init(noiseKey: Data, signingKey: Data) {
        var hash = SHA256()
        hash.update(data: Data("orbit-profile-v1".utf8))
        hash.update(data: noiseKey)
        hash.update(data: signingKey)
        bytes = Data(hash.finalize())
    }

    /// For display only.
    var short: String {
        let hex = bytes.prefix(4).hex
        return hex.prefix(4) + "-" + hex.suffix(4)
    }
}

/// Private keys of one local profile. Each profile has its own independent set.
nonisolated struct ProfileKeys: Sendable {
    let agreement: Curve25519.KeyAgreement.PrivateKey
    let signing: Curve25519.Signing.PrivateKey
    let storage: SymmetricKey

    /// Generates new random keys.
    init() {
        agreement = .init()
        signing = .init()
        storage = SymmetricKey(size: .bits256)
    }

    /// Restores keys read from the Keychain.
    init(serialized: Data) throws {
        var reader = ByteReader(serialized)
        agreement = try .init(rawRepresentation: reader.raw(32))
        signing = try .init(rawRepresentation: reader.raw(32))
        storage = SymmetricKey(data: try reader.raw(32))
        try reader.expectEnd()
    }

    var serialized: Data {
        agreement.rawRepresentation + signing.rawRepresentation + storage.withUnsafeBytes { Data($0) }
    }

    var noiseKey: Data { agreement.publicKey.rawRepresentation }
    var signingKey: Data { signing.publicKey.rawRepresentation }
}

/// Public content of a profile, exchanged inside an encrypted session.
nonisolated struct ProfileCard: Codable, Hashable, Identifiable, Sendable {
    let id: ProfileID
    let noiseKey: Data
    let signingKey: Data
    var name: String
    var bio = ""
    /// SHA-256 of the standardized photo.
    var photo: Data?
    var allowsMeetingDetails = true
    var allowsSaving = true

    /// Creates a card and derives its ID from the keys.
    init(noiseKey: Data, signingKey: Data, name: String) {
        id = ProfileID(noiseKey: noiseKey, signingKey: signingKey)
        self.noiseKey = noiseKey
        self.signingKey = signingKey
        self.name = name
    }

    /// The minimum an unsaved connection needs.
    var essentials: ProfileCard {
        ProfileCard(noiseKey: noiseKey, signingKey: signingKey, name: name)
    }
}
