import CryptoKit
import Foundation

/// Noise_XX_25519_ChaChaPoly_SHA256, built on CryptoKit primitives.
nonisolated struct NoiseHandshake {
    /// A message in the wrong order, or a key that must not be used.
    enum Failure: Error {
        case outOfOrder, invalid
    }

    static let messageLengths = (first: 32, second: 96, third: 64)
    private static let name = Data("Noise_XX_25519_ChaChaPoly_SHA256".utf8)

    private let isInitiator: Bool
    private let staticKey: Curve25519.KeyAgreement.PrivateKey
    private let ephemeral: Curve25519.KeyAgreement.PrivateKey
    private(set) var remoteStatic: Data?
    private var remoteEphemeral: Data?
    private var step = 0

    private var chainingKey = Self.name
    private(set) var hash = Self.name
    private var key: SymmetricKey?
    private var nonce: UInt64 = 0

    /// Prepares one handshake.
    ///
    /// - Parameters:
    ///   - isInitiator: Whether this side sends the first message.
    ///   - staticKey: The profile's own key.
    ///   - prologue: Bytes both sides must agree on, which bind the protocol version.
    ///   - ephemeral: Pass a key only to check published test vectors. Reusing one breaks the security of the session.
    init(isInitiator: Bool, staticKey: Curve25519.KeyAgreement.PrivateKey, prologue: Data,
         ephemeral: Curve25519.KeyAgreement.PrivateKey = .init()) {
        self.isInitiator = isInitiator
        self.staticKey = staticKey
        self.ephemeral = ephemeral
        mixHash(prologue)
    }

    var isComplete: Bool { step == 3 }

    /// Produces this side's next message.
    mutating func write(_ payload: Data = Data()) throws -> Data {
        guard isInitiator == (step % 2 == 0), step < 3 else { throw Failure.outOfOrder }
        var message = Data()
        if step < 2 {
            let publicKey = ephemeral.publicKey.rawRepresentation
            message += publicKey
            mixHash(publicKey)
        }
        switch step {
        case 1:
            try mix(ephemeral, remoteEphemeral)
            message += try encryptAndHash(staticKey.publicKey.rawRepresentation)
            try mix(staticKey, remoteEphemeral)
        case 2:
            message += try encryptAndHash(staticKey.publicKey.rawRepresentation)
            try mix(staticKey, remoteEphemeral)
        default: break
        }
        message += try encryptAndHash(payload)
        step += 1
        return message
    }

    /// Processes the other side's next message.
    ///
    /// - Returns: Its payload.
    /// - Throws: An error when it isn't authentic. Discard the handshake then.
    mutating func read(_ message: Data) throws -> Data {
        guard isInitiator == (step % 2 == 1), step < 3 else { throw Failure.outOfOrder }
        var reader = ByteReader(message)
        if step < 2 {
            let publicKey = try reader.raw(32)
            remoteEphemeral = publicKey
            mixHash(publicKey)
        }
        switch step {
        case 1:
            try mix(ephemeral, remoteEphemeral)
            remoteStatic = try decryptAndHash(reader.raw(48))
            try mix(ephemeral, remoteStatic)
        case 2:
            remoteStatic = try decryptAndHash(reader.raw(48))
            try mix(ephemeral, remoteStatic)
        default: break
        }
        let payload = try decryptAndHash(reader.rest())
        step += 1
        return payload
    }

    /// The transport keys, valid once all three messages are exchanged.
    func split() throws -> NoiseTransport {
        guard isComplete else { throw Failure.outOfOrder }
        let (first, second) = Self.derive(chainingKey, Data())
        return isInitiator
            ? NoiseTransport(sendKey: SymmetricKey(data: first), receiveKey: SymmetricKey(data: second))
            : NoiseTransport(sendKey: SymmetricKey(data: second), receiveKey: SymmetricKey(data: first))
    }

    private mutating func mix(_ secret: Curve25519.KeyAgreement.PrivateKey, _ remote: Data?) throws {
        guard let remote else { throw Failure.outOfOrder }
        let shared = try secret.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: remote)).withUnsafeBytes { Data($0) }
        // !!!: Security check. A low-order public key yields an all-zero secret that anyone can predict. Don't rely on
        // CryptoKit to reject it.
        guard shared.contains(where: { $0 != 0 }) else { throw Failure.invalid }
        let (next, keyData) = Self.derive(chainingKey, shared)
        chainingKey = next
        key = SymmetricKey(data: keyData)
        nonce = 0
    }

    private mutating func mixHash(_ data: Data) {
        hash = Data(SHA256.hash(data: hash + data))
    }

    private mutating func encryptAndHash(_ plaintext: Data) throws -> Data {
        guard let key else {
            mixHash(plaintext)
            return plaintext
        }
        let ciphertext = try NoiseTransport.seal(plaintext, key: key, counter: nonce, authenticating: hash)
        nonce += 1
        mixHash(ciphertext)
        return ciphertext
    }

    private mutating func decryptAndHash(_ ciphertext: Data) throws -> Data {
        guard let key else {
            mixHash(ciphertext)
            return ciphertext
        }
        let plaintext = try NoiseTransport.open(ciphertext, key: key, counter: nonce, authenticating: hash)
        nonce += 1
        mixHash(ciphertext)
        return plaintext
    }

    private static func derive(_ chainingKey: Data, _ input: Data) -> (Data, Data) {
        let temporary = SymmetricKey(data: HMAC<SHA256>.authenticationCode(for: input, using: SymmetricKey(data: chainingKey)))
        let first = Data(HMAC<SHA256>.authenticationCode(for: Data([1]), using: temporary))
        let second = Data(HMAC<SHA256>.authenticationCode(for: first + [2], using: temporary))
        return (first, second)
    }
}

