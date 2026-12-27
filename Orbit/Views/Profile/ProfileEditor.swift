import SwiftUI

/// Creates or edits a profile. Nothing changes until Save.
struct ProfileEditor: View {
    let isNew: Bool
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProfileDraft()
    @State private var original = ProfileDraft()
    @State private var confirmsDiscard = false
    @State private var hasFailed = false

    var body: some View {
        NavigationStack {
            GeometryReader { space in
                let isWide = space.size.width >= 660
                HStack(spacing: 0) {
                    form(showsPreview: !isWide)
                        // Beside the preview, the system leaves no margin on this side.
                        .padding(.trailing, isWide ? 16 : 0)
                    if isWide {
                        ProfilePreview(name: draft.name, bio: draft.bio, photo: draft.photo).frame(width: space.size.width * 0.42)
                    }
                }
            }
            .background(Color(.mist).ignoresSafeArea())
            .navigationTitle(isNew ? "Create profile" : "Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) {
                        if draft == original { dismiss() } else { confirmsDiscard = true }
                    }
                    .labelStyle(.iconOnly)
                    .confirmationDialog("Discard your changes?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                        Button("Discard changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!draft.isValid) }
            }
        }
        .presentationSizing(.page)
        .interactiveDismissDisabled(draft != original)
        .onAppear {
            guard !isNew, original.name.isEmpty else { return }
            let profile = account.profile
            original = ProfileDraft(
                name: profile.card.name, bio: profile.card.bio, photo: account.image(profile.card.photo),
                allowsMeetingDetails: profile.card.allowsMeetingDetails, allowsSaving: profile.card.allowsSaving,
                prefersEphemeral: profile.prefersEphemeral)
            draft = original
        }
        .alert("Your profile couldn’t be saved on this device. Try again.", isPresented: $hasFailed) {}
    }

    private func form(showsPreview: Bool) -> some View {
        CardForm {
            // !!!: Workaround. The bio editor reads its text only when it appears. Showing it before `onAppear` loaded the
            // draft would leave it empty, and saving would then erase the bio.
            if isNew || !original.name.isEmpty { ProfileFields(draft: $draft) }
            if showsPreview { PreviewSection(draft: draft) }
            if !isNew {
                Section {
                    NavigationLink("Delete my profile") {
                        DeleteProfileView {
                            dismiss()
                            Task { await model.deleteProfile() }
                        }
                    }
                    .foregroundStyle(Color(.signal))
                }
            }
        }
        .orbitForm()
        .scrollDismissesKeyboard(.interactively)
    }

    private func save() {
        do {
            if isNew { try model.createProfile(draft) } else { try model.updateProfile(draft) }
            dismiss()
            model.toast = isNew ? String(localized: "Profile created · Sharing is off") : String(localized: "Profile saved")
        } catch {
            hasFailed = true
        }
    }
}
