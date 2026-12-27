import Foundation

/// When and where people met. Stored only if the other person allowed it.
nonisolated struct Meeting: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var date: Date
    var place: String?
}

/// Someone this profile saved or has a chat with. Unsaved people keep only their name, ID and keys.
nonisolated struct Person: Codable, Identifiable, Sendable {
    /// Whether both people approved chatting. An ended connection keeps the chat readable.
    enum Connection: String, Codable {
        case none, connected, ended
    }

    var card: ProfileCard
    var isSaved = false
    /// Oldest first.
    var meetings: [Meeting] = []
    var connection = Connection.none
    /// Local conversation ID, unrelated to the profile.
    var thread = UUID()
    /// Whether both people agreed to save each other, so Orbit stops offering it. Optional, because older files lack it.
    var savedEachOther: Bool?

    var id: ProfileID { card.id }
    var isConnected: Bool { connection == .connected }
}

/// Someone blocked by one local profile. The key stops them before this profile reveals anything.
nonisolated struct BlockedPerson: Codable, Identifiable, Hashable, Sendable {
    let id: ProfileID
    let noiseKey: Data
    let name: String
}

/// A text in a direct or group chat.
nonisolated struct Message: Codable, Identifiable, Hashable, Sendable {
    /// Progress of an own message. Only direct messages can be confirmed as delivered.
    enum Delivery: String, Codable {
        case sending, sent, delivered, failed
    }

    let id: MessageID
    /// Nil for this profile's own messages.
    var author: GroupMember?
    var text: String
    var sentAt: Date
    var arrivedAt = Date.now
    var isEphemeral: Bool
    var delivery: Delivery?

    var isMine: Bool { author == nil }

    /// Whether the lifetime the sender chose has ended.
    func isExpired(now: Date = .now) -> Bool {
        now.timeIntervalSince(sentAt) >= TextContent.lifetime(ephemeral: isEphemeral)
    }
}

/// A request that needs this person's decision.
nonisolated struct IncomingRequest: Codable, Identifiable, Hashable, Sendable {
    /// What the other person asks for.
    enum Kind: String, Codable {
        case connect, save
    }

    let id: MessageID
    let kind: Kind
    let card: ProfileCard
    let date: Date
}

/// An emoji someone sent outside of any chat.
nonisolated struct EmojiEvent: Codable, Identifiable, Hashable, Sendable {
    let id: MessageID
    let card: ProfileCard
    let emoji: String
    let date: Date
}

/// An answer or change worth showing in Activity.
nonisolated struct ActivityEvent: Codable, Identifiable, Hashable, Sendable {
    /// What happened. Raw values are stored, so never rename a case.
    enum Kind: String, Codable {
        case connected, saved, joined, declined, removed, closed, promoted
    }

    var id = UUID()
    let kind: Kind
    /// The person or group.
    let name: String
    var profile: ProfileID?
    let date: Date
}

/// A report an admin received about a participant.
nonisolated struct GroupReport: Codable, Hashable, Identifiable, Sendable {
    let id: MessageID
    let reported: GroupMember
    let reporter: GroupMember
    let reason: ReportReason
    let date: Date
}

/// Someone waiting for an admin's approval.
nonisolated struct GroupApplicant: Codable, Hashable, Identifiable, Sendable {
    let member: GroupMember
    let date: Date
    var id: ProfileID { member.id }
}

