import SwiftUI

/// Creates a group, or changes its name, image and description.
struct GroupEditor: View {
    /// Nil for a new group.
    var group: OrbitGroup?
    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var about = ""
    @State private var photo: Data?
    /// The creator chooses. There is no default.
    @State private var isPrivate: Bool?
    @State private var allowsRequests = false
    @State private var choosesPhoto = false
    @State private var hasFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 18) {
                        Avatar(photo: photo, size: 72, fallback: .group)
                        Button("Choose photo", systemImage: "photo") { choosesPhoto = true }
                            .buttonStyle(.borderless)
                            .fontWeight(.medium)
                    }
                    .photoChooser(isPresented: $choosesPhoto) { photo = $0 }
                }
                Section("Group name") {
                    TextField("Name your group", text: $name)
                        .onChange(of: name) { _, text in
                            let limited = TextRules.name(text)
                            if limited != text { name = limited }
                        }
                }
                if group == nil {
                    Section("Who can join?") {
                        choice(false, "Public", "Anyone on the mesh", "lock.open")
                        choice(true, "Private", "Admin approval or QR invitation", "lock")
                    }
                }
                if isPrivate == false {
                    Section {
                        TextField("What’s this group about?", text: $about, axis: .vertical)
                            .lineLimit(2...6)
                            .onChange(of: about) { _, text in
                                let limited = TextRules.name(text, limit: TextRules.groupDescription)
                                if limited != text { about = limited }
                            }
                    } header: {
                        HStack {
                            Text("Description (optional)")
                            Spacer()
                            Text("\(about.utf8.count) / \(TextRules.groupDescription) bytes").monospacedDigit()
                        }
                    } footer: {
                        Text("Anyone nearby can see the image, name and description.")
                    }
                } else if isPrivate == true {
                    Section {
                        if group == nil { Toggle("Allow access requests", isOn: $allowsRequests) }
                    } footer: {
                        Text("While requests are on, anyone nearby can see the image and name. Only admins can grant access.")
                    }
                }
            }
            .orbitForm()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(group == nil ? "New group" : "Edit group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(group == nil ? "Create group" : "Save", action: save)
                        .disabled(!TextRules.isValidName(name) || isPrivate == nil)
                }
            }
        }
        .interactiveDismissDisabled(!name.isEmpty)
        .onAppear {
            guard let group, isPrivate == nil else { return }
            name = group.summary.name
            about = group.summary.about
            photo = account.image(group.summary.image)
            isPrivate = group.summary.isPrivate
        }
        .alert("The group couldn’t be saved. Try again.", isPresented: $hasFailed) {}
    }

    private func choice(_ value: Bool, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String) -> some View {
        Button { isPrivate = value } label: {
            HStack(spacing: 13) {
                Image(systemName: symbol).foregroundStyle(.tint).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(.semibold)
                    Text(detail).font(.subheadline).foregroundStyle(Color(.slate))
                }
                Spacer()
                if isPrivate == value { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPrivate == value ? .isSelected : [])
    }

    private func save() {
        guard let isPrivate else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let about = about.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if let group {
                guard try account.edit(group.id, name: name, about: about, image: photo) else { return hasFailed = true }
                dismiss()
            } else {
                let summary = GroupSummary(isPrivate: isPrivate, name: name, image: nil, about: about)
                router.open(.group(try account.createGroup(summary, allowsRequests: allowsRequests, image: photo)))
            }
        } catch {
            hasFailed = true
        }
    }
}
