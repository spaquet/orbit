import Compression
import CryptoKit
import Foundation

/// A chat text with its sender's lifetime choice.
nonisolated struct TextContent: Equatable, Sendable {
    var text: String
    var sentAt: Date
    var isEphemeral: Bool

    static let standardLifetime: TimeInterval = 90 * 86_400
    static let ephemeralLifetime: TimeInterval = 86_400

    /// How long a message may be kept, counted from the time it was sent.
    static func lifetime(ephemeral: Bool) -> TimeInterval {
        ephemeral ? ephemeralLifetime : standardLifetime
    }

    func encode(to writer: inout ByteWriter) {
        let plain = Data(text.utf8)
        let packed = Self.compress(plain)
        let content = packed.map { Self.packets($0.count) < Self.packets(plain.count) ? $0 : plain } ?? plain
        writer.put(UInt8((isEphemeral ? 1 : 0) | (content == plain ? 0 : 2)))
        writer.putDate(sentAt)
        writer.putField(content)
    }

    /// Creates a text. The time is rounded to seconds, as it is on the wire.
    init(text: String, sentAt: Date, isEphemeral: Bool) {
        self.text = text
        self.sentAt = Date(timeIntervalSince1970: sentAt.timeIntervalSince1970.rounded(.down))
        self.isEphemeral = isEphemeral
    }

    init(from reader: inout ByteReader) throws {
        let flags = try reader.byte()
        guard flags < 4 else { throw WireError.invalid }
        isEphemeral = flags & 1 != 0
        sentAt = try reader.date()
        let content = try reader.field(max: TextRules.message)
        let plain = flags & 2 == 0 ? content : try Self.decompress(content)
        guard !plain.isEmpty, let text = String(validating: plain, as: UTF8.self) else { throw WireError.invalid }
        self.text = text
    }

    /// Rejects content sent too long ago or in the future.
    func isCurrent(now: Date = .now) -> Bool {
        let age = now.timeIntervalSince(sentAt)
        return age > -Packet.clockTolerance && age < Self.lifetime(ephemeral: isEphemeral)
    }

    /// Compression is only worth it when it saves whole packets.
    private static func packets(_ count: Int) -> Int { (count + 120) / Fragment.pieceSize }

    private static func compress(_ data: Data) -> Data? {
        // !!!: Apple's `.zlib` produces raw DEFLATE, RFC 1951, without the zlib header its name suggests. Other platforms
        // must use raw DEFLATE too.
        try? (data as NSData).compressed(using: .zlib) as Data
    }

    private static func decompress(_ data: Data) throws -> Data {
        var result = Data()
        var offset = 0
        let filter = try InputFilter(.decompress, using: .zlib) { (count: Int) -> Data? in
            let chunk = data[data.startIndex + offset..<min(data.startIndex + offset + count, data.endIndex)]
            offset += chunk.count
            return Data(chunk)
        }
        // !!!: Security check. Read in small steps and stop at the limit. A few hundred hostile bytes can expand to many
        // megabytes, so don't replace this with a single call that decompresses everything.
        while let chunk = try filter.readData(ofLength: 1_024), !chunk.isEmpty {
            result += chunk
            guard result.count <= TextRules.message else { throw WireError.tooLarge }
        }
        return result
    }
}

/// One piece of a photo or group image, requested and repeated separately.
nonisolated struct ImagePart: Equatable, Sendable {
    let hash: Data
    let index: UInt8
    let count: UInt8
    let bytes: Data

    init(hash: Data, index: UInt8, count: UInt8, bytes: Data) {
        self.hash = hash
        self.index = index
        self.count = count
        self.bytes = bytes
    }

    /// Cuts one part out of a complete image.
    init?(of image: Data, hash: Data, index: UInt8) {
        let start = Int(index) * StandardImage.partSize
        guard start < image.count else { return nil }
        self.init(
            hash: hash, index: index, count: UInt8((image.count + StandardImage.partSize - 1) / StandardImage.partSize),
            bytes: Data(Data(image)[start..<min(start + StandardImage.partSize, image.count)]))
    }

    init(from reader: inout ByteReader) throws {
        hash = try reader.raw(32)
        index = try reader.byte()
        count = try reader.byte()
        bytes = try reader.field(max: StandardImage.partSize)
        guard index < count, Int(count) * StandardImage.partSize <= StandardImage.maxBytes + StandardImage.partSize - 1 else { throw WireError.invalid }
    }

    func encode(to writer: inout ByteWriter) {
        writer.putRaw(hash)
        writer.put(index)
        writer.put(count)
        writer.putField(bytes)
    }
}

/// Why someone reports a participant. The values are part of the protocol.
nonisolated enum ReportReason: UInt8, Codable, CaseIterable, Sendable {
    case spam = 1, harassment, inappropriate, other
}