/// An admin's change, kept so it can be applied again if another admin's change wins.
nonisolated enum GroupChange: Codable, Hashable, Sendable {
    case admit(GroupMember)
    case remove(ProfileID)
    case ban(ProfileID)
    case liftBan(ProfileID)
    case promote(GroupMember)
    case stepDown(ProfileID)
    case edit(GroupSummary)
    case allowRequests(Bool)
    case close

    /// Returns nil when the state already reflects the change or its limits prevent it.
    func applied(to state: GroupState) -> GroupState? {
        var next = state
        switch self {
        case .admit(let member):
            guard state.summary.isPrivate, !state.isBanned(member.id), !state.isMember(member.id),
                  state.members.count < GroupState.maxMembers else { return nil }
            next.members.append(member)
        case .remove(let id):
            next.members.removeAll { $0.id == id }
            next.admins.removeAll { $0.id == id }
        case .ban(let id):
            next.members.removeAll { $0.id == id }
            next.admins.removeAll { $0.id == id }
            if !state.isBanned(id), state.bans.count < GroupState.maxBans { next.bans.append(id) }
        case .liftBan(let id): next.bans.removeAll { $0 == id }
        case .promote(let member):
            guard state.admits(member.id), !state.isAdmin(member.id), state.admins.count < GroupState.maxAdmins else { return nil }
            next.admins.append(member)
        case .stepDown(let id):
            guard state.admins.count > 1 else { return nil }
            next.admins.removeAll { $0.id == id }
            next.members.removeAll { $0.id == id }
        case .edit(let summary): next.summary = summary
        case .allowRequests(let allowed): next.allowsRequests = allowed && state.summary.isPrivate
        case .close: next.isClosed = true
        }
        return next == state || (next.admins.isEmpty && !next.isClosed) ? nil : next
    }
}

/// A group as stored by one profile. Named to avoid a clash with SwiftUI's `Group`.
nonisolated struct OrbitGroup: Codable, Identifiable, Sendable {
    /// Whether this profile still has access.
    enum Standing: String, Codable {
        case active, removed, closed
    }

    var state: GroupState
    var key: Data
    /// Signed states that changed the admins, oldest first.
    var adminHistory: [GroupState] = []
    /// A verified older state received while catching up.
    var staged: GroupState?
    var lastChange: GroupChange?
    var standing = Standing.active
    var thread = UUID()
    var applicants: [GroupApplicant] = []
    var reports: [GroupReport] = []
    /// Names behind banned IDs, known only to the admin who saw them.
    var bannedNames: [ProfileID: String] = [:]
    /// People seen posting. A public group has no member list to choose from.
    var authors: [GroupMember] = []

    var id: GroupID { state.id }
    var summary: GroupSummary { state.summary }
    var isActive: Bool { standing == .active }
}

/// A group offer heard nearby.
nonisolated struct NearbyGroup: Identifiable, Hashable, Sendable {
    let tag: Data
    let summary: GroupSummary
    let source: RoutingID
    let heardAt: Date
    var id: Data { tag }
}

/// Everything one local profile stores besides images and messages.
nonisolated struct AccountState: Codable, Sendable {
    var people: [ProfileID: Person] = [:]
    var blocked: [BlockedPerson] = []
    var groups: [GroupID: OrbitGroup] = [:]
    var requests: [IncomingRequest] = []
    var emoji: [EmojiEvent] = []
    var events: [ActivityEvent] = []
    var unread: Set<UUID> = []
    var hasNewActivity = false
    /// Recently received message IDs, so a replay never returns a consumed message.
    var received: [MessageID: Date] = [:]
    /// Admins this profile asked for access. Only they can add it to a group.
    var awaitedAdmins: [ProfileID: Date] = [:]
}

nonisolated extension AccountState {
    /// Fields added by a later version start empty, so an update never discards what is already stored.
    ///
    /// - Important: Workaround. Keep this instead of the synthesized version, which rejects the whole file when one field is
    ///   missing. That would erase every contact and group after an update. List each new field of `AccountState` here.
    ///   Fields added to the records inside it, such as ``Person`` or ``OrbitGroup``, must be optional.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ initial: T) throws -> T {
            try values.decodeIfPresent(T.self, forKey: key) ?? initial
        }
        self.init(
            people: try value(.people, [:]), blocked: try value(.blocked, []), groups: try value(.groups, [:]),
            requests: try value(.requests, []), emoji: try value(.emoji, []), events: try value(.events, []),
            unread: try value(.unread, []), hasNewActivity: try value(.hasNewActivity, false),
            received: try value(.received, [:]), awaitedAdmins: try value(.awaitedAdmins, [:]))
    }
}
