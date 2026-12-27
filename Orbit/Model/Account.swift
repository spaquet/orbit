import Foundation
import Observation

/// A local alert to show. Carries no names or content.
enum Alert {
    case interaction
    case message(thread: UUID)
    case groupMessage(thread: UUID)
    case groupActivity
    case accessRequest
    case report
}

/// The active local profile with its contacts, chats and groups. Nothing is shared between accounts.
@Observable
final class Account {
    let localID: UUID
    var profile: LocalProfile
    var state: AccountState
    /// Shared profiles within reach, including people never saved.
    var live: [ProfileID: MeshPeer] { mesh.isSharing ? mesh.peers : [:] }
    var nearbyGroups: [Data: NearbyGroup] = [:]
    /// The invitation being reviewed: the admin asked, and the group once they describe it.
    @ObservationIgnored var offered: (admin: ProfileID, summary: GroupSummary?)?
    /// Requests sent during this session. Stopping sharing clears them.
    var outgoing: [ProfileID: IncomingRequest.Kind] = [:]
    var invitation: (group: GroupID, invitation: Invitation)?
    /// The conversation currently visible and unlocked.
    @ObservationIgnored var visibleThread: UUID?
    @ObservationIgnored var isActivityVisible = false

    @ObservationIgnored let keys: ProfileKeys
    @ObservationIgnored let vault: Vault
    @ObservationIgnored let mesh: Mesh
    @ObservationIgnored var onAlert: ((Alert) -> Void)?
    /// Called when an alert no longer applies.
    @ObservationIgnored var onResolved: ((UUID?) -> Void)?
    @ObservationIgnored private var conversations: [UUID: Conversation] = [:]
    /// Photos of unsaved people and nearby groups. Memory only.
    private var passingImages: [Data: Data] = [:]
    @ObservationIgnored private var storedImages: [Data: Data] = [:]
    @ObservationIgnored private var fetching: Set<Data> = []
    @ObservationIgnored private var strangers: [ProfileID: RateLimit] = [:]
    @ObservationIgnored private var strangerTotal = RateLimit(burst: 30, perSecond: 0.2)
    @ObservationIgnored var noticesHeard: [GroupID: Date] = [:]
    @ObservationIgnored private var lastPurge = Date.distantPast
    @ObservationIgnored var announcedTags: [Data: GroupID] = [:]
    /// People this phone recently gave a public group to, so they also learn of its changes.
    ///
    /// - Important: Privacy. Keep this in memory and out of every view. Public groups have no member list or count.
    @ObservationIgnored var readers: [GroupID: Set<ProfileID>] = [:]

    /// Loads a profile's stored state and removes what expired.
    ///
    /// - Throws: An error when stored state exists but can't be read.
    /// - Important: Never replace unreadable state with an empty one here. The next save would erase the profile's contacts,
    ///   connections and groups for good.
    init(profile: LocalProfile, keys: ProfileKeys, vault: Vault, mesh: Mesh) throws {
        state = try vault.load(AccountState.self, from: "state") ?? AccountState()
        localID = profile.id
        self.profile = profile
        self.keys = keys
        self.vault = vault
        self.mesh = mesh
        purge()
        Task { [weak self, vault, threads] in
            for thread in threads {
                let messages = await Self.readMessages(of: thread, from: vault)
                self?.adopt(messages, as: thread)
            }
            self?.purge()
        }
    }

    var id: ProfileID { profile.card.id }
    var me: GroupMember { GroupMember(profile.card) }

    /// Writes everything except messages and images. Call it after each change to ``state``.
    func save() {
        try? vault.save(state, as: "state")
    }

    // MARK: Conversations

    /// The conversations of every known person and group.
    private var threads: [UUID] { state.people.values.map(\.thread) + state.groups.values.map(\.thread) }

    @concurrent
    private nonisolated static func readMessages(of thread: UUID, from vault: Vault) async -> [Message] {
        Conversation.load(thread, from: vault)
    }

    /// Keeps a conversation that was read in the background.
    ///
    /// - Important: Keep both checks. The thread may have been opened or received a message meanwhile, and replacing it would
    ///   lose that message. It may also have been deleted, and keeping it would bring erased messages back.
    private func adopt(_ messages: [Message], as thread: UUID) {
        guard conversations[thread] == nil, threads.contains(thread) else { return }
        conversations[thread] = Conversation(id: thread, vault: vault, stored: messages)
    }

