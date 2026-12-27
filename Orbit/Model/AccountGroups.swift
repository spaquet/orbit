import Foundation

/// Groups: creation, admission, state changes, reports and messages.
extension Account {
    /// Outcome of trying to join a group.
    enum JoinResult {
        case joined, requested, unavailable
    }

    /// Every group in Chats, including ones this profile lost access to.
    var groups: [OrbitGroup] {
        state.groups.values.sorted { ($0.summary.name, $0.id.bytes.hex) < ($1.summary.name, $1.id.bytes.hex) }
    }

    var adminGroups: [OrbitGroup] { groups.filter { $0.isActive && $0.state.isAdmin(id) } }

    /// Whether this profile currently administers a group.
    func isAdmin(_ group: OrbitGroup) -> Bool { group.isActive && group.state.isAdmin(id) }

    /// Open reports an admin may see, without blocked people.
    func visibleReports(_ group: OrbitGroup) -> [GroupReport] {
        guard isAdmin(group) else { return [] }
        return group.reports.filter { !isBlocked($0.reported.id) && !isBlocked($0.reporter.id) }
    }

    private func group(thread: UUID) -> OrbitGroup? { state.groups.values.first { $0.thread == thread } }

    // MARK: Creation

    /// Creates a group with this profile as its first admin.
    ///
    /// - Parameters:
    ///   - summary: Access type, name and description. A private group has no description.
    ///   - allowsRequests: Whether people nearby may ask to join. Applies to private groups only.
    ///   - image: A standardized image, or `nil` for the default one.
    /// - Throws: A storage or signing error.
    func createGroup(_ summary: GroupSummary, allowsRequests: Bool, image: Data?) throws -> GroupID {
        var summary = summary
        summary.image = try storeImage(image)
        if summary.isPrivate { summary.about = "" }
        var state = GroupState(id: .random(), summary: summary, allowsRequests: allowsRequests && summary.isPrivate, creator: me)
        let key = Data.random(32)
        try state.sign(key: key, by: keys)
        self.state.groups[state.id] = OrbitGroup(state: state, key: key)
        save()
        announceGroups(force: true)
        return state.id
    }

    // MARK: Admin changes

    /// Signs a new epoch with a fresh key and gives it to everyone reachable who may read it.
    ///
    /// - Returns: `false` when this profile isn't an admin or the change has no effect.
    @discardableResult
    func change(_ id: GroupID, _ change: GroupChange) -> Bool {
        guard var group = state.groups[id], isAdmin(group), var next = change.applied(to: group.state) else { return false }
        let old = group.state
        next.epoch = old.epoch + 1
        next.parent = old.keyHash
        let key = Data.random(32)
        guard (try? next.sign(key: key, by: keys)) != nil else { return false }
        if next.admins != old.admins { group.adminHistory.append(next) }
        group.state = next
        group.key = key
        group.lastChange = change
        switch change {
        case .admit(let member): group.applicants.removeAll { $0.id == member.id }
        case .ban(let id):
            group.applicants.removeAll { $0.id == id }
            group.reports.removeAll { $0.reported.id == id }
        case .allowRequests(false): group.applicants = []
        default: break
        }
        state.groups[id] = group
        if old.summary.image != next.summary.image { dropImage(old.summary.image) }
        save()
        distribute(group)
        noticesHeard[id] = nil
        announceGroups()
        // Tell removed people that they no longer have access, without naming anyone.
        for member in old.members + group.authors where old.admits(member.id) && !next.admits(member.id) && !next.isClosed {
            post(.groupRemoved(id), to: member.id)
        }
        return true
    }

    /// Changes the group's name, description and image. Returns `true` also when nothing differs.
    func edit(_ id: GroupID, name: String, about: String, image: Data?) throws -> Bool {
        guard var summary = state.groups[id]?.summary else { return false }
        summary.name = name
        summary.about = summary.isPrivate ? "" : about
        summary.image = try storeImage(image)
        return summary == state.groups[id]?.summary || change(id, .edit(summary))
    }

