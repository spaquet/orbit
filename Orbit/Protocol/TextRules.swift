import Foundation

/// Byte limits and cleanup shared with other platforms.
nonisolated enum TextRules {
    static let message = 4_096
    static let bio = 512
    static let name = 160
    static let groupDescription = 240

    /// Shortens text to a UTF-8 byte limit without splitting a character.
    static func limited(_ text: String, to limit: Int) -> String {
        guard text.utf8.count > limit else { return text }
        var count = 0
        var end = text.startIndex
        for index in text.indices {
            count += text[index].utf8.count
            if count > limit { break }
            end = text.index(after: index)
        }
        return String(text[..<end])
    }

    /// Removes characters that can disguise a name.
    static func cleaned(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { !isDisguise($0) }))
    }

    /// A cleaned name within a byte limit.
    static func name(_ text: String, limit: Int = name) -> String {
        limited(cleaned(text), to: limit)
    }

    /// Whether a name has visible content and no disguising characters.
    static func isValidName(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && cleaned(text) == text
    }

    /// Accepts one emoji, including combined sequences such as 👩‍🚀.
    static func isSingleEmoji(_ text: String) -> Bool {
        guard text.count == 1, let character = text.first, text.utf8.count <= 64 else { return false }
        let scalars = character.unicodeScalars
        guard let first = scalars.first, first.properties.isEmoji else { return false }
        return first.properties.isEmojiPresentation || scalars.contains { $0 == "\u{FE0F}" || $0 == "\u{20E3}" }
            || scalars.dropFirst().contains { $0.properties.isEmojiModifier }
    }

    /// Control characters and marks that change the text direction, which can make text look like something else.
    static func isDisguise(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.generalCategory == .control
            || (0x202A...0x202E).contains(scalar.value)
            || (0x2066...0x2069).contains(scalar.value)
    }
}
