import Foundation

/// Unsaved edits of a profile. Nothing here is shared until it is saved.
struct ProfileDraft: Equatable {
    var name = ""
    var bio = ""
    /// Standardized JPEG.
    var photo: Data?
    var allowsMeetingDetails = true
    var allowsSaving = true
    var prefersEphemeral = false

    var isValid: Bool { TextRules.isValidName(name) }

    /// Copies the edits to a card with the same cleanup every receiver applies.
    func apply(to card: inout ProfileCard) {
        card.name = TextRules.name(name.trimmingCharacters(in: .whitespacesAndNewlines))
        card.bio = bio
        card.photo = photo.map(StandardImage.hash)
        card.allowsMeetingDetails = allowsMeetingDetails
        card.allowsSaving = allowsSaving
    }
}