    /// Bans a profile and resolves the reports about it. The ban never extends to other profiles of the same person.
    func ban(_ member: GroupMember, in id: GroupID) {
        let reports = state.groups[id]?.reports.filter { $0.reported.id == member.id } ?? []
        state.groups[id]?.bannedNames[member.id] = member.name
        guard change(id, .ban(member.id)) else { return }
        for report in reports { resolve(report, in: id) }
    }

    private func distribute(_ group: OrbitGroup) {
        let audience = group.summary.isPrivate ? group.state.members.map(\.id) : group.authors.map(\.id) + group.state.admins.map(\.id) + readers[group.id, default: []]
        for member in Set(audience) where member != id && live[member] != nil && !group.state.isBanned(member) {
            post(.groupState(group.state, key: group.key), to: member)
        }
    }

    /// Remembers who reads a public group, up to a fixed number.
    private func noteReader(_ id: ProfileID, of group: OrbitGroup) {
        guard !group.summary.isPrivate, readers[group.id, default: []].count < 200 else { return }
        readers[group.id, default: []].insert(id)
    }

    private func post(_ message: PrivateMessage, to id: ProfileID) {
        guard live[id] != nil else { return }
        Task { _ = await mesh.deliver(message, to: id) }
    }

    // MARK: Leaving

    /// The only admin has to hand over before leaving.
    func isLastAdmin(_ group: OrbitGroup) -> Bool {
        isAdmin(group) && group.state.admins.count == 1
    }

    /// People who can take over: members, or reachable people who posted in a public group.
    func successors(_ group: OrbitGroup) -> [GroupMember] {
        let people = group.summary.isPrivate ? group.state.members : group.authors.filter { live[$0.id] != nil }
        return people.filter { $0.id != id && group.state.admits($0.id) && !isBlocked($0.id) }
    }

    /// Promotes a successor and leaves once their phone confirms.
    func handOver(_ id: GroupID, to member: GroupMember) async -> Bool {
        guard live[member.id] != nil else { return false }
        if state.groups[id]?.state.isAdmin(member.id) != true { change(id, .promote(member)) }
        guard let group = state.groups[id], group.state.isAdmin(member.id),
              await mesh.deliver(.groupState(group.state, key: group.key), to: member.id) else { return false }
        // The person may have closed the screen while the successor's phone was confirming.
        guard !Task.isCancelled else { return false }
        leave(id)
        return true
    }

    /// Leaves a group and erases it from this device. The last admin hands over first with ``handOver(_:to:)``.
    func leave(_ id: GroupID) {
        guard let group = state.groups[id] else { return }
        if group.isActive {
            let admins = group.state.admins.filter { $0.id != self.id && live[$0.id] != nil }
            // A remaining admin publishes the change. Without one in reach, an admin signs it before leaving.
            for admin in admins { post(.groupLeft(id), to: admin.id) }
            if admins.isEmpty, isAdmin(group) { change(id, .stepDown(self.id)) }
        }
        discard(id)
    }

    /// Leaves every group that keeps an admin, before this profile is erased.
    func leaveAllGroups() {
        for group in groups where group.isActive && !isLastAdmin(group) { leave(group.id) }
    }

    /// Publishes a final signed state, then erases the group here.
    func deleteGroup(_ id: GroupID) {
        change(id, .close)
        discard(id)
    }

    /// Erases a group from this device.
    func discard(_ id: GroupID) {
        guard let group = state.groups.removeValue(forKey: id) else { return }
        deleteConversation(group.thread)
        dropImage(group.summary.image)
        if invitation?.group == id { invitation = nil }
        save()
    }

    // MARK: Announcements

    /// Whether nonmembers may currently see this group.
    func isAnnounced(_ group: OrbitGroup) -> Bool {
        guard group.isActive else { return false }
        return !group.summary.isPrivate || (group.state.allowsRequests && group.state.isAdmin(id))
    }