/// Content of an encrypted session between two authenticated profiles.
nonisolated enum PrivateMessage: Equatable {
    case alive
    /// A card with a signature that binds it to this session.
    case profile(ProfileCard, signature: Data)
    case photoRequest(hash: Data, index: UInt8)
    case photoPart(ImagePart)
    case nextRouting(RoutingID)
    case acknowledgment(MessageID)

    case emoji(String)
    case connectionRequest
    case connectionResponse(accepted: Bool)
    case connectionEnded
    case saveRequest
    case saveResponse(accepted: Bool)
    case text(TextContent)

    /// Tells a fellow member which state this phone holds.
    case groupSync(GroupID, epoch: UInt32)
    /// The key is absent for older states that only prove a change of admins.
    case groupState(GroupState, key: Data?)
    case groupAccessRequest(tag: Data)
    case groupDeclined(name: String)
    case groupRemoved(GroupID)
    case groupLeft(GroupID)
    case groupReport(GroupID, reported: ProfileID, reason: ReportReason)
    case groupReportResolved(GroupID, reported: ProfileID, reporter: ProfileID)
    case invitationOpened(secret: Data)
    case invitationDetails(GroupSummary)
    case invitationAccepted(secret: Data)

    private var code: UInt8 {
        switch self {
        case .alive: 0x00
        case .profile: 0x01
        case .photoRequest: 0x02
        case .photoPart: 0x03
        case .nextRouting: 0x04
        case .acknowledgment: 0x05
        case .emoji: 0x10
        case .connectionRequest: 0x11
        case .connectionResponse: 0x12
        case .connectionEnded: 0x13
        case .saveRequest: 0x14
        case .saveResponse: 0x15
        case .text: 0x16
        case .groupSync: 0x20
        case .groupState: 0x21
        case .groupAccessRequest: 0x22
        case .groupDeclined: 0x23
        case .groupRemoved: 0x24
        case .groupLeft: 0x25
        case .groupReport: 0x26
        case .groupReportResolved: 0x27
        case .invitationOpened: 0x28
        case .invitationDetails: 0x29
        case .invitationAccepted: 0x2A
        }
    }

    /// Whether the receiver confirms this message after accepting it.
    var needsAcknowledgment: Bool {
        switch self {
        case .alive, .profile, .photoRequest, .photoPart, .nextRouting, .acknowledgment: false
        default: true
        }
    }

    /// Type, message ID, content and padding that hides the exact length.
    func encoded(id: MessageID) -> Data {
        var content = ByteWriter()
        switch self {
        case .alive, .connectionRequest, .connectionEnded, .saveRequest: break
        case .profile(let card, let signature):
            content.putCard(card)
            content.putRaw(signature)
        case .photoRequest(let hash, let index):
            content.putRaw(hash)
            content.put(index)
        case .photoPart(let part): part.encode(to: &content)
        case .nextRouting(let id): content.putRaw(id.bytes)
        case .acknowledgment(let id): content.putRaw(id.bytes)
        case .emoji(let emoji): content.putField(emoji)
        case .connectionResponse(let accepted), .saveResponse(let accepted): content.put(accepted)
        case .text(let text): text.encode(to: &content)
        case .groupSync(let id, let epoch):
            content.putRaw(id.bytes)
            content.put(epoch)
        case .groupState(let state, let key):
            content.putField(key ?? Data())
            state.encode(to: &content)
        case .groupAccessRequest(let tag): content.putRaw(tag)
        case .groupDeclined(let name): content.putField(name)
        case .groupRemoved(let id), .groupLeft(let id): content.putRaw(id.bytes)
        case .groupReport(let id, let reported, let reason):
            content.putRaw(id.bytes)
            content.putRaw(reported.bytes)
            content.put(reason.rawValue)
        case .groupReportResolved(let id, let reported, let reporter):
            content.putRaw(id.bytes)
            content.putRaw(reported.bytes)
            content.putRaw(reporter.bytes)
        case .invitationOpened(let secret), .invitationAccepted(let secret): content.putRaw(secret)
        case .invitationDetails(let summary): summary.encode(to: &content)
        }
        var writer = ByteWriter()
        writer.put(code)
        writer.putRaw(id.bytes)
        writer.putField(content.data)
        // 454 bytes is what one packet holds after its counter and tag.
        let size = writer.data.count
        let padded = [96, 192, 454].first { size <= $0 } ?? (size + 255) / 256 * 256
        writer.putRaw(Data(count: padded - size))
        return writer.data
    }

    /// Reads a decrypted message and ignores its padding.
    ///
    /// - Throws: ``WireError`` for unknown types, wrong lengths or extra bytes.
    static func decode(_ data: Data) throws -> (id: MessageID, message: PrivateMessage) {
        var outer = ByteReader(data)
        let code = try outer.byte()
        let id = try outer.id(MessageID.self)
        var reader = ByteReader(try outer.field(max: Fragment.maxPacket))
        let message: PrivateMessage
        switch code {
        case 0x00: message = .alive
        case 0x01: message = .profile(try reader.card(), signature: try reader.raw(64))
        case 0x02: message = .photoRequest(hash: try reader.raw(32), index: try reader.byte())
        case 0x03: message = .photoPart(try ImagePart(from: &reader))
        case 0x04: message = .nextRouting(try reader.id())
        case 0x05: message = .acknowledgment(try reader.id())
        case 0x10:
            let emoji = try reader.text(max: 64)
            guard TextRules.isSingleEmoji(emoji) else { throw WireError.invalid }
            message = .emoji(emoji)
        case 0x11: message = .connectionRequest
        case 0x12: message = .connectionResponse(accepted: try reader.bool())
        case 0x13: message = .connectionEnded
        case 0x14: message = .saveRequest
        case 0x15: message = .saveResponse(accepted: try reader.bool())
        case 0x16: message = .text(try TextContent(from: &reader))
        case 0x20: message = .groupSync(try reader.id(), epoch: try reader.int())
        case 0x21:
            let key = try reader.field(max: 32)
            guard key.isEmpty || key.count == 32 else { throw WireError.invalid }
            message = .groupState(try GroupState(from: &reader), key: key.isEmpty ? nil : key)
        case 0x22: message = .groupAccessRequest(tag: try reader.raw(8))
        case 0x23: message = .groupDeclined(name: TextRules.cleaned(try reader.text(max: TextRules.name)))
        case 0x24: message = .groupRemoved(try reader.id())
        case 0x25: message = .groupLeft(try reader.id())
        case 0x26:
            let group = try reader.id(GroupID.self)
            let reported = try reader.id(ProfileID.self)
            guard let reason = ReportReason(rawValue: try reader.byte()) else { throw WireError.invalid }
            message = .groupReport(group, reported: reported, reason: reason)
        case 0x27: message = .groupReportResolved(try reader.id(), reported: try reader.id(), reporter: try reader.id())
        case 0x28: message = .invitationOpened(secret: try reader.raw(16))
        case 0x29: message = .invitationDetails(try GroupSummary(from: &reader))
        case 0x2A: message = .invitationAccepted(secret: try reader.raw(16))
        default: throw WireError.invalid
        }
        try reader.expectEnd()
        return (id, message)
    }
}

