import Foundation

/// People, saving, connections and one-to-one chat.
extension Account {
    // MARK: Lists

    /// Directly reachable shared profiles.
    var nearMe: [MeshPeer] { livePeople(within: 1) }
    /// Shared profiles within two links, including Near Me.
    var inProximity: [MeshPeer] { livePeople(within: 2) }

    private func livePeople(within hops: Int) -> [MeshPeer] {
        live.values.filter { $0.hops <= hops && !isBlocked($0.id) }
            .sorted { ($0.hops, $0.card.name, $0.id.short) < ($1.hops, $1.card.name, $1.id.short) }
    }

    /// Alphabetical, so the order never hints at a private meeting time.
    var peopleMet: [Person] {
        state.people.values.filter(\.isSaved).sorted { $0.card.name.localizedStandardCompare($1.card.name) == .orderedAscending }
    }

    /// People with an open or ended connection, most recent message first.
    var chats: [Person] {
        state.people.values.filter { $0.connection != .none }
            .sorted { lastActivity($0.thread) > lastActivity($1.thread) }
    }

    /// Arrival time of a thread's newest message.
    func lastActivity(_ thread: UUID) -> Date {
        conversation(thread).messages.last?.arrivedAt ?? .distantPast
    }

    /// What this profile stores about someone.
    func person(_ id: ProfileID) -> Person? { state.people[id] }

    /// The most current public card known for someone.
    func card(_ id: ProfileID) -> ProfileCard? {
        live[id]?.card ?? state.people[id]?.card ?? state.requests.first { $0.card.id == id }?.card
            ?? state.emoji.first { $0.card.id == id }?.card
    }

    /// Whether this profile blocked someone. Other local profiles are unaffected.
    func isBlocked(_ id: ProfileID) -> Bool { state.blocked.contains { $0.id == id } }

    // MARK: Saving

    /// Saving without approval needs both profiles to allow it.
    func canSaveDirectly(_ id: ProfileID) -> Bool {
        guard let peer = live[id], state.people[id]?.isSaved != true else { return false }
        return peer.card.allowsSaving && profile.card.allowsSaving
    }

    /// Saves someone in reach. Returns `false` when either profile doesn't allow it.
    @discardableResult
    func saveDirectly(_ id: ProfileID) -> Bool {
        guard canSaveDirectly(id), let peer = live[id] else { return false }
        store(peer)
        return true
    }

    private func store(_ peer: MeshPeer) {
        var person = state.people[peer.id] ?? Person(card: peer.card)
        person.card = peer.card
        person.isSaved = true
        if peer.card.allowsMeetingDetails { person.meetings.append(Meeting(date: .now)) }
        state.people[peer.id] = person
        if let photo = peer.card.photo {
            keepImage(photo)
            loadImage(photo, keep: true) { [mesh] in await mesh.fetchPhoto($0, from: peer.id) }
        }
        save()
    }

    /// Updates a saved contact and records a new meeting, at most one per day and only with permission.
    func refreshSaved(_ peer: MeshPeer) {
        guard var person = state.people[peer.id] else { return }
        if person.isSaved {
            let oldPhoto = person.card.photo
            person.card = peer.card
            if peer.hops == 1, peer.card.allowsMeetingDetails,
               !(person.meetings.last.map { Calendar.current.isDateInToday($0.date) } ?? false) {
                person.meetings.append(Meeting(date: .now))
                person.meetings = person.meetings.suffix(50)
            }
            state.people[peer.id] = person
            if oldPhoto != peer.card.photo { dropImage(oldPhoto) }
        } else {
            person.card = peer.card.essentials
            state.people[peer.id] = person
        }
        save()
    }

    /// Sets where a meeting took place. An empty text removes the place.
    func setPlace(_ place: String, meeting: UUID, of id: ProfileID) {
        guard let index = state.people[id]?.meetings.firstIndex(where: { $0.id == meeting }) else { return }
        let place = TextRules.name(place.trimmingCharacters(in: .whitespacesAndNewlines))
        state.people[id]?.meetings[index].place = place.isEmpty ? nil : place
        save()
    }

