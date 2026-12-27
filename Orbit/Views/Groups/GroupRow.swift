import SwiftUI

/// A group in a list.
struct GroupRow: View {
    let summary: GroupSummary
    var detail: LocalizedStringKey?
    var showsAbout = false
    var thread: UUID?
    @Environment(Account.self) private var account

    var body: some View {
        HStack(spacing: 13) {
            Avatar(photo: account.image(summary.image), fallback: .group)
            VStack(alignment: .leading, spacing: 3) {
                Text(summary.name).fontWeight(.semibold).lineLimit(1)
                Text(detail ?? summary.accessTitle).font(.subheadline).foregroundStyle(Color(.slate))
                if showsAbout, !summary.about.isEmpty { Text(summary.about).font(.subheadline).lineLimit(3) }
            }
            Spacer(minLength: 8)
            if let thread, account.state.unread.contains(thread) { UnreadMark() }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The group's image, name and access type at the top of a screen.
struct GroupHeader: View {
    let summary: GroupSummary
    var role: LocalizedStringKey?
    @Environment(Account.self) private var account

    var body: some View {
        VStack(spacing: 8) {
            Avatar(photo: account.image(summary.image), size: 78, fallback: .group)
                .padding(5)
                .background(Color(.edge), in: .circle)
                .shadow(color: .black.opacity(0.12), radius: 11, y: 7)
            Text(summary.name).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            HStack(spacing: 4) {
                Text(summary.accessTitle)
                if let role {
                    Text(verbatim: "·")
                    Text(role)
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color(.slate))
            if !summary.about.isEmpty { Text(summary.about).font(.subheadline).padding(.top, 2) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
    }
}

extension GroupSummary {
    var accessTitle: LocalizedStringKey { isPrivate ? "Private group" : "Public group" }
}

extension ReportReason {
    var title: LocalizedStringKey {
        switch self {
        case .spam: "Spam"
        case .harassment: "Harassment"
        case .inappropriate: "Inappropriate content"
        case .other: "Other"
        }
    }
}
