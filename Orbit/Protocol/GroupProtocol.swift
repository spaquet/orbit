import CryptoKit
import Foundation

/// A profile inside a group. The ID always comes from the keys.
nonisolated struct GroupMember: Codable, Hashable, Identifiable, Sendable {
    /// Keeps the largest group state within the fragment limit.
    static let nameLimit = 40

    let id: ProfileID
    let noiseKey: Data
    let signingKey: Data
    let name: String

    /// Creates a member and derives its ID. The name is cleaned and shortened.
    init(noiseKey: Data, signingKey: Data, name: String) {
        id = ProfileID(noiseKey: noiseKey, signingKey: signingKey)
        self.noiseKey = noiseKey
        self.signingKey = signingKey
        self.name = TextRules.name(name, limit: Self.nameLimit)
    }

    /// The public part of a profile that a group needs.
    init(_ card: ProfileCard) {
        self.init(noiseKey: card.noiseKey, signingKey: card.signingKey, name: card.name)
    }

    init(from reader: inout ByteReader) throws {
        self.init(noiseKey: try reader.raw(32), signingKey: try reader.raw(32), name: try reader.text(max: Self.nameLimit))
    }

    func encode(to writer: inout ByteWriter) {
        writer.putRaw(noiseKey)
        writer.putRaw(signingKey)
        writer.putField(name)
    }
}

/// What a nonmember may see of a group.
nonisolated struct GroupSummary: Codable, Hashable, Sendable {
    var isPrivate: Bool
    var name: String
    var image: Data?
    var about = ""

    init(isPrivate: Bool, name: String, image: Data?, about: String = "") {
        self.isPrivate = isPrivate
        self.name = name
        self.image = image
        self.about = about
    }

    init(from reader: inout ByteReader) throws {
        isPrivate = try reader.bool()
        name = TextRules.cleaned(try reader.text(max: TextRules.name))
        image = try reader.optionalHash()
        about = TextRules.cleaned(try reader.text(max: TextRules.groupDescription))
        guard TextRules.isValidName(name), !isPrivate || about.isEmpty else { throw WireError.invalid }
    }

    func encode(to writer: inout ByteWriter) {
        writer.put(isPrivate)
        writer.putField(name)
        writer.putField(image ?? Data())
        writer.putField(about)
    }
}