    /// Asks a connected person to save each other's profiles.
    ///
    /// - Returns: Whether their phone received the request. The answer arrives later.
    func requestSave(_ id: ProfileID) async -> Bool {
        guard state.people[id]?.isConnected == true, live[id] != nil else { return false }
        return await request(.save, .saveRequest, to: id)
    }

    /// Handles a request to save each other's profiles. Returns whether to acknowledge it.
    func receiveSaveRequest(_ id: MessageID, from peer: MeshPeer) -> Bool {
        guard state.people[peer.id]?.isConnected == true else {
            mesh.post(.connectionEnded, to: peer.id)
            return false
        }
        guard allowStranger(peer.id) else { return false }
        addRequest(.save, id, from: peer)
        return true
    }

    /// Handles the answer to this profile's save request. Unexpected answers are ignored.
    func receiveSaveResponse(_ accepted: Bool, from peer: MeshPeer) -> Bool {
        guard outgoing[peer.id] == .save, state.people[peer.id]?.isConnected == true else { return false }
        outgoing[peer.id] = nil
        guard accepted else { return true }
        if state.people[peer.id]?.isSaved != true { store(peer) }
        state.people[peer.id]?.savedEachOther = true
        record(.saved, peer)
        return true
    }

    // MARK: Connections

    /// Asks someone in reach to connect.
    ///
    /// - Returns: Whether their phone received the request. The answer arrives later.
    func requestConnection(_ id: ProfileID) async -> Bool {
        guard live[id] != nil, state.people[id]?.isConnected != true else { return false }
        return await request(.connect, .connectionRequest, to: id)
    }

    private func request(_ kind: IncomingRequest.Kind, _ message: PrivateMessage, to id: ProfileID) async -> Bool {
        outgoing[id] = kind
        let delivered = await mesh.deliver(message, to: id)
        if !delivered, outgoing[id] == kind { outgoing[id] = nil }
        return delivered
    }

    /// Handles a connection request. Returns whether to acknowledge it.
    func receiveConnectionRequest(_ id: MessageID, from peer: MeshPeer) -> Bool {
        if state.people[peer.id]?.isConnected == true || outgoing[peer.id] == .connect {
            // Already agreed, or both people asked at the same time.
            connect(peer)
            reply(.connectionResponse(accepted: true), to: peer.id)
            return true
        }
        guard allowStranger(peer.id) else { return false }
        addRequest(.connect, id, from: peer)
        return true
    }

    /// Handles the answer to this profile's connection request. Unexpected answers never create a connection.
    func receiveConnectionResponse(_ accepted: Bool, from peer: MeshPeer) -> Bool {
        guard outgoing[peer.id] == .connect else { return state.people[peer.id]?.isConnected == true }
        outgoing[peer.id] = nil
        guard accepted else { return true }
        connect(peer)
        record(.connected, peer)
        return true
    }

    /// Makes the chat read-only after the other person ended the connection.
    func receiveConnectionEnded(from peer: MeshPeer) -> Bool {
        if state.people[peer.id]?.isConnected == true { closeConnection(peer.id) }
        return true
    }

    private func record(_ kind: ActivityEvent.Kind, _ peer: MeshPeer) {
        state.events.append(ActivityEvent(kind: kind, name: peer.card.name, profile: peer.id, date: .now))
        state.hasNewActivity = true
        save()
        notify(.interaction)
    }

    /// Erases what Activity shows about someone.
    private func forgetActivity(_ id: ProfileID) {
        state.requests.removeAll { $0.card.id == id }
        state.emoji.removeAll { $0.card.id == id }
        state.events.removeAll { $0.profile == id }
    }

