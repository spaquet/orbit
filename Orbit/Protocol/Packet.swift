import Foundation

/// A mesh packet. The header is visible to relays and is not authenticated.
nonisolated struct Packet: Equatable {
    /// What a packet carries. The values are part of the protocol.
    enum Kind: UInt8 {
        case presence = 0x01, lookup, groupNotice, groupImageRequest, groupImagePart
        case handshake = 0x10, encrypted, groupMessage
        case fragment = 0x20

        /// Bluetooth links a new packet may cross.
        var reach: UInt8 { self == .presence ? 2 : Packet.maxLinks }
    }

    static let version: UInt8 = 1
    static let headerSize = 34
    static let sizeLimit = 512
    static let payloadLimit = sizeLimit - headerSize
    static let maxLinks: UInt8 = 7
    static let clockTolerance: TimeInterval = 120

    var kind: Kind
    var linksRemaining: UInt8
    var id: Data
    var source: RoutingID
    var destination: RoutingID
    var created: Date
    var payload: Data

    /// Creates a packet with a new random ID and the full reach of its kind.
    init(_ kind: Kind, from source: RoutingID, to destination: RoutingID = .broadcast, payload: Data, now: Date = .now) {
        self.kind = kind
        linksRemaining = kind.reach
        id = .random(8)
        self.source = source
        self.destination = destination
        created = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        self.payload = payload
    }

    /// `limit` allows a larger size for a packet joined from fragments.
    init(decoding data: Data, now: Date = .now, limit: Int = sizeLimit) throws {
        guard data.count <= limit else { throw WireError.tooLarge }
        var reader = ByteReader(data)
        guard try reader.byte() == Self.version, let kind = Kind(rawValue: try reader.byte()) else { throw WireError.invalid }
        self.kind = kind
        linksRemaining = try reader.byte()
        guard (1...kind.reach).contains(linksRemaining), try reader.byte() == 0 else { throw WireError.invalid }
        id = try reader.raw(8)
        source = try reader.id()
        destination = try reader.id()
        created = Date(timeIntervalSince1970: TimeInterval(try reader.int(UInt32.self)))
        guard source != .broadcast, abs(created.timeIntervalSince(now)) <= Self.clockTolerance else { throw WireError.invalid }
        let length = Int(try reader.int(UInt16.self))
        guard length == reader.remaining else { throw WireError.invalid }
        payload = reader.rest()
    }

    /// The bytes sent over each link.
    var encoded: Data {
        var writer = ByteWriter()
        writer.put(Self.version)
        writer.put(kind.rawValue)
        writer.put(linksRemaining)
        writer.put(UInt8(0))
        writer.putRaw(id)
        writer.putRaw(source.bytes)
        writer.putRaw(destination.bytes)
        writer.put(UInt32(clamping: Int64(created.timeIntervalSince1970)))
        writer.put(UInt16(payload.count))
        writer.putRaw(payload)
        return writer.data
    }

    /// Identifies a packet across routes.
    var key: Data { source.bytes + id }

    /// Links crossed so far, as claimed by the header.
    var hops: Int { Int(kind.reach - linksRemaining) + 1 }
}

/// Carries a packet that is larger than one mesh packet. The pieces hold the complete original packet.
nonisolated struct Fragment {
    static let pieceSize = 466
    static let maxCount = 32
    static let maxPacket = pieceSize * maxCount

    let set: Data
    let index: UInt16
    let count: UInt16
    let piece: Data

    init(decoding data: Data) throws {
        var reader = ByteReader(data)
        set = try reader.raw(8)
        index = try reader.int()
        count = try reader.int()
        piece = reader.rest()
        guard count > 0, count <= Self.maxCount, index < count, !piece.isEmpty, piece.count <= Self.pieceSize else { throw WireError.invalid }
    }

    /// Returns the packet itself when it fits, or its fragments.
    static func split(_ packet: Packet) throws -> [Packet] {
        let encoded = packet.encoded
        guard encoded.count > Packet.sizeLimit else { return [packet] }
        guard encoded.count <= maxPacket else { throw WireError.tooLarge }
        let set = Data.random(8)
        let count = (encoded.count + pieceSize - 1) / pieceSize
        return (0..<count).map { index in
            var writer = ByteWriter()
            writer.putRaw(set)
            writer.put(UInt16(index))
            writer.put(UInt16(count))
            writer.putRaw(Data(encoded[index * pieceSize..<min((index + 1) * pieceSize, encoded.count)]))
            return Packet(.fragment, from: packet.source, to: packet.destination, payload: writer.data, now: packet.created)
        }
    }
}

/// Joins fragments at their destination within fixed limits.
nonisolated struct Reassembler {
    private struct Entry {
        let count: UInt16
        let started: Date
        var pieces: [UInt16: Data] = [:]
    }

    private static let maxSets = 64
    private static let maxSetsPerSource = 8
    private static let lifetime: TimeInterval = 30
    private var entries: [Data: Entry] = [:]

    /// Adds one fragment.
    ///
    /// - Returns: The original packet once every fragment arrived and its header matches theirs.
    mutating func add(_ packet: Packet, now: Date = .now) -> Packet? {
        guard let fragment = try? Fragment(decoding: packet.payload) else { return nil }
        entries = entries.filter { now.timeIntervalSince($0.value.started) < Self.lifetime }
        let key = packet.source.bytes + fragment.set
        if entries[key] == nil {
            guard entries.count < Self.maxSets,
                  entries.keys.count(where: { $0.starts(with: packet.source.bytes) }) < Self.maxSetsPerSource else { return nil }
            entries[key] = Entry(count: fragment.count, started: now)
        }
        guard entries[key]?.count == fragment.count else { return nil }
        entries[key]?.pieces[fragment.index] = fragment.piece
        guard let entry = entries[key], entry.pieces.count == Int(entry.count) else { return nil }
        entries[key] = nil
        let joined = (0..<entry.count).reduce(into: Data()) { $0 += entry.pieces[$1] ?? Data() }
        guard var original = try? Packet(decoding: joined, now: now, limit: Fragment.maxPacket), original.kind != .fragment,
              original.source == packet.source, original.destination == packet.destination else { return nil }
        original.linksRemaining = min(packet.linksRemaining, original.kind.reach)
        return original
    }
}
