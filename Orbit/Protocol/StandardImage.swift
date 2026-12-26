import CryptoKit
import Foundation

/// Checks the shared profile and group image format before anything decodes it.
nonisolated enum StandardImage {
    static let side = 352
    static let maxBytes = 24_576
    static let partSize = 4_096

    /// The SHA-256 hash that identifies an image.
    static func hash(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    /// Whether a received image is safe to decode: the right size, content and format.
    static func isValid(_ data: Data, hash expected: Data) -> Bool {
        data.count <= maxBytes && hash(data) == expected && isBaseline(data)
    }

    /// True for a baseline JPEG with the exact dimensions.
    static func isBaseline(_ data: Data) -> Bool {
        guard let frame = segments(data)?.first(where: { (0xC0...0xCF).contains($0.marker) && ![0xC4, 0xC8, 0xCC].contains($0.marker) }),
              frame.marker == 0xC0, frame.range.count >= 9 else { return false }
        let bytes = [UInt8](data[frame.range])
        let height = Int(bytes[5]) << 8 | Int(bytes[6])
        let width = Int(bytes[7]) << 8 | Int(bytes[8])
        return bytes[4] == 8 && width == side && height == side
    }

    /// Drops Exif, XMP, IPTC and comments an encoder may have added.
    static func strippingMetadata(_ data: Data) -> Data {
        guard let segments = segments(data) else { return data }
        var result = Data(data)
        for segment in segments.reversed() where segment.marker == 0xFE || segment.marker == 0xE1 || segment.marker == 0xED {
            result.removeSubrange(segment.range)
        }
        return result
    }

    /// Marker segments before the image data. Each range covers the marker and its payload.
    private static func segments(_ source: Data) -> [(marker: UInt8, range: Range<Int>)]? {
        let data = Data(source)
        guard data.count > 4, data[0] == 0xFF, data[1] == 0xD8 else { return nil }
        var result: [(UInt8, Range<Int>)] = []
        var offset = 2
        while offset + 4 <= data.count {
            guard data[offset] == 0xFF else { return nil }
            let marker = data[offset + 1]
            if marker == 0xDA { return result }
            let length = Int(data[offset + 2]) << 8 | Int(data[offset + 3])
            guard length >= 2, offset + 2 + length <= data.count else { return nil }
            result.append((marker, offset..<offset + 2 + length))
            offset += 2 + length
        }
        return nil
    }
}
