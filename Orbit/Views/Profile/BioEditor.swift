import SwiftUI

/// Edits a bio with formatting controls. Markdown knowledge is never needed.
struct BioEditor: View {
    @Binding var bio: String

    /// The last text within the byte limit, restored when an edit goes over it.
    @State private var text = AttributedString()
    @State private var accepted = AttributedString()
    @State private var selection = AttributedTextSelection()
    @State private var showsEmoji = false
    @Environment(\.fontResolutionContext) private var fonts

    private static let emoji = ["👋", "😊", "❤️", "✨", "☕️", "📷", "🌊", "🌻", "🎨", "🔥", "🚲", "🌍"]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                tool("Bold", "bold", isOn: isActive(\.isBold)) { toggle(\.isBold) }
                tool("Italic", "italic", isOn: isActive(\.isItalic)) { toggle(\.isItalic) }
                tool("Insert emoji", "face.smiling", isOn: showsEmoji) { showsEmoji.toggle() }
                    .popover(isPresented: $showsEmoji) { emojiGrid }
            }
            Divider()
            TextEditor(text: $text, selection: $selection)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 96)
                .overlay(alignment: .topLeading) {
                    if text.characters.isEmpty {
                        Text("Write a short introduction")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Bio")
        }
        .onAppear {
            text = Self.editable(bio)
            accepted = text
        }
        .onChange(of: text) { _, new in
            let markup = markup(new)
            // Stop at the byte limit without cutting a character.
            guard markup.utf8.count <= TextRules.bio else { return text = accepted }
            accepted = new
            if markup != bio { bio = markup }
        }
    }

    private func tool(_ title: LocalizedStringKey, _ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .background(isOn ? Color(.wash) : .clear, in: .rect(cornerRadius: 14))
                .foregroundStyle(isOn ? Color.accentColor : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var emojiGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(48)), count: 4)) {
            ForEach(Self.emoji, id: \.self) { emoji in
                Button(emoji) {
                    text.replaceSelection(&selection, withCharacters: emoji)
                    showsEmoji = false
                }
                .font(.title)
                .frame(minWidth: 44, minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .padding()
        .presentationCompactAdaptation(.popover)
    }

    // MARK: Formatting

    private func isActive(_ trait: KeyPath<Font.Resolved, Bool>) -> Bool {
        let values = Array(selection.typingAttributes(in: text)[AttributeScopes.SwiftUIAttributes.FontAttribute.self].map { [$0] } ?? [])
        return values.first?.resolve(in: fonts)[keyPath: trait] ?? false
    }

    private func toggle(_ trait: KeyPath<Font.Resolved, Bool>) {
        let enable = !isActive(trait)
        text.transformAttributes(in: &selection) { attributes in
            let resolved = (attributes.font ?? .body).resolve(in: fonts)
            attributes.font = Self.font(
                bold: trait == \.isBold ? enable : resolved.isBold,
                italic: trait == \.isItalic ? enable : resolved.isItalic)
        }
    }

    private static func font(bold: Bool, italic: Bool) -> Font {
        let font = Font.body.bold(bold)
        return italic ? font.italic() : font
    }

    private static func editable(_ markup: String) -> AttributedString {
        BioMarkup.runs(markup).reduce(into: AttributedString()) { result, run in
            var part = AttributedString(run.text)
            part.font = font(bold: run.bold, italic: run.italic)
            result += part
        }
    }

    /// Keeps bold and italic only. Pasted colors, links and attachments are dropped.
    private func markup(_ text: AttributedString) -> String {
        BioMarkup.markup(text.runs.map { run in
            let font = (run.font ?? .body).resolve(in: fonts)
            // !!!: Workaround. A pasted image or Genmoji leaves an invisible placeholder character behind. Remove it.
            let content = String(text[run.range].characters).replacing("\u{FFFC}", with: "")
            return BioMarkup.Run(text: content, bold: font.isBold, italic: font.isItalic)
        })
    }
}
