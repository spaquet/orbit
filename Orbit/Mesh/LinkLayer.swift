import Foundation

/// One Bluetooth connection to a neighbor. Random, and meaningless outside this process.
typealias LinkID = UUID

enum LinkEvent {
    case up(LinkID, isOutgoing: Bool)
    case down(LinkID)
    case packet(Data, LinkID)
}

/// Moves whole mesh packets between neighbors. Tests replace Bluetooth with an in-memory version.
protocol LinkLayer: AnyObject {
    var onEvent: ((LinkEvent) -> Void)? { get set }
    func start()
    /// Drops every link and stops advertising and scanning.
    func stop()
    func send(_ packet: Data, on link: LinkID)
    func close(_ link: LinkID)
}

/// Splits packets to fit a link. The first byte holds a last-segment flag and an index.
nonisolated struct LinkSegmenter {
    static let packetLimit = 512
    private static let lastFlag: UInt8 = 0x80

    private var buffer = Data()
    private var next: UInt8 = 0

    static func split(_ packet: Data, limit: Int) -> [Data] {
        let size = max(limit, 20) - 1
        let packet = Data(packet)
        var segments: [Data] = []
        var offset = 0
        repeat {
            let end = min(offset + size, packet.count)
            let flag = end == packet.count ? lastFlag : 0
            segments.append(Data([flag | UInt8(segments.count)]) + packet[offset..<end])
            offset = end
        } while offset < packet.count
        return segments
    }

    /// Returns a packet once its last segment arrives. A gap discards the partial packet.
    mutating func join(_ segment: Data) -> Data? {
        guard let header = segment.first else { return nil }
        let index = header & ~Self.lastFlag
        if index == 0 {
            buffer = Data()
        } else if index != next {
            buffer = Data()
            next = 0
            return nil
        }
        next = index + 1
        buffer.append(segment.dropFirst())
        guard buffer.count <= Self.packetLimit else {
            buffer = Data()
            next = 0
            return nil
        }
        guard header & Self.lastFlag != 0 else { return nil }
        defer {
            buffer = Data()
            next = 0
        }
        return buffer
    }
}