nonisolated extension ByteWriter {
    /// Writes a profile card in the order its signature covers.
    mutating func putCard(_ card: ProfileCard) {
        putRaw(card.id.bytes)
        putRaw(card.noiseKey)
        putRaw(card.signingKey)
        putField(card.name)
        putField(card.bio)
        put(UInt8((card.allowsMeetingDetails ? 1 : 0) | (card.allowsSaving ? 2 : 0)))
        putField(card.photo ?? Data())
    }
}

nonisolated extension ByteReader {
    /// Reads a profile card and checks that its ID belongs to its keys.
    mutating func card() throws -> ProfileCard {
        let id = try id(ProfileID.self)
        let noiseKey = try raw(32)
        let signingKey = try raw(32)
        let name = TextRules.cleaned(try text(max: TextRules.name)).trimmingCharacters(in: .whitespacesAndNewlines)
        var card = ProfileCard(noiseKey: noiseKey, signingKey: signingKey, name: name)
        guard card.id == id, !name.isEmpty else { throw WireError.invalid }
        card.bio = try text(max: TextRules.bio)
        let flags = try byte()
        guard flags < 4 else { throw WireError.invalid }
        card.allowsMeetingDetails = flags & 1 != 0
        card.allowsSaving = flags & 2 != 0
        card.photo = try optionalHash()
        return card
    }

    /// An empty field or a 32-byte hash.
    mutating func optionalHash() throws -> Data? {
        let hash = try field(max: 32)
        guard hash.isEmpty || hash.count == 32 else { throw WireError.invalid }
        return hash.isEmpty ? nil : hash
    }
}

nonisolated extension ProfileCard {
    /// Signs this card for one session.
    ///
    /// - Parameters:
    ///   - session: The handshake hash. It prevents someone from presenting this card as their own elsewhere.
    ///   - key: The profile's signing key.
    func signature(session: Data, key: Curve25519.Signing.PrivateKey) throws -> Data {
        try key.signature(for: signedBytes(session: session))
    }

    /// Whether the card's owner signed it for this session.
    func isSigned(_ signature: Data, session: Data) -> Bool {
        (try? Curve25519.Signing.PublicKey(rawRepresentation: signingKey))?
            .isValidSignature(signature, for: signedBytes(session: session)) ?? false
    }

    private func signedBytes(session: Data) -> Data {
        var writer = ByteWriter()
        writer.putRaw(Data("orbit-card-v1".utf8))
        writer.putRaw(session)
        writer.putCard(self)
        return writer.data
    }
}
