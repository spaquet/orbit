import SwiftUI

/// Offers a successor for each group that would lose its last admin. It never prevents the deletion.
struct DeleteProfileView: View {
    let onDelete: () -> Void
    @Environment(Account.self) private var account
    @State private var confirmsDelete = false

    var body: some View {
        let groups = account.groups.filter(account.isLastAdmin)
        CardForm {
            if !groups.isEmpty {
                Section {
                    ForEach(groups) { group in
                        NavigationLink {
                            SuccessorView(id: group.id, isDeletingProfile: true) {}
                        } label: {
                            GroupRow(summary: group.summary, detail: "You’re the last admin")
                        }
                    }
                } header: {
                    Text("Choose a new admin for these groups, or delete anyway.").headerNote()
                }
            }
            Section {
                Button(groups.isEmpty ? "Delete my profile" : "Delete anyway", role: .destructive) { confirmsDelete = true }
            } footer: {
                Text("This permanently deletes this profile, its contacts, chats, groups and keys. There’s no backup and you can’t recover it. Copies on other devices remain.")
            }
        }
        .orbitForm()
        .navigationTitle("Delete my profile")
        .navigationBarTitleDisplayMode(.inline)
        .confirmation(
            "Delete my profile", isPresented: $confirmsDelete, message: "“\(account.profile.card.name)” can’t be recovered.", action: onDelete)
    }
}