    /// The messages of a thread. Loads them now if the background hasn't reached them yet.
    func conversation(_ thread: UUID) -> Conversation {
        if let conversation = conversations[thread] { return conversation }
        let conversation = Conversation(id: thread, vault: vault)
        conversations[thread] = conversation
        return conversation
    }

    /// Erases a thread's messages, unread mark and alert.
    func deleteConversation(_ thread: UUID) {
        conversations[thread]?.endVisit()
        conversations[thread] = nil
        vault.remove(Conversation.file(thread))
        state.unread.remove(thread)
        onResolved?(thread)
    }

    /// Clears every ephemeral message that was being read, such as when Orbit leaves the foreground.
    func endVisits() {
        for conversation in conversations.values { conversation.endVisit() }
        visibleThread = nil
        isActivityVisible = false
    }

    /// Forgets what only mattered while this profile was shared.
    func stopSharing() {
        outgoing = [:]
        nearbyGroups = [:]
        readers = [:]
        invitation = nil
        passingImages = [:]
        if state.requests.contains(where: { $0.kind == .save }) {
            state.requests.removeAll { $0.kind == .save }
            save()
        }
    }

    /// Clears the unread mark of a conversation. This doesn't consume its ephemeral messages.
    func markRead(_ thread: UUID) {
        guard state.unread.contains(thread) else { return }
        state.unread.remove(thread)
        save()
        onResolved?(thread)
    }

    /// Clears the new mark of Activity. Open decisions stay.
    func activitySeen() {
        guard state.hasNewActivity else { return }
        state.hasNewActivity = false
        save()
        onResolved?(nil)
    }

    /// Whether Activity has something new or waiting for a decision.
    var hasActivity: Bool {
        state.hasNewActivity || !state.requests.isEmpty
            || adminGroups.contains { !$0.applicants.isEmpty || !visibleReports($0).isEmpty }
    }

    /// Unread conversations and open decisions, as shown on the app icon.
    var pendingCount: Int {
        state.unread.count + state.requests.count + adminGroups.reduce(0) { $0 + $1.applicants.count + visibleReports($1).count }
    }

    /// Deletes expired messages, requests and replay records.
    ///
    /// Skips conversations that aren't loaded yet, so launch never waits for them. They remove expired messages as they load.
    func purge(now: Date = .now) {
        lastPurge = now
        let day: TimeInterval = 86_400
        for conversation in conversations.values { conversation.purge(now: now) }
        let threads = Set(threads)
        state.received = state.received.filter { now.timeIntervalSince($0.value) < day + Packet.clockTolerance }
        state.awaitedAdmins = state.awaitedAdmins.filter { now.timeIntervalSince($0.value) < day }
        state.requests.removeAll { now.timeIntervalSince($0.date) > day }
        state.emoji.removeAll { now.timeIntervalSince($0.date) > 7 * day }
        state.events.removeAll { now.timeIntervalSince($0.date) > 30 * day }
        let expired = state.unread.filter { !threads.contains($0) || conversations[$0]?.messages.isEmpty == true }
        state.unread.subtract(expired)
        save()
        for thread in expired { onResolved?(thread) }
    }

    /// Records a message ID. Returns false for a duplicate.
    func isNew(_ id: MessageID) -> Bool {
        guard state.received[id] == nil else { return false }
        state.received[id] = .now
        return true
    }

    /// Limits unsolicited requests, emoji and reports, for each person and in total.
    func allowStranger(_ id: ProfileID) -> Bool {
        if strangers.count > 300 { strangers = [:] }
        return strangers[id, default: RateLimit(burst: 5, perSecond: 1.0 / 60)].allow() && strangerTotal.allow()
    }

    // MARK: Images

    /// A photo or group image already on this device.
    func image(_ hash: Data?) -> Data? {
        guard let hash else { return nil }
        if let image = passingImages[hash] ?? storedImages[hash] { return image }
        guard let image = try? vault.loadData("image-" + hash.hex) else { return nil }
        storedImages[hash] = image
        return image
    }

