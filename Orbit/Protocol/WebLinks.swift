import Foundation

/// Finds HTTP and HTTPS links in message text. Nothing is fetched and no markup is read.
nonisolated enum WebLinks {
    /// Message text with a link attribute on each valid web address.
    static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString()
        var offset = text.startIndex
        for match in text.matches(of: /https?:\/\/[^\s<>"`]+/.ignoresCase()) {
            if match.range.lowerBound > text.startIndex {
                let before = text[text.index(before: match.range.lowerBound)]
                if before.isLetter || before.isNumber { continue }
            }
            let address = trimmed(match.output)
            guard let url = url(String(address)) else { continue }
            result += AttributedString(String(text[offset..<match.range.lowerBound]))
            var link = AttributedString(String(address))
            link.link = url
            result += link
            offset = address.endIndex
        }
        return result + AttributedString(String(text[offset...]))
    }

    /// Leaves out punctuation that ends a sentence rather than the address.
    private static func trimmed(_ match: Substring) -> Substring {
        var address = match
        while let last = address.last, ".!?,;:'’”".contains(last) || (last == ")" && !address.contains("(")) {
            address.removeLast()
        }
        return address
    }

    /// Rejects addresses that can disguise their destination.
    private static func url(_ address: String) -> URL? {
        guard !address.contains("\\"), !address.unicodeScalars.contains(where: TextRules.isDisguise),
              let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()),
              url.host()?.isEmpty == false, url.user() == nil, url.password() == nil else { return nil }
        return url
    }
}