    private func connect(_ peer: MeshPeer) {
        var person = state.people[peer.id] ?? Person(card: peer.card.essentials)
        person.connection = .connected
        state.people[peer.id] = person
        outgoing[peer.id] = nil
        state.requests.removeAll { $0.card.id == peer.id && $0.kind == .connect }
        save()
    }

    /// Accepts or declines a pending request. Accepting needs the other person within reach.
    func answer(_ request: IncomingRequest, accept: Bool) -> Bool {
        let peer = live[request.card.id]
        if accept, peer == nil { return false }
        state.requests.removeAll { $0.id == request.id }
        switch request.kind {
        case .connect:
            if accept, let peer { connect(peer) }
            reply(.connectionResponse(accepted: accept), to: request.card.id)
        case .save:
            guard state.people[request.card.id]?.isConnected == true else { break }
            if accept, let peer {
                if state.people[peer.id]?.isSaved != true { store(peer) }
                state.people[peer.id]?.savedEachOther = true
            }
            reply(.saveResponse(accepted: accept), to: request.card.id)
        }
        save()
        onResolved?(nil)
        return true
    }

    private func reply(_ message: PrivateMessage, to id: ProfileID) {
        Task { _ = await mesh.deliver(message, to: id) }
    }

    private func addRequest(_ kind: IncomingRequest.Kind, _ id: MessageID, from peer: MeshPeer) {
        let isRepeat = state.requests.contains { $0.card.id == peer.id && $0.kind == kind }
        state.requests.removeAll { $0.card.id == peer.id && $0.kind == kind }
        state.requests.append(IncomingRequest(id: id, kind: kind, card: peer.card.essentials, date: .now))
        save()
        if !isRepeat { notify(.interaction) }
    }

    /// Ends chat access and keeps the history as read-only until it expires.
    func endConnection(_ id: ProfileID) {
        guard state.people[id]?.isConnected == true else { return }
        reply(.connectionEnded, to: id)
        closeConnection(id)
    }

    private func closeConnection(_ id: ProfileID) {
        state.people[id]?.connection = .ended
        state.requests.removeAll { $0.card.id == id }
        outgoing[id] = nil
        if let thread = state.people[id]?.thread { state.unread.remove(thread) }
        save()
        // The alerts for unread messages and requests no longer lead anywhere useful.
        onResolved?(state.people[id]?.thread)
        onResolved?(nil)
    }

    /// Erases the local copy of an ended chat.
    func deleteChat(_ id: ProfileID) {
        guard let person = state.people[id], !person.isConnected else { return }
        deleteConversation(person.thread)
        if person.isSaved {
            state.people[id]?.connection = .none
            state.people[id]?.thread = UUID()
        } else {
            state.people[id] = nil
        }
        save()
    }

    /// Erases the saved profile, meetings, connection and chat.
    func removePerson(_ id: ProfileID) {
        guard let person = state.people[id] else { return }
        if person.isConnected { reply(.connectionEnded, to: id) }
        state.people[id] = nil
        deleteConversation(person.thread)
        dropImage(person.card.photo)
        forgetActivity(id)
        outgoing[id] = nil
        save()
        onResolved?(nil)
    }

    // MARK: Blocking

    /// Hides someone silently. They receive no signal.
    func block(_ member: GroupMember) {
        guard !isBlocked(member.id), member.id != id else { return }
        state.blocked.append(BlockedPerson(id: member.id, noiseKey: member.noiseKey, name: member.name))
        if let person = state.people.removeValue(forKey: member.id) {
            deleteConversation(person.thread)
            dropImage(person.card.photo)
        }
        forgetActivity(member.id)
        for group in state.groups.keys { state.groups[group]?.applicants.removeAll { $0.id == member.id } }
        outgoing[member.id] = nil
        mesh.forget(member.id)
        save()
        onResolved?(nil)
    }

    /// Lifts a block. Contact, chat and connection don't come back.
    func unblock(_ id: ProfileID) {
        state.blocked.removeAll { $0.id == id }
        save()
    }

