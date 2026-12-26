import Foundation

/// Why received bytes were rejected.
nonisolated enum WireError: Error {
    case truncated, invalid, tooLarge
}

/// Appends big-endian integers and length-prefixed fields.
nonisolated struct ByteWriter {
    private(set) var data = Data()

    /// Writes an integer in network byte order.
    mutating func put<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    /// Writes one byte, `1` or `0`.
    mutating func put(_ value: Bool) {
        data.append(value ? 1 : 0)
    }

    /// Writes bytes whose length the reader already knows.
    mutating func putRaw(_ bytes: Data) {
        data.append(bytes)
    }

    /// Writes a 2-byte length followed by the bytes.
    mutating func putField(_ bytes: Data) {
        put(UInt16(bytes.count))
        data.append(bytes)
    }

    /// Writes UTF-8 text with its length.
    mutating func putField(_ text: String) {
        putField(Data(text.utf8))
    }

    /// Writes whole Unix seconds in 8 bytes.
    mutating func putDate(_ date: Date) {
        put(UInt64(max(0, date.timeIntervalSince1970)))
    }
}

/// Reads untrusted bytes. Every accessor checks bounds.
nonisolated struct ByteReader {
    private let data: Data
    private var offset: Int

    /// Starts at the first byte. Slices with a nonzero start index are fine.
    init(_ data: Data) {
        self.data = data
        offset = data.startIndex
    }

    var remaining: Int { data.endIndex - offset }

    /// Reads an exact number of bytes.
    mutating func raw(_ count: Int) throws -> Data {
        guard count >= 0, count <= remaining else { throw WireError.truncated }
        defer { offset += count }
        return Data(data[offset..<offset + count])
    }

    /// Reads everything that is left.
    mutating func rest() -> Data {
        defer { offset = data.endIndex }
        return Data(data[offset...])
    }

    /// Reads an integer in network byte order.
    mutating func int<T: FixedWidthInteger>(_ type: T.Type = T.self) throws -> T {
        try raw(MemoryLayout<T>.size).reduce(0) { ($0 << 8) | T(truncatingIfNeeded: $1) }
    }

    /// Reads one byte.
    mutating func byte() throws -> UInt8 {
        try raw(1)[0]
    }

    /// Reads a flag. Any value other than `0` and `1` is invalid.
    mutating func bool() throws -> Bool {
        switch try byte() {
        case 0: false
        case 1: true
        default: throw WireError.invalid
        }
    }

    /// Reads a field with a 2-byte length.
    ///
    /// - Parameter max: The largest length to accept. Checked before anything is copied.
    mutating func field(max: Int) throws -> Data {
        let count = Int(try int(UInt16.self))
        guard count <= max else { throw WireError.tooLarge }
        return try raw(count)
    }

    /// Reads a field that must be valid UTF-8.
    ///
    /// - Parameter max: The largest length in bytes.
    mutating func text(max: Int) throws -> String {
        guard let text = String(validating: try field(max: max), as: UTF8.self) else { throw WireError.invalid }
        return text
    }

    /// Reads Unix seconds and rejects values too large to be a date.
    mutating func date() throws -> Date {
        let seconds = try int(UInt64.self)
        guard seconds < 1 << 40 else { throw WireError.invalid }
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    /// Reads an identifier of a known size.
    mutating func id<T: FixedBytes>(_ type: T.Type = T.self) throws -> T {
        guard let id = T(try raw(T.count)) else { throw WireError.invalid }
        return id
    }

    /// Rejects content with unexpected bytes after its last field.
    func expectEnd() throws {
        guard remaining == 0 else { throw WireError.invalid }
    }
}

/// An opaque identifier with a fixed byte count.
nonisolated protocol FixedBytes: Hashable, Codable, Sendable {
    static var count: Int { get }
    var bytes: Data { get }
    /// Creates an identifier from bytes whose count was already checked. Use `init(_:)` for anything received.
    init(checked: Data)
}

nonisolated extension FixedBytes {
    /// Returns `nil` unless the byte count is exact.
    init?(_ bytes: Data) {
        guard bytes.count == Self.count else { return nil }
        self.init(checked: Data(bytes))
    }

    /// A new identifier from the system's secure random source.
    static func random() -> Self {
        Self(checked: Data.random(Self.count))
    }

    /// Compares bytes from the left, the same on every platform.
    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.bytes.lexicographicallyPrecedes(rhs.bytes)
    }
}

nonisolated extension Data {
    /// Bytes from the system's secure random source. Suitable for keys.
    static func random(_ count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    /// Uppercase hexadecimal digits.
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

/// Identifies one message for acknowledgments and duplicate suppression. Never reused.
nonisolated struct MessageID: FixedBytes {
    static let count = 16
    let bytes: Data
    init(checked: Data) { bytes = checked }
}

/// Identifies a group among its members. Never visible to anyone else.
nonisolated struct GroupID: FixedBytes {
    static let count = 16
    let bytes: Data
    init(checked: Data) { bytes = checked }
}