    /// Announces groups that can be joined, at most once a minute for each. Skips a group another phone just announced.
    ///
    /// - Parameter force: Announces immediately, such as for a new group.
    func announceGroups(force: Bool = false) {
        let now = Date.now
        nearbyGroups = nearbyGroups.filter { now.timeIntervalSince($0.value.heardAt) < 180 }
        for group in state.groups.values where isAnnounced(group) {
            guard force || now.timeIntervalSince(noticesHeard[group.id] ?? .distantPast) > 60 else { continue }
            noticesHeard[group.id] = now
            let tag = GroupText.tag(key: group.key, at: now)
            if announcedTags.count > 200 { announcedTags = [:] }
            announcedTags[tag] = group.id
            mesh.broadcast(GroupNotice(tag: tag, summary: group.summary))
        }
    }

    func meshReceivedNotice(_ notice: GroupNotice, from source: RoutingID) {
        if let known = state.groups.values.first(where: { GroupText.tags(key: $0.key).contains(notice.tag) }) {
            noticesHeard[known.id] = .now
            return
        }
        guard nearbyGroups.count < 100 || nearbyGroups[notice.tag] != nil else { return }
        // A new key changes the tag, so the latest offer from a phone replaces its earlier one.
        nearbyGroups = nearbyGroups.filter { $0.value.source != source || $0.value.summary.name != notice.summary.name }
        nearbyGroups[notice.tag] = NearbyGroup(tag: notice.tag, summary: notice.summary, source: source, heardAt: .now)
        // The same name under an unknown tag can mean this phone holds an old key.
        if let stale = state.groups.values.first(where: { $0.isActive && !$0.summary.isPrivate && $0.summary.name == notice.summary.name }),
           !notice.summary.isPrivate {
            Task {
                guard let peer = await mesh.connect(to: source) else { return }
                post(.groupSync(stale.id, epoch: stale.state.epoch), to: peer.id)
            }
        }
    }

    /// Groups offered nearby that this profile has not joined.
    var joinableGroups: [NearbyGroup] {
        let joined = state.groups.values.filter(\.isActive).flatMap { GroupText.tags(key: $0.key) }
        return nearbyGroups.values.filter { !joined.contains($0.tag) }.sorted { ($0.summary.name, $0.tag.hex) < ($1.summary.name, $1.tag.hex) }
    }

    /// Called while the group is on screen.
    func loadNearbyImage(_ group: NearbyGroup) {
        loadImage(group.summary.image) { [mesh] in await mesh.fetchNoticeImage($0, from: group.source) }
    }

    // MARK: Joining

    /// Joins a public group, or asks an admin of a private one for access.
    func join(_ group: NearbyGroup) async -> JoinResult {
        guard let peer = await mesh.connect(to: group.source) else { return .unavailable }
        state.awaitedAdmins[peer.id] = .now
        save()
        let before = Set(state.groups.keys)
        guard await mesh.deliver(.groupAccessRequest(tag: group.tag), to: peer.id) else { return .unavailable }
        guard !group.summary.isPrivate else { return .requested }
        // The group state follows as a separate message. This wait is bounded to six seconds.
        for _ in 0..<20 where Set(state.groups.keys) == before { try? await Task.sleep(for: .milliseconds(300)) }
        return Set(state.groups.keys) == before ? .unavailable : .joined
    }

    /// Reads an invitation in the admin's presence. Needs a direct link.
    func open(_ invitation: Invitation) async -> (admin: MeshPeer, summary: GroupSummary)? {
        guard invitation.isValid(), let admin = await mesh.connect(to: invitation.admin), live[admin.id]?.hops == 1 else { return nil }
        offered = (admin.id, nil)
        defer { offered = nil }
        let proof = invitation.proof(admin: admin.card.noiseKey, guest: me.noiseKey)
        guard await mesh.deliver(.invitationOpened(proof: proof), to: admin.id) else { return nil }
        for _ in 0..<20 where offered?.summary == nil { try? await Task.sleep(for: .milliseconds(200)) }
        guard let summary = offered?.summary else { return nil }
        loadImage(summary.image) { [mesh] in await mesh.fetchPhoto($0, from: admin.id) }
        return (admin, summary)
    }