/// Signed description of a group at one epoch. The signature covers a hash of the key, so an old state can
/// prove a change of admins without revealing its key.
nonisolated struct GroupState: Codable, Hashable, Sendable {
    static let maxMembers = 64
    static let maxAdmins = 16
    static let maxBans = 128

    let id: GroupID
    var epoch: UInt32
    var summary: GroupSummary
    var allowsRequests: Bool
    var isClosed = false
    var admins: [GroupMember]
    /// Private groups only. Includes the admins.
    var members: [GroupMember]
    var bans: [ProfileID] = []
    var keyHash: Data
    /// Key hash of the state this one was made from. Reveals when two admins changed the group at once.
    var parent = Data(count: 32)
    var signer: ProfileID
    var signature = Data()

    init(id: GroupID, summary: GroupSummary, allowsRequests: Bool, creator: GroupMember) {
        self.id = id
        epoch = 0
        self.summary = summary
        self.allowsRequests = allowsRequests
        admins = [creator]
        members = summary.isPrivate ? [creator] : []
        keyHash = Data()
        signer = creator.id
    }

    init(from reader: inout ByteReader) throws {
        id = try reader.id()
        epoch = try reader.int()
        summary = try GroupSummary(from: &reader)
        allowsRequests = try reader.bool()
        isClosed = try reader.bool()
        admins = try reader.list(max: Self.maxAdmins) { try GroupMember(from: &$0) }
        members = try reader.list(max: Self.maxMembers) { try GroupMember(from: &$0) }
        bans = try reader.list(max: Self.maxBans) { try $0.id() }
        keyHash = try reader.raw(32)
        parent = try reader.raw(32)
        signer = try reader.id()
        signature = try reader.raw(64)
        guard summary.isPrivate || members.isEmpty, summary.isPrivate || !allowsRequests,
              Set(admins.map(\.id)).count == admins.count, Set(members.map(\.id)).count == members.count else { throw WireError.invalid }
    }

    func encode(to writer: inout ByteWriter) {
        writer.putRaw(unsigned)
        writer.putRaw(signature)
    }

    private var unsigned: Data {
        var writer = ByteWriter()
        writer.putRaw(id.bytes)
        writer.put(epoch)
        summary.encode(to: &writer)
        writer.put(allowsRequests)
        writer.put(isClosed)
        writer.putList(admins) { $1.encode(to: &$0) }
        writer.putList(members) { $1.encode(to: &$0) }
        writer.putList(bans) { $0.putRaw($1.bytes) }
        writer.putRaw(keyHash)
        writer.putRaw(parent)
        writer.putRaw(signer.bytes)
        return writer.data
    }

    private var signedBytes: Data { Data("orbit-group-v1".utf8) + unsigned }

    /// Commits to the group key and signs every field.
    ///
    /// - Parameters:
    ///   - key: The new group key. Only its hash becomes part of the state.
    ///   - keys: Keys of the admin who made the change.
    mutating func sign(key: Data, by keys: ProfileKeys) throws {
        keyHash = Data(SHA256.hash(data: key))
        signer = ProfileID(noiseKey: keys.noiseKey, signingKey: keys.signingKey)
        signature = try keys.signing.signature(for: signedBytes)
    }

    /// Whether a member's signature covers this state. Says nothing about their role.
    func isSigned(by member: GroupMember) -> Bool {
        member.id == signer && (try? Curve25519.Signing.PublicKey(rawRepresentation: member.signingKey))?
            .isValidSignature(signature, for: signedBytes) == true
    }

    /// Whether an admin of this state signed the newer one.
    func authorizes(_ other: GroupState) -> Bool {
        other.id == id && other.summary.isPrivate == summary.isPrivate
            && admins.contains { other.isSigned(by: $0) }
    }

    /// Whether a received key is the one the signer committed to.
    func matches(key: Data) -> Bool {
        Data(SHA256.hash(data: key)) == keyHash
    }

    /// Whether a profile administers this state.
    func isAdmin(_ id: ProfileID) -> Bool { admins.contains { $0.id == id } }
    /// Whether a profile is on the member list. Always `false` for public groups, which have none.
    func isMember(_ id: ProfileID) -> Bool { members.contains { $0.id == id } }
    /// Whether an admin banned a profile.
    func isBanned(_ id: ProfileID) -> Bool { bans.contains(id) }

    /// Whether a profile may read and post under this state.
    func admits(_ id: ProfileID) -> Bool {
        !isClosed && !isBanned(id) && (!summary.isPrivate || isMember(id))
    }
}

/// Visible announcement of a joinable group. Not proof of the group's identity.
nonisolated struct GroupNotice: Equatable {
    let tag: Data
    let summary: GroupSummary

    init(tag: Data, summary: GroupSummary) {
        self.tag = tag
        self.summary = summary
    }

    init(decoding data: Data) throws {
        var reader = ByteReader(data)
        tag = try reader.raw(8)
        summary = try GroupSummary(from: &reader)
        try reader.expectEnd()
    }

    var encoded: Data {
        var writer = ByteWriter()
        writer.putRaw(tag)
        summary.encode(to: &writer)
        return writer.data
    }
}

/// A group text signed by its author, so members cannot write as someone else.
nonisolated struct GroupText: Equatable {
    var id: MessageID
    var author: GroupMember
    var content: TextContent

    /// Eight bytes that change every hour, so relays cannot follow a group.
    static func tag(key: Data, at date: Date) -> Data {
        var hour = ByteWriter()
        hour.put(UInt32(date.timeIntervalSince1970 / 3_600))
        return Data(HMAC<SHA256>.authenticationCode(for: hour.data, using: subkey(key, "orbit-group-tag-v1")).prefix(8))
    }

    /// Tags of this hour and both neighbors, because clocks differ and packets cross the hour.
    static func tags(key: Data, around date: Date = .now) -> [Data] {
        [0, -3_600, 3_600].map { tag(key: key, at: date + $0) }
    }

    /// Signs and encrypts a text for everyone who holds the group key.
    ///
    /// - Returns: The visible tag followed by the encrypted content.
    func sealed(group: GroupState, key: Data, keys: ProfileKeys, now: Date = .now) throws -> Data {
        var body = ByteWriter()
        body.putRaw(group.id.bytes)
        body.put(group.epoch)
        body.putRaw(id.bytes)
        author.encode(to: &body)
        content.encode(to: &body)
        let signature = try keys.signing.signature(for: Data("orbit-group-text-v1".utf8) + body.data)
        let tag = Self.tag(key: key, at: now)
        return tag + (try ChaChaPoly.seal(body.data + signature, using: Self.subkey(key, "orbit-group-text-v1"), authenticating: tag).combined)
    }

    /// Fails for another group, a former member or a banned author.
    init(opening payload: Data, group: GroupState, key: Data) throws {
        var outer = ByteReader(payload)
        let tag = try outer.raw(8)
        let box = try ChaChaPoly.SealedBox(combined: outer.rest())
        let plaintext = try ChaChaPoly.open(box, using: Self.subkey(key, "orbit-group-text-v1"), authenticating: tag)
        guard plaintext.count > 64 else { throw WireError.truncated }
        let body = Data(plaintext.dropLast(64))
        var reader = ByteReader(body)
        guard try reader.id(GroupID.self) == group.id, try reader.int(UInt32.self) == group.epoch else { throw WireError.invalid }
        id = try reader.id()
        author = try GroupMember(from: &reader)
        content = try TextContent(from: &reader)
        try reader.expectEnd()
        guard group.admits(author.id), TextRules.isValidName(author.name),
              try Curve25519.Signing.PublicKey(rawRepresentation: author.signingKey)
                .isValidSignature(plaintext.suffix(64), for: Data("orbit-group-text-v1".utf8) + body) else { throw WireError.invalid }
    }

    init(id: MessageID, author: GroupMember, content: TextContent) {
        self.id = id
        self.author = author
        self.content = content
    }

    private static func subkey(_ key: Data, _ purpose: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), info: Data(purpose.utf8), outputByteCount: 32)
    }
}

