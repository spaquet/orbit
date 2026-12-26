import Foundation

nonisolated enum WireError: Error {
    case truncated, invalid, tooLarge
}

/// Appends big-endian integers and length-prefixed fields.
nonisolated struct ByteWriter {
    private(set) var data = Data()

    mutating func put<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func put(_ value: Bool) {
        data.append(value ? 1 : 0)
    }

    mutating func putRaw(_ bytes: Data) {
        data.append(bytes)
    }

    /// Writes a 2-byte length followed by the bytes.
    mutating func putField(_ bytes: Data) {
        put(UInt16(bytes.count))
        data.append(bytes)
    }

    mutating func putField(_ text: String) {
        putField(Data(text.utf8))
    }

    mutating func putDate(_ date: Date) {
        put(UInt64(max(0, date.timeIntervalSince1970)))
    }
}

/// Reads untrusted bytes. Every accessor checks bounds.
nonisolated struct ByteReader {
    private let data: Data
    private var offset: Int

    init(_ data: Data) {
        self.data = data
        offset = data.startIndex
    }

    var remaining: Int { data.endIndex - offset }

    mutating func raw(_ count: Int) throws -> Data {
        guard count >= 0, count <= remaining else { throw WireError.truncated }
        defer { offset += count }
        return Data(data[offset..<offset + count])
    }

    mutating func rest() -> Data {
        defer { offset = data.endIndex }
        return Data(data[offset...])
    }

    mutating func int<T: FixedWidthInteger>(_ type: T.Type = T.self) throws -> T {
        try raw(MemoryLayout<T>.size).reduce(0) { ($0 << 8) | T(truncatingIfNeeded: $1) }
    }

    mutating func byte() throws -> UInt8 {
        try raw(1)[0]
    }

    mutating func bool() throws -> Bool {
        switch try byte() {
        case 0: false
        case 1: true
        default: throw WireError.invalid
        }
    }

    mutating func field(max: Int) throws -> Data {
        let count = Int(try int(UInt16.self))
        guard count <= max else { throw WireError.tooLarge }
        return try raw(count)
    }

    mutating func text(max: Int) throws -> String {
        guard let text = String(validating: try field(max: max), as: UTF8.self) else { throw WireError.invalid }
        return text
    }

    mutating func date() throws -> Date {
        let seconds = try int(UInt64.self)
        guard seconds < 1 << 40 else { throw WireError.invalid }
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    mutating func id<T: FixedBytes>(_ type: T.Type = T.self) throws -> T {
        guard let id = T(try raw(T.count)) else { throw WireError.invalid }
        return id
    }

    func expectEnd() throws {
        guard remaining == 0 else { throw WireError.invalid }
    }
}

/// An opaque identifier with a fixed byte count.
nonisolated protocol FixedBytes: Hashable, Codable, Sendable {
    static var count: Int { get }
    var bytes: Data { get }
    init(checked: Data)
}

nonisolated extension FixedBytes {
    init?(_ bytes: Data) {
        guard bytes.count == Self.count else { return nil }
        self.init(checked: Data(bytes))
    }

    static func random() -> Self {
        Self(checked: Data.random(Self.count))
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.bytes.lexicographicallyPrecedes(rhs.bytes)
    }
}

nonisolated extension Data {
    static func random(_ count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    var hex: String {
        map { String(format: "%02X", $0) }.joined()
    }
}

/// Temporary mesh address. Never derived from a key.
nonisolated struct RoutingID: FixedBytes {
    static let count = 8
    static let broadcast = RoutingID(checked: Data(count: 8))
    let bytes: Data
    init(checked: Data) { bytes = checked }
}

nonisolated struct MessageID: FixedBytes {
    static let count = 16
    let bytes: Data
    init(checked: Data) { bytes = checked }
}

nonisolated struct GroupID: FixedBytes {
    static let count = 16
    let bytes: Data
    init(checked: Data) { bytes = checked }
}