    /// Accepts an invitation while the admin is still next to this phone.
    func accept(_ invitation: Invitation, from admin: ProfileID) async -> JoinResult {
        guard invitation.isValid(), let peer = live[admin], peer.hops == 1 else { return .unavailable }
        state.awaitedAdmins[admin] = .now
        let before = Set(state.groups.keys)
        let proof = invitation.proof(admin: peer.card.noiseKey, guest: me.noiseKey)
        guard await mesh.deliver(.invitationAccepted(proof: proof), to: admin) else { return .unavailable }
        for _ in 0..<30 where Set(state.groups.keys) == before { try? await Task.sleep(for: .milliseconds(300)) }
        return Set(state.groups.keys) == before ? .unavailable : .joined
    }

    /// Creates a new single-use invitation, replacing the previous one.
    func makeInvitation(for id: GroupID) -> Invitation? {
        guard mesh.isSharing, let group = state.groups[id], isAdmin(group), group.summary.isPrivate else { return nil }
        let new = Invitation(admin: mesh.routing)
        invitation = (id, new)
        return new
    }

    /// Approves or declines a request for access.
    func answer(_ applicant: GroupApplicant, in id: GroupID, approve: Bool) {
        guard let group = state.groups[id], isAdmin(group) else { return }
        state.groups[id]?.applicants.removeAll { $0.id == applicant.id }
        if approve {
            change(id, .admit(applicant.member))
        } else {
            post(.groupDeclined(name: group.summary.name), to: applicant.id)
            save()
        }
        onResolved?(nil)
    }

    // MARK: Reports

    /// Reachable admins other than the reported person.
    func reportRecipients(_ group: OrbitGroup, about reported: ProfileID) -> [ProfileID] {
        group.state.admins.map(\.id).filter { $0 != reported && $0 != id && live[$0] != nil }
    }

    /// True when at least one admin confirmed the report. Never queued.
    func report(_ member: GroupMember, reason: ReportReason, in id: GroupID) async -> Bool {
        guard let group = state.groups[id], group.isActive else { return false }
        var isDelivered = false
        for admin in reportRecipients(group, about: member.id) {
            if await mesh.deliver(.groupReport(id, reported: member.id, reason: reason), to: admin) { isDelivered = true }
        }
        return isDelivered
    }

    /// Clears a report here and for the other reachable admins.
    func resolve(_ report: GroupReport, in id: GroupID) {
        state.groups[id]?.reports.removeAll { $0.reported.id == report.reported.id && $0.reporter.id == report.reporter.id }
        save()
        onResolved?(nil)
        for admin in state.groups[id]?.state.admins ?? [] where admin.id != self.id && admin.id != report.reported.id {
            post(.groupReportResolved(id, reported: report.reported.id, reporter: report.reporter.id), to: admin.id)
        }
    }

    // MARK: Group messages from sessions

    /// Private memberships are only mentioned to people already on the member list.
    func syncGroups(with peer: MeshPeer) {
        for group in state.groups.values where group.isActive {
            let isKnown = group.summary.isPrivate
                ? group.state.isMember(peer.id)
                : group.state.isAdmin(peer.id) || group.authors.contains { $0.id == peer.id }
            if isKnown { post(.groupSync(group.id, epoch: group.state.epoch), to: peer.id) }
        }
    }