    /// Requests a missing image once, then keeps it in memory or on disk.
    ///
    /// - Parameters:
    ///   - hash: The image to load. Does nothing for `nil` or an image already here.
    ///   - keep: Whether to store it on disk, such as for a saved person.
    ///   - fetch: Requests the image from a peer.
    func loadImage(_ hash: Data?, keep: Bool = false, fetch: @escaping (Data) async -> Data?) {
        guard let hash, image(hash) == nil, !fetching.contains(hash), fetching.count < 6 else {
            if keep, let hash { keepImage(hash) }
            return
        }
        fetching.insert(hash)
        Task {
            let data = await fetch(hash)
            fetching.remove(hash)
            guard let data else { return }
            if passingImages.count > 200 { passingImages = [:] }
            passingImages[hash] = data
            if keep || isImageNeeded(hash) { keepImage(hash) }
        }
    }

    /// Moves an image from memory to encrypted storage.
    func keepImage(_ hash: Data) {
        guard let data = passingImages[hash], (try? vault.saveData(data, as: "image-" + hash.hex)) != nil else { return }
        storedImages[hash] = data
        passingImages[hash] = nil
    }

    /// Stores an image chosen on this device.
    ///
    /// - Returns: Its hash, or `nil` without an image.
    func storeImage(_ data: Data?) throws -> Data? {
        guard let data else { return nil }
        let hash = StandardImage.hash(data)
        try vault.saveData(data, as: "image-" + hash.hex)
        storedImages[hash] = data
        return hash
    }

    /// Deletes a stored image nobody refers to anymore.
    func dropImage(_ hash: Data?) {
        guard let hash, !isImageNeeded(hash) else { return }
        storedImages[hash] = nil
        vault.remove("image-" + hash.hex)
    }

    private func isImageNeeded(_ hash: Data) -> Bool {
        profile.card.photo == hash || state.people.values.contains { $0.isSaved && $0.card.photo == hash }
            || state.groups.values.contains { $0.summary.image == hash }
    }
}

// MARK: - Mesh events

extension Account: MeshDelegate {
    var meshCard: ProfileCard { profile.card }

    var meshLookupKeys: [Data] { state.people.values.filter(\.isConnected).map(\.card.noiseKey) }

    func meshIsBlocked(noiseKey: Data) -> Bool {
        state.blocked.contains { $0.noiseKey == noiseKey }
    }

    func meshPeerAppeared(_ peer: MeshPeer) {
        refreshSaved(peer)
        loadImage(peer.card.photo) { [mesh] in await mesh.fetchPhoto($0, from: peer.id) }
        syncGroups(with: peer)
    }

    func meshPeerDisappeared(_ id: ProfileID) {
        outgoing[id] = nil
        // A save request needs both people present. It disappears with them.
        if state.requests.contains(where: { $0.card.id == id && $0.kind == .save }) {
            state.requests.removeAll { $0.card.id == id && $0.kind == .save }
            save()
        }
    }

    func meshReceived(_ message: PrivateMessage, id: MessageID, from peer: MeshPeer) -> Bool {
        guard !isBlocked(peer.id) else { return false }
        switch message {
        case .emoji(let emoji): return receiveEmoji(emoji, id: id, from: peer)
        case .connectionRequest: return receiveConnectionRequest(id, from: peer)
        case .connectionResponse(let accepted): return receiveConnectionResponse(accepted, from: peer)
        case .connectionEnded: return receiveConnectionEnded(from: peer)
        case .saveRequest: return receiveSaveRequest(id, from: peer)
        case .saveResponse(let accepted): return receiveSaveResponse(accepted, from: peer)
        case .text(let content): return receiveText(content, id: id, from: peer)
        default: return receiveGroupMessage(message, id: id, from: peer)
        }
    }

    func meshPhoto(_ hash: Data, for peer: MeshPeer) -> Data? {
        if hash == profile.card.photo { return image(hash) }
        // Group images reach fellow members, and anyone who was offered an invitation.
        let isAllowed = state.groups.values.contains {
            $0.isActive && $0.summary.image == hash && ($0.state.admits(peer.id) || invitation?.group == $0.id)
        }
        return isAllowed ? image(hash) : nil
    }

    func meshNoticeImage(_ hash: Data) -> Data? {
        state.groups.values.contains { $0.summary.image == hash && isAnnounced($0) } ? image(hash) : nil
    }

    func meshMaintain() {
        if lastPurge.timeIntervalSinceNow < -900 { purge() }
        announceGroups()
    }
}
