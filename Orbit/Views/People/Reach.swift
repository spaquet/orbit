import SwiftUI

extension Account {
    /// A photo to show for someone who is reachable or saved.
    func photo(of id: ProfileID) -> Data? {
        image(live[id]?.card.photo ?? state.people[id]?.card.photo)
    }

    /// A name to show for someone, even when their card is unknown.
    func name(of id: ProfileID) -> String {
        card(id)?.name ?? String(localized: "Someone nearby")
    }
}

/// How someone can be reached, always in words as well as color.
struct ReachLabel: View {
    let id: ProfileID
    /// Whether a live link stands out in teal. Lists stay neutral and mark it on the portrait.
    var isProminent = true
    @Environment(Account.self) private var account

    var body: some View {
        let hops = account.live[id]?.hops
        Text(text(hops)).foregroundStyle(hops == nil || !isProminent ? Color(.slate) : Color(.liveTeal))
    }

    private func text(_ hops: Int?) -> LocalizedStringKey {
        switch hops {
        case nil: "Offline"
        case 1: "Direct Bluetooth link"
        case 2: "Via 1 relay"
        case let hops?: "Via \(hops - 1) relays"
        }
    }
}

/// A person in a list.
struct PersonRow: View {
    let id: ProfileID
    let name: String
    @Environment(Account.self) private var account

    var body: some View {
        HStack(spacing: 13) {
            Avatar(photo: account.photo(of: id), isLive: account.live[id]?.hops == 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).fontWeight(.semibold).lineLimit(1)
                ReachLabel(id: id, isProminent: false).font(.subheadline)
            }
            Spacer(minLength: 8)
            if account.person(id)?.isSaved != true {
                Text("New")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(.wash), in: .capsule)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