    /// Handles group administration inside a session. Checks the sender's role for each kind of message.
    ///
    /// - Returns: Whether to acknowledge the message.
    func receiveGroupMessage(_ message: PrivateMessage, id: MessageID, from peer: MeshPeer) -> Bool {
        switch message {
        case .groupSync(let group, let epoch): return answerSync(group, epoch: epoch, from: peer)
        case .groupState(let state, let key): return receive(state, key: key, from: peer)
        case .groupAccessRequest(let tag): return receiveAccessRequest(tag, from: peer)
        case .groupDeclined(let name):
            guard state.awaitedAdmins.removeValue(forKey: peer.id) != nil else { return false }
            record(.declined, name: name)
            return true
        case .groupRemoved(let group):
            guard let known = state.groups[group], known.state.isAdmin(peer.id) else { return false }
            if known.isActive { loseAccess(group, .removed) }
            return true
        case .groupLeft(let group):
            guard let known = state.groups[group], isAdmin(known) else { return false }
            change(group, .remove(peer.id))
            return true
        case .groupReport(let group, let reported, let reason):
            return receiveReport(group, reported: reported, reason: reason, id: id, from: peer)
        case .groupReportResolved(let group, let reported, let reporter):
            guard let known = state.groups[group], isAdmin(known), known.state.isAdmin(peer.id) else { return false }
            state.groups[group]?.reports.removeAll { $0.reported.id == reported && $0.reporter.id == reporter }
            save()
            onResolved?(nil)
            return true
        case .invitationOpened(let proof):
            guard let group = validInvitation(proof, from: peer) else { return false }
            post(.invitationDetails(group.summary), to: peer.id)
            return true
        case .invitationDetails(let summary):
            // Only the admin whose code was scanned may describe the group.
            guard offered?.admin == peer.id else { return false }
            offered?.summary = summary
            return true
        case .invitationAccepted(let proof):
            guard let group = validInvitation(proof, from: peer) else { return false }
            invitation = nil
            if group.state.isMember(peer.id) {
                post(.groupState(group.state, key: group.key), to: peer.id)
                return true
            }
            return change(group.id, .admit(GroupMember(peer.card)))
        default: return false
        }
    }

    /// Redemption is bound to a live, direct link with this admin.
    private func validInvitation(_ proof: Data, from peer: MeshPeer) -> OrbitGroup? {
        guard let invitation, invitation.invitation.isValid(), peer.hops == 1,
              invitation.invitation.proof(admin: me.noiseKey, guest: peer.card.noiseKey) == proof,
              let group = state.groups[invitation.group], isAdmin(group), !group.state.isBanned(peer.id) else { return nil }
        return group
    }

    private func answerSync(_ id: GroupID, epoch: UInt32, from peer: MeshPeer) -> Bool {
        guard let group = state.groups[id] else { return false }
        // !!!: Privacy. The final state still holds the member list, so only former members may receive it.
        let mayLearnClosing = group.state.isClosed && !group.state.isBanned(peer.id)
            && (!group.summary.isPrivate || group.state.isMember(peer.id))
        guard group.state.admits(peer.id) || mayLearnClosing else {
            // Only an admin's word ends someone's access.
            if isAdmin(group) { post(.groupRemoved(id), to: peer.id) }
            return true
        }
        noteReader(peer.id, of: group)
        if epoch < group.state.epoch {
            Task {
                // Older changes of admins come first, so each step can be verified.
                for old in group.adminHistory where old.epoch > epoch && old.epoch < group.state.epoch {
                    guard await mesh.deliver(.groupState(old, key: nil), to: peer.id) else { return }
                }
                _ = await mesh.deliver(.groupState(group.state, key: group.key), to: peer.id)
            }
        } else if epoch > group.state.epoch, group.isActive {
            post(.groupSync(id, epoch: group.state.epoch), to: peer.id)
        }
        return true
    }