/// Verification data shown as a QR code by an admin. Contains no group key or lasting credential.
nonisolated struct Invitation: Hashable, Sendable {
    static let lifetime: TimeInterval = 120
    private static let prefix = "ORBIT1:"

    let secret: Data
    let admin: RoutingID
    let expires: Date

    /// Creates an invitation that is valid for two minutes.
    ///
    /// - Parameter admin: The temporary address the invited person connects to.
    init(admin: RoutingID, now: Date = .now) {
        secret = .random(16)
        self.admin = admin
        expires = Date(timeIntervalSince1970: (now + Self.lifetime).timeIntervalSince1970.rounded(.down))
    }

    /// Reads a scanned code. Returns `nil` for anything that isn't an Orbit invitation.
    init?(code: String) {
        guard code.hasPrefix(Self.prefix), let data = Data(base64Encoded: String(code.dropFirst(Self.prefix.count))) else { return nil }
        var reader = ByteReader(data)
        guard let secret = try? reader.raw(16), let admin = try? reader.id(RoutingID.self), let expires = try? reader.date(),
              reader.remaining == 0 else { return nil }
        self.secret = secret
        self.admin = admin
        self.expires = expires
    }

    var code: String {
        var writer = ByteWriter()
        writer.putRaw(secret)
        writer.putRaw(admin.bytes)
        writer.putDate(expires)
        return Self.prefix + writer.data.base64EncodedString()
    }

    /// Proves knowledge of the secret to one admin, for one guest.
    ///
    /// - Important: Security check. Never send ``secret`` itself. The scanned address isn't authenticated, so someone else could
    ///   answer there and use the secret to enter the group. This value is useless to anyone but the two people it names.
    ///
    /// - Parameters:
    ///   - admin: X25519 key of the admin, authenticated by the session.
    ///   - guest: X25519 key of the invited profile.
    func proof(admin: Data, guest: Data) -> Data {
        Data(SHA256.hash(data: Data("orbit-invitation-v1".utf8) + secret + admin + guest).prefix(16))
    }

    /// Whether the invitation can still be used. Rejects dates further ahead than any real invitation.
    func isValid(now: Date = .now) -> Bool {
        expires > now && expires.timeIntervalSince(now) <= Self.lifetime + Packet.clockTolerance
    }
}

nonisolated extension ByteWriter {
    /// Writes a 1-byte count followed by each item.
    mutating func putList<T>(_ items: [T], _ encode: (inout ByteWriter, T) -> Void) {
        put(UInt8(items.count))
        for item in items { encode(&self, item) }
    }
}

nonisolated extension ByteReader {
    /// Reads a list with a 1-byte count.
    ///
    /// - Parameters:
    ///   - max: The largest count to accept.
    ///   - decode: Reads one item.
    mutating func list<T>(max: Int, _ decode: (inout ByteReader) throws -> T) throws -> [T] {
        let count = Int(try byte())
        guard count <= max else { throw WireError.tooLarge }
        return try (0..<count).map { _ in try decode(&self) }
    }
}
