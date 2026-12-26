import Foundation

/// The bio format shared by every platform: `**bold**`, `*italic*`, and `\` before a literal `*` or `\`.
///
/// Each marker toggles its style, so any run boundary round-trips. Anything else is plain text.
nonisolated enum BioMarkup {
    struct Run: Equatable {
        var text: String
        var bold = false
        var italic = false
    }

    static func runs(_ markup: String) -> [Run] {
        var runs: [Run] = []
        var current = Run(text: "")
        var characters = markup.makeIterator()
        var pending = characters.next()

        func flush() {
            if !current.text.isEmpty { runs.append(current) }
            current.text = ""
        }
        while let character = pending {
            pending = characters.next()
            if character == "\\", let next = pending, next == "*" || next == "\\" {
                current.text.append(next)
                pending = characters.next()
            } else if character == "*" {
                flush()
                if pending == "*" {
                    current.bold.toggle()
                    pending = characters.next()
                } else {
                    current.italic.toggle()
                }
            } else {
                current.text.append(character)
            }
        }
        flush()
        return runs
    }

    static func markup(_ runs: [Run]) -> String {
        var result = ""
        var bold = false
        var italic = false
        for run in runs where !run.text.isEmpty {
            if run.bold != bold { result += "**" }
            if run.italic != italic { result += "*" }
            (bold, italic) = (run.bold, run.italic)
            result += run.text.replacing("\\", with: "\\\\").replacing("*", with: "\\*")
        }
        if bold { result += "**" }
        if italic { result += "*" }
        return result
    }

    static func attributed(_ markup: String) -> AttributedString {
        runs(markup).reduce(into: AttributedString()) { result, run in
            var part = AttributedString(run.text)
            var intent: InlinePresentationIntent = []
            if run.bold { intent.insert(.stronglyEmphasized) }
            if run.italic { intent.insert(.emphasized) }
            if !intent.isEmpty { part.inlinePresentationIntent = intent }
            result += part
        }
    }

    static func plain(_ markup: String) -> String {
        runs(markup).map(\.text).joined()
    }
}