    private func receive(_ new: GroupState, key: Data?, from peer: MeshPeer) -> Bool {
        guard var group = state.groups[new.id] else { return receiveFirst(new, key: key, from: peer) }
        guard group.isActive else { return false }
        let base = group.staged ?? group.state
        guard new.epoch >= group.state.epoch else { return true }
        if new == group.state { return true }
        guard base.authorizes(new) else { return false }

        guard let key else {
            guard new.epoch > base.epoch else { return true }
            if new.isClosed {
                // Members erase the key of a closed group. The admin's signature is enough to pass the closing on.
                group.state = new
                group.staged = nil
                state.groups[new.id] = group
                loseAccess(new.id, .closed)
                return true
            }
            group.staged = new
            group.adminHistory.append(new)
            state.groups[new.id] = group
            save()
            return true
        }
        guard new.matches(key: key) else { return false }
        let isConflict = new.epoch == group.state.epoch
        // !!!: Two admins changed the group at once. Without a server, only a rule every phone applies alike prevents a
        // permanent split: the state with the lower key wins. PROTOCOL.md defines it, so change it on every platform or not at all.
        if isConflict, !key.lexicographicallyPrecedes(group.key) {
            post(.groupState(group.state, key: group.key), to: peer.id)
            return true
        }
        // !!!: Workaround. The winning admin didn't know about this phone's last change, such as a ban. Without applying it
        // again, that change would disappear silently.
        let isUnaware = isConflict || (new.epoch == group.state.epoch + 1 && new.parent != group.state.keyHash)
        let lost = isUnaware && group.state.signer == id ? group.lastChange : nil
        let old = group.state
        if new.admins != old.admins, group.adminHistory.last != new { group.adminHistory.append(new) }
        group.state = new
        group.key = key
        group.staged = nil
        group.lastChange = nil
        group.applicants.removeAll { new.isMember($0.id) || new.isBanned($0.id) || !new.allowsRequests }
        state.groups[new.id] = group
        if old.summary.image != new.summary.image { dropImage(old.summary.image) }
        loadGroupImage(new, from: peer)
        save()
        onResolved?(nil)
        // An admin may never have met the people who got this public group from here. Older states are ignored, so this ends.
        for reader in readers[new.id, default: []] where reader != peer.id && !new.isBanned(reader) {
            post(.groupState(new, key: key), to: reader)
        }
        if new.isClosed {
            loseAccess(new.id, .closed)
        } else if !new.admits(id) {
            loseAccess(new.id, .removed)
        } else {
            if !old.isAdmin(id), new.isAdmin(id) { record(.promoted, name: new.summary.name) }
            if let lost { change(new.id, lost) }
        }
        return true
    }

    /// A group is only added after this profile asked this person for access.
    private func receiveFirst(_ new: GroupState, key: Data?, from peer: MeshPeer) -> Bool {
        guard let key, state.awaitedAdmins[peer.id] != nil, new.matches(key: key), new.admits(id),
              new.isAdmin(peer.id) || (!new.summary.isPrivate && new.admins.contains { new.isSigned(by: $0) }) else { return false }
        state.awaitedAdmins[peer.id] = nil
        state.groups[new.id] = OrbitGroup(state: new, key: key)
        nearbyGroups = nearbyGroups.filter { !GroupText.tags(key: key).contains($0.key) }
        loadGroupImage(new, from: peer)
        if let image = new.summary.image { keepImage(image) }
        if new.summary.isPrivate { record(.joined, name: new.summary.name) } else { save() }
        return true
    }

    private func loadGroupImage(_ group: GroupState, from peer: MeshPeer) {
        loadImage(group.summary.image, keep: true) { [mesh] in await mesh.fetchPhoto($0, from: peer.id) }
    }

    private func loseAccess(_ id: GroupID, _ standing: OrbitGroup.Standing) {
        guard let group = state.groups[id], group.isActive else { return }
        state.groups[id]?.standing = standing
        state.groups[id]?.key = Data()
        state.groups[id]?.applicants = []
        state.groups[id]?.reports = []
        state.unread.remove(group.thread)
        onResolved?(group.thread)
        record(standing == .closed ? .closed : .removed, name: group.summary.name)
    }

    private func record(_ kind: ActivityEvent.Kind, name: String) {
        state.events.append(ActivityEvent(kind: kind, name: name, date: .now))
        state.hasNewActivity = true
        save()
        notify(.groupActivity)
    }