/// Encrypts after the handshake. Packets carry their counter, because a mesh can reorder or lose them.
nonisolated struct NoiseTransport {
    private static let window: UInt64 = 1_024

    private let sendKey: SymmetricKey
    private let receiveKey: SymmetricKey
    private var sendCounter: UInt64 = 0
    private var highest: UInt64?
    private var received: Set<UInt64> = []

    /// Creates one direction for sending and one for receiving.
    init(sendKey: SymmetricKey, receiveKey: SymmetricKey) {
        self.sendKey = sendKey
        self.receiveKey = receiveKey
    }

    /// Encrypts with the next counter, which is never used twice with the same key.
    mutating func seal(_ plaintext: Data) throws -> (counter: UInt64, ciphertext: Data) {
        defer { sendCounter += 1 }
        return (sendCounter, try Self.seal(plaintext, key: sendKey, counter: sendCounter, authenticating: Data()))
    }

    /// Decrypts a packet once.
    ///
    /// - Throws: An error for a replay, a packet older than the window or changed content.
    mutating func open(_ ciphertext: Data, counter: UInt64) throws -> Data {
        if let highest {
            guard counter > highest || highest - counter < Self.window, !received.contains(counter) else { throw WireError.invalid }
        }
        let plaintext = try Self.open(ciphertext, key: receiveKey, counter: counter, authenticating: Data())
        // !!!: Security check. Record the counter only after decryption succeeded. Otherwise anyone could block real packets
        // by sending invalid ones with their counters.
        received.insert(counter)
        let top = max(highest ?? 0, counter)
        highest = top
        if received.count > Int(Self.window) { received = received.filter { top - $0 < Self.window } }
        return plaintext
    }

    fileprivate static func seal(_ plaintext: Data, key: SymmetricKey, counter: UInt64, authenticating data: Data) throws -> Data {
        let box = try ChaChaPoly.seal(plaintext, using: key, nonce: nonce(counter), authenticating: data)
        return box.ciphertext + box.tag
    }

    fileprivate static func open(_ ciphertext: Data, key: SymmetricKey, counter: UInt64, authenticating data: Data) throws -> Data {
        guard ciphertext.count >= 16 else { throw WireError.truncated }
        let box = try ChaChaPoly.SealedBox(
            nonce: nonce(counter), ciphertext: ciphertext.dropLast(16), tag: ciphertext.suffix(16))
        return try ChaChaPoly.open(box, using: key, authenticating: data)
    }

    private static func nonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
        try ChaChaPoly.Nonce(data: Data(count: 4) + withUnsafeBytes(of: counter.littleEndian) { Data($0) })
    }
}