    // MARK: Emoji

    /// Sends one private emoji without creating a chat. Returns whether it was delivered.
    func sendEmoji(_ emoji: String, to id: ProfileID) async -> Bool {
        guard TextRules.isSingleEmoji(emoji), live[id] != nil else { return false }
        return await mesh.deliver(.emoji(emoji), to: id)
    }

    /// Adds a received emoji to Activity. Returns whether to acknowledge it.
    func receiveEmoji(_ emoji: String, id: MessageID, from peer: MeshPeer) -> Bool {
        guard allowStranger(peer.id) else { return false }
        guard isNew(id) else { return true }
        state.emoji.append(EmojiEvent(id: id, card: peer.card.essentials, emoji: emoji, date: .now))
        state.emoji = state.emoji.suffix(50)
        state.hasNewActivity = true
        save()
        notify(.interaction)
        return true
    }

    // MARK: Text

    /// Sends a text to a connected person and shows it at once as being sent.
    func sendText(_ text: String, ephemeral: Bool, to id: ProfileID) {
        guard let person = state.people[id], person.isConnected, !text.isEmpty, text.utf8.count <= TextRules.message else { return }
        let content = TextContent(text: text, sentAt: .now, isEphemeral: ephemeral)
        let message = Message(id: .random(), text: text, sentAt: content.sentAt, isEphemeral: ephemeral, delivery: .sending)
        conversation(person.thread).add(message)
        transmit(message, to: person)
    }

    /// Sends a failed message again, only when the person asks.
    func retry(_ message: Message, to id: ProfileID) {
        guard let person = state.people[id], person.isConnected, message.delivery == .failed, !message.isExpired() else { return }
        conversation(person.thread).setDelivery(.sending, of: message.id)
        transmit(message, to: person)
    }

    private func transmit(_ message: Message, to person: Person) {
        let conversation = conversation(person.thread)
        let content = TextContent(text: message.text, sentAt: message.sentAt, isEphemeral: message.isEphemeral)
        Task {
            let delivered = await mesh.deliver(.text(content), id: message.id, to: person.id)
            conversation.setDelivery(delivered ? .delivered : .failed, of: message.id)
        }
    }

    /// Handles a direct text. Strangers get no chat access. Returns whether to acknowledge it.
    func receiveText(_ content: TextContent, id: MessageID, from peer: MeshPeer) -> Bool {
        // !!!: Workaround. The acceptance can be lost while this first text arrives. A text proves that the other person
        // accepted, so treat it as the answer. Without this, one phone is connected and the other is not.
        if state.people[peer.id]?.isConnected != true, outgoing[peer.id] == .connect { connect(peer) }
        guard let person = state.people[peer.id], person.isConnected else {
            mesh.post(.connectionEnded, to: peer.id)
            return false
        }
        guard content.isCurrent() else { return false }
        guard isNew(id), !conversation(person.thread).contains(id) else { return true }
        conversation(person.thread).add(Message(
            id: id, author: GroupMember(peer.card), text: content.text, sentAt: content.sentAt, isEphemeral: content.isEphemeral))
        if visibleThread != person.thread {
            state.unread.insert(person.thread)
            notify(.message(thread: person.thread))
        }
        save()
        return true
    }

    /// Looks for a connected person beyond two links while their chat is open.
    func lookUp(_ id: ProfileID) {
        guard live[id] == nil || live[id]!.hops > 2, let person = state.people[id], person.isConnected else { return }
        mesh.lookUp(noiseKey: person.card.noiseKey)
    }

    /// Looks for the person of a thread. Does nothing for a group.
    func lookUpThread(_ thread: UUID) {
        if let person = state.people.values.first(where: { $0.thread == thread }) { lookUp(person.id) }
    }

    /// Reports an event that deserves an alert. The model decides whether to show it.
    func notify(_ alert: Alert) {
        onAlert?(alert)
    }
}