    private func receiveAccessRequest(_ tag: Data, from peer: MeshPeer) -> Bool {
        // !!!: Workaround. Each change replaces the key and the tag, so someone may answer an offer that is seconds old.
        // Without the earlier tags, their request would fail for no visible reason.
        let match = announcedTags[tag].flatMap { state.groups[$0] }
            ?? state.groups.values.first { $0.isActive && GroupText.tags(key: $0.key).contains(tag) }
        guard let group = match, isAnnounced(group), !group.state.isBanned(peer.id) else { return false }
        if !group.summary.isPrivate || group.state.isMember(peer.id) {
            noteReader(peer.id, of: group)
            post(.groupState(group.state, key: group.key), to: peer.id)
            return true
        }
        guard allowStranger(peer.id) else { return false }
        if !group.applicants.contains(where: { $0.id == peer.id }) {
            state.groups[group.id]?.applicants.append(GroupApplicant(member: GroupMember(peer.card), date: .now))
            state.hasNewActivity = true
            save()
            notify(.accessRequest)
        }
        return true
    }

    private func receiveReport(_ id: GroupID, reported: ProfileID, reason: ReportReason, id message: MessageID, from peer: MeshPeer) -> Bool {
        guard let group = state.groups[id], isAdmin(group), group.state.admits(peer.id), reported != self.id, reported != peer.id,
              let person = (group.state.members + group.state.admins + group.authors).first(where: { $0.id == reported }),
              allowStranger(peer.id) else { return false }
        guard !group.reports.contains(where: { $0.reported.id == reported && $0.reporter.id == peer.id }) else { return true }
        state.groups[id]?.reports.append(GroupReport(
            id: message, reported: person, reporter: GroupMember(peer.card), reason: reason, date: .now))
        state.hasNewActivity = true
        save()
        notify(.report)
        return true
    }

    // MARK: Group chat

    /// Sends a text to everyone in a group who is reachable now.
    func sendText(_ text: String, ephemeral: Bool, to id: GroupID) {
        guard let group = state.groups[id], group.isActive, !text.isEmpty, text.utf8.count <= TextRules.message else { return }
        let message = Message(
            id: .random(), text: text, sentAt: TextContent(text: text, sentAt: .now, isEphemeral: ephemeral).sentAt,
            isEphemeral: ephemeral, delivery: .sending)
        conversation(group.thread).add(message)
        transmit(message, to: group)
    }

    /// Sends a failed message again, only when the person asks.
    func retry(_ message: Message, to id: GroupID) {
        guard let group = state.groups[id], group.isActive, message.delivery == .failed, !message.isExpired() else { return }
        transmit(message, to: group)
    }

    private func transmit(_ message: Message, to group: OrbitGroup) {
        let content = TextContent(text: message.text, sentAt: message.sentAt, isEphemeral: message.isEphemeral)
        let text = GroupText(id: message.id, author: me, content: content)
        let sealed = try? text.sealed(group: group.state, key: group.key, keys: keys)
        let isSent = sealed.map { mesh.broadcastGroupText($0) } ?? false
        conversation(group.thread).setDelivery(isSent ? .sent : .failed, of: message.id)
    }

    func meshReceivedGroupText(_ payload: Data) {
        let tag = Data(payload.prefix(8))
        guard let group = state.groups.values.first(where: { $0.isActive && GroupText.tags(key: $0.key).contains(tag) }),
              let text = try? GroupText(opening: payload, group: group.state, key: group.key),
              text.author.id != id, !isBlocked(text.author.id), text.content.isCurrent(),
              isNew(text.id), !conversation(group.thread).contains(text.id) else { return }
        conversation(group.thread).add(Message(
            id: text.id, author: text.author, text: text.content.text, sentAt: text.content.sentAt, isEphemeral: text.content.isEphemeral))
        // !!!: Workaround. Build the list before writing to `state`. Reading `state` while one of its elements is being changed
        // is a Swift exclusivity violation and crashes at run time.
        let authors = group.authors.filter { $0.id != text.author.id } + [text.author]
        state.groups[group.id]?.authors = Array(authors.suffix(100))
        if visibleThread != group.thread {
            state.unread.insert(group.thread)
            notify(.groupMessage(thread: group.thread))
        }
        save()
    }
}
