import SwiftUI

/// The fields shared by setup, Create profile and Edit profile.
struct ProfileFields: View {
    @Binding var draft: ProfileDraft
    @State private var choosesPhoto = false

    var body: some View {
        Section {
            HStack(spacing: 18) {
                Avatar(photo: draft.photo, size: 72)
                Button("Choose photo", systemImage: "photo") { choosesPhoto = true }
                    .buttonStyle(.borderless)
                    .fontWeight(.medium)
            }
            .photoChooser(isPresented: $choosesPhoto) { draft.photo = $0 }
        }
        Section("Username") {
            TextField("Your display name", text: $draft.name)
                .textContentType(.nickname)
                .autocorrectionDisabled()
                .onChange(of: draft.name) { _, name in
                    let limited = TextRules.name(name)
                    if limited != name { draft.name = limited }
                }
        }
        Section("Bio") { BioEditor(bio: $draft.bio) }
        Section {
            Toggle("Let others save when and where we met", isOn: $draft.allowsMeetingDetails)
        } footer: {
            Text("Applies to future meetings. Saved details stay unchanged.")
        }
        Section {
            Toggle("Allow saving", isOn: $draft.allowsSaving)
        } footer: {
            Text("When off, neither of you can save the other’s profile unless you both agree after connecting. Existing copies stay unchanged.")
        }
        Section {
            Picker("Default message type", selection: $draft.prefersEphemeral) {
                Text("Standard").tag(false)
                Text("Ephemeral").tag(true)
            }
        } footer: {
            Text("Only you see this choice. You can change it for each message.")
        }
    }
}

/// How a profile looks to people nearby.
struct ProfilePreview: View {
    let name: String
    let bio: String
    let photo: Data?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Avatar(photo: photo, size: 112)
                Text(name.isEmpty ? String(localized: "Your name") : name).font(.title.bold())
                Text(BioMarkup.attributed(bio)).lineSpacing(3)
                Text("Public preview").font(.footnote).foregroundStyle(Color(.slate)).padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .background { Aura().ignoresSafeArea() }
        .accessibilityElement(children: .combine)
    }
}

/// The inline preview used when there is no room for a preview pane.
struct PreviewSection: View {
    let draft: ProfileDraft

    var body: some View {
        Section("Public preview") {
            VStack(alignment: .leading, spacing: 6) {
                Text(draft.name.isEmpty ? String(localized: "Your name") : draft.name).font(.headline)
                if !draft.bio.isEmpty { Text(BioMarkup.attributed(draft.bio)) }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
