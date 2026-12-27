import CryptoKit
import Foundation
import Testing
@testable import Orbit

/// Connects phones in memory, in place of Bluetooth.
@MainActor
private final class Air {
    final class Port: LinkLayer {
        var onEvent: ((LinkEvent) -> Void)?
        var ends: [LinkID: (Port, LinkID)] = [:]
        var isUp = false
        var sent: [Data] = []
        /// Loses everything it sends, like a phone moving out of range.
        var isSilent = false

        func start() { isUp = true }
        func stop() {
            isUp = false
            for id in ends.keys { close(id) }
        }
        func send(_ packet: Data, on link: LinkID) {
            guard !isSilent, let (other, id) = ends[link] else { return }
            sent.append(packet)
            Task { other.onEvent?(.packet(packet, id)) }
        }
        func close(_ link: LinkID) {
            guard let (other, id) = ends.removeValue(forKey: link) else { return }
            other.ends[id] = nil
            onEvent?(.down(link))
            other.onEvent?(.down(id))
        }
    }

    static func link(_ a: Phone, _ b: Phone) { link(a.port, b.port) }

    static func link(_ a: Port, _ b: Port) {
        let (first, second) = (LinkID(), LinkID())
        a.ends[first] = (b, second)
        b.ends[second] = (a, first)
        a.onEvent?(.up(first, isOutgoing: true))
        b.onEvent?(.up(second, isOutgoing: false))
    }
}

@MainActor
private final class Phone {
    let port = Air.Port()
    let mesh: Mesh
    let account: Account
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var alerts: [Alert] = []
    /// Conversations whose alert was withdrawn, or nil for Activity.
    var resolved: [UUID?] = []

    init(_ name: String, shares: Bool = true, saving: Bool = true) throws {
        let keys = ProfileKeys()
        var card = ProfileCard(noiseKey: keys.noiseKey, signingKey: keys.signingKey, name: name)
        card.allowsSaving = saving
        mesh = Mesh(links: port)
        account = try Account(
            profile: LocalProfile(id: UUID(), card: card), keys: keys,
            vault: try Vault(directory: directory, key: keys.storage), mesh: mesh)
        account.onAlert = { [weak self] in self?.alerts.append($0) }
        account.onResolved = { [weak self] in self?.resolved.append($0) }
        mesh.run(as: shares ? keys : nil, delegate: shares ? account : nil)
    }

    var id: ProfileID { account.id }

    func texts(from other: Phone) -> [String] {
        account.person(other.id).map { account.conversation($0.thread).messages.map(\.text) } ?? []
    }

    /// Loads the same files again, as after a restart.
    func reopened() throws -> Account {
        try Account(profile: account.profile, keys: account.keys, vault: account.vault, mesh: Mesh(links: Air.Port()))
    }
}

@MainActor
private func eventually(_ seconds: Double = 8, _ condition: () -> Bool) async -> Bool {
    let deadline = Date.now + seconds
    while Date.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

@MainActor
private func meet(_ a: Phone, _ b: Phone) async -> Bool {
    await eventually { a.account.live[b.id] != nil && b.account.live[a.id] != nil }
}

@MainActor
private func connect(_ a: Phone, _ b: Phone) async -> Bool {
    guard await a.account.requestConnection(b.id), let request = b.account.state.requests.first(where: { $0.card.id == a.id }),
          b.account.answer(request, accept: true) else { return false }
    return await eventually { a.account.person(b.id)?.isConnected == true }
}

@MainActor
struct MeshTests {
    @Test func neighborsAuthenticateAndLeave() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(maya.account.nearMe.map(\.card.name) == ["Theo"])
        maya.port.close(try #require(maya.port.ends.keys.first))
        #expect(maya.account.live.isEmpty && theo.account.live.isEmpty)
    }

    @Test func returningNeighborRestartsAnInterruptedHandshake() async throws {
        let phones = try [Phone("Maya"), Phone("Theo")].sorted { $0.mesh.routing < $1.mesh.routing }
        Air.link(phones[0], phones[1])
        // The first phone starts a handshake whose answer is lost.
        phones[1].port.isSilent = true
        try await Task.sleep(for: .milliseconds(50))
        #expect(phones[0].account.live.isEmpty)
        phones[0].port.close(try #require(phones[0].port.ends.keys.first))
        phones[1].port.isSilent = false
        Air.link(phones[0], phones[1])
        #expect(await eventually(1.5) { phones[0].account.live.count == 1 && phones[1].account.live.count == 1 })
    }

    @Test func hiddenRelayForwardsWithoutAppearing() async throws {
        let (maya, relay, theo) = (try Phone("Maya"), try Phone("Relay", shares: false), try Phone("Theo"))
        Air.link(maya, relay)
        Air.link(relay, theo)
        // The first presence went out before both links existed.
        maya.mesh.maintain()
        theo.mesh.maintain()
        #expect(await meet(maya, theo))
        #expect(maya.account.nearMe.isEmpty)
        #expect(maya.account.inProximity.map(\.card.name) == ["Theo"])
        #expect(await connect(maya, theo))
        maya.account.sendText("Through the relay", ephemeral: false, to: theo.id)
        #expect(await eventually { theo.texts(from: maya) == ["Through the relay"] })
        #expect(relay.mesh.peers.isEmpty)
        #expect(!relay.port.sent.contains { $0.range(of: Data("Through the relay".utf8)) != nil || $0.range(of: Data("Maya".utf8)) != nil })
        #expect(relay.alerts.isEmpty)
    }

    @Test func alternateRoutesDeliverOnce() async throws {
        let phones = try ["Maya", "One", "Two", "Theo"].map { try Phone($0) }
        for (a, b) in [(0, 1), (0, 2), (1, 3), (2, 3), (1, 2)] { Air.link(phones[a], phones[b]) }
        phones.forEach { $0.mesh.maintain() }
        #expect(await meet(phones[0], phones[3]))
        #expect(await connect(phones[0], phones[3]))
        let long = String(repeating: "0123456789 été 👩‍🚀 ", count: 120)
        phones[0].account.sendText(long, ephemeral: false, to: phones[3].id)
        #expect(await eventually { phones[3].texts(from: phones[0]) == [long] })
        try await Task.sleep(for: .milliseconds(400))
        #expect(phones[3].texts(from: phones[0]).count == 1)
    }

    @Test func lookupFindsContactBeyondTwoLinks() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        maya.port.close(try #require(maya.port.ends.keys.first))
        let relays = try (0..<3).map { _ in try Phone("Relay", shares: false) }
        let chain = [maya] + relays + [theo]
        for (a, b) in zip(chain, chain.dropFirst()) { Air.link(a, b) }
        maya.mesh.maintain()
        maya.account.lookUp(theo.id)
        #expect(await meet(maya, theo))
        #expect(maya.account.live[theo.id]?.hops == 4)
        #expect(maya.account.inProximity.isEmpty)
    }

    @Test(arguments: [7, 8]) func chatReachesSevenLinksAtMost(links: Int) async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        maya.port.close(try #require(maya.port.ends.keys.first))
        let chain = [maya] + (try (1..<links).map { _ in try Phone("Relay", shares: false) }) + [theo]
        for (a, b) in zip(chain, chain.dropFirst()) { Air.link(a, b) }
        maya.account.lookUp(theo.id)
        // Seven relay delays take at most 1.6 seconds.
        #expect(await eventually(links == 7 ? 8 : 2.5) { maya.account.live[theo.id] != nil } == (links == 7))
        guard links == 7 else { return }
        maya.account.sendText("Far away", ephemeral: false, to: theo.id)
        #expect(await eventually { theo.texts(from: maya) == ["Far away"] })
    }

    @Test func routingRotationKeepsTheSession() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        let before = maya.mesh.routing
        // Only the rotation clock moves. Routes stay fresh because they use the real time.
        maya.mesh.rotateNow()
        #expect(maya.mesh.routing != before)
        #expect(await eventually { theo.account.live[maya.id]?.routing == maya.mesh.routing })
        theo.account.sendText("Still here", ephemeral: false, to: maya.id)
        #expect(await eventually { maya.texts(from: theo) == ["Still here"] })
    }

    @Test func strangersCannotTakeOverAnAddress() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        // Eve completes a valid handshake with her own key, but writes Theo's address in the header.
        let eve = Air.Port()
        Air.link(eve, maya.port)
        let link = try #require(eve.ends.keys.first)
        func say(_ payload: Data) {
            eve.send(Packet(.handshake, from: theo.mesh.routing, to: maya.mesh.routing, payload: payload).encoded, on: link)
        }
        var noise = NoiseHandshake(isInitiator: true, staticKey: ProfileKeys().agreement, prologue: Data("orbit-mesh-v1".utf8))
        let before = maya.port.sent.count
        say(try noise.write())
        var answer: Packet?
        #expect(await eventually {
            answer = maya.port.sent.dropFirst(before).compactMap { try? Packet(decoding: $0) }.first { $0.kind == .handshake }
            return answer != nil
        })
        _ = try noise.read(try #require(answer).payload)
        say(try noise.write())
        try await Task.sleep(for: .milliseconds(100))
        eve.close(link)
        maya.account.sendText("Only for Theo", ephemeral: false, to: theo.id)
        #expect(await eventually(3) { theo.texts(from: maya) == ["Only for Theo"] })
    }
}

@MainActor
struct PeopleTests {
    @Test func strangersCannotSendMessages() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        maya.mesh.post(.text(TextContent(text: "Hi", sentAt: .now, isEphemeral: false)), to: theo.id)
        #expect(await maya.account.sendEmoji("👋🏽", to: theo.id))
        #expect(theo.account.state.emoji.map(\.emoji) == ["👋🏽"])
        #expect(theo.account.state.people.isEmpty && theo.account.chats.isEmpty && maya.account.chats.isEmpty)
        #expect(theo.alerts.count == 1)
        #expect(!(await maya.account.sendEmoji("👋👋", to: theo.id)))
    }

    @Test func connectingNeverSaves() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        #expect(maya.account.peopleMet.isEmpty && theo.account.peopleMet.isEmpty)
        #expect(maya.account.chats.count == 1 && theo.account.chats.count == 1)
        #expect(maya.account.state.events.map(\.kind) == [.connected] && theo.account.state.events.isEmpty)
        maya.account.endConnection(theo.id)
        #expect(await eventually { theo.account.person(maya.id)?.connection == .ended })
        theo.account.sendText("Anyone?", ephemeral: false, to: maya.id)
        #expect(theo.texts(from: maya).isEmpty)
    }

    @Test func endingAConnectionWithdrawsItsAlerts() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        maya.account.sendText("See you soon", ephemeral: false, to: theo.id)
        let thread = try #require(theo.account.person(maya.id)?.thread)
        #expect(await eventually { theo.account.state.unread == [thread] })
        theo.resolved = []
        maya.account.endConnection(theo.id)
        #expect(await eventually { theo.resolved.contains(thread) })
        #expect(theo.account.state.unread.isEmpty)
        #expect(theo.texts(from: maya) == ["See you soon"])
    }

    @Test func viewOnlyNeedsMutualApproval() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo", saving: false))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(!maya.account.saveDirectly(theo.id) && !theo.account.saveDirectly(maya.id))
        #expect(await connect(maya, theo))
        #expect(await maya.account.requestSave(theo.id))
        let request = try #require(theo.account.state.requests.first)
        #expect(request.kind == .save)
        #expect(theo.account.answer(request, accept: true))
        #expect(await eventually { maya.account.peopleMet.count == 1 && theo.account.peopleMet.count == 1 })
        #expect(theo.account.profile.card.allowsSaving == false)
    }

    @Test func meetingDetailsFollowPermission() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        theo.account.profile.card.allowsMeetingDetails = false
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(maya.account.saveDirectly(theo.id) && theo.account.saveDirectly(maya.id))
        #expect(maya.account.person(theo.id)?.meetings.isEmpty == true)
        #expect(theo.account.person(maya.id)?.meetings.count == 1)
        #expect(try maya.reopened().person(theo.id)?.isSaved == true)
    }

    @Test func blockedPeopleSeeAndSendNothing() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        maya.account.block(GroupMember(theo.account.profile.card))
        #expect(maya.account.live.isEmpty)
        #expect(!maya.account.meshReceived(.emoji("👋"), id: .random(), from: MeshPeer(card: theo.account.profile.card, routing: .random(), hops: 1)))
        #expect(maya.alerts.isEmpty)
    }

    @Test func photosTransferAndVerify() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        // The smallest header that passes the format check, padded to several parts.
        var photo = Data([0xFF, 0xD8, 0xFF, 0xC0, 0, 17, 8, 1, 0x60, 1, 0x60, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1, 0xFF, 0xDA, 0, 2])
        photo += Data.random(9_000)
        maya.account.profile.card.photo = try maya.account.storeImage(photo)
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await eventually { theo.account.image(StandardImage.hash(photo)) == photo })
        #expect(theo.account.saveDirectly(maya.id))
        #expect(try theo.reopened().image(StandardImage.hash(photo)) == photo)
    }
}

@MainActor
struct RetentionTests {
    @Test func ephemeralMessagesAreReadOnce() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        maya.account.sendText("Only once", ephemeral: true, to: theo.id)
        #expect(await eventually { theo.texts(from: maya) == ["Only once"] })
        #expect(await eventually { maya.account.conversation(maya.account.person(theo.id)!.thread).messages.first?.delivery == .delivered })
        #expect(try maya.reopened().chats.first.map { try maya.reopened().conversation($0.thread).messages.isEmpty } == true)

        let thread = try #require(theo.account.person(maya.id)?.thread)
        let message = try #require(theo.account.conversation(thread).messages.first)
        // Delivered but unread content is still stored.
        #expect(try theo.reopened().conversation(thread).messages.count == 1)
        theo.account.conversation(thread).read(message.id)
        #expect(theo.account.conversation(thread).messages.count == 1)
        #expect(try theo.reopened().conversation(thread).messages.isEmpty)
        theo.account.endVisits()
        #expect(theo.account.conversation(thread).messages.isEmpty)

        // A replayed copy stays consumed, also after a restart.
        let content = TextContent(text: "Only once", sentAt: message.sentAt, isEphemeral: true)
        let peer = try #require(theo.account.live[maya.id])
        #expect(theo.account.receiveText(content, id: message.id, from: peer))
        #expect(theo.account.conversation(thread).messages.isEmpty)
        let restarted = try theo.reopened()
        #expect(restarted.receiveText(content, id: message.id, from: peer))
        #expect(restarted.conversation(thread).messages.isEmpty)
    }

    @Test func backgroundLoadingKeepsNewAndDeletedMessagesRight() async throws {
        let (maya, theo, kai) = (try Phone("Maya"), try Phone("Theo"), try Phone("Kai"))
        for other in [theo, kai] {
            Air.link(maya, other)
            #expect(await meet(maya, other))
            #expect(await connect(maya, other))
            maya.account.sendText("Before", ephemeral: false, to: other.id)
            #expect(await eventually { maya.account.conversation(maya.account.person(other.id)!.thread).messages.first?.delivery == .delivered })
        }
        let kept = try #require(maya.account.person(theo.id)?.thread)
        let deleted = try #require(maya.account.person(kai.id)?.thread)
        maya.account.state.unread = [deleted]

        // Both happen before the background had a chance to run.
        let restarted = try maya.reopened()
        restarted.conversation(kept).add(Message(id: .random(), text: "After", sentAt: .now, isEphemeral: false))
        restarted.removePerson(kai.id)
        try await Task.sleep(for: .milliseconds(300))

        #expect(restarted.conversation(kept).messages.map(\.text) == ["Before", "After"])
        #expect(Conversation.load(kept, from: maya.account.vault).map(\.text) == ["Before", "After"])
        #expect(Conversation.load(deleted, from: maya.account.vault).isEmpty)
        #expect(!restarted.state.unread.contains(deleted))
    }

    @Test func expiredMessagesDisappearAfterLaunch() async throws {
        let (maya, theo) = (try Phone("Maya"), try Phone("Theo"))
        Air.link(maya, theo)
        #expect(await meet(maya, theo))
        #expect(await connect(maya, theo))
        let thread = try #require(maya.account.person(theo.id)?.thread)
        let old = Message(id: .random(), author: theo.account.me, text: "Old", sentAt: .now - 91 * 86_400, isEphemeral: false)
        try maya.account.vault.save([old], as: Conversation.file(thread))
        maya.account.state.unread = [thread]
        maya.account.save()
        // Nobody opens the chat. The background load alone must erase the file and the unread mark.
        let restarted = try maya.reopened()
        #expect(await eventually { restarted.state.unread.isEmpty })
        #expect(Conversation.load(thread, from: maya.account.vault).isEmpty)
    }

    @Test func historyExpiresFromSendTime() throws {
        let vault = try Vault(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), key: ProfileKeys().storage)
        let conversation = Conversation(id: UUID(), vault: vault)
        let author = GroupMember(noiseKey: .random(32), signingKey: .random(32), name: "Maya")
        func add(_ text: String, age: TimeInterval, ephemeral: Bool) {
            conversation.add(Message(id: .random(), author: author, text: text, sentAt: .now - age, isEphemeral: ephemeral))
        }
        add("old", age: 90 * 86_400 + 1, ephemeral: false)
        add("kept", age: 90 * 86_400 - 60, ephemeral: false)
        add("unread too long", age: 86_401, ephemeral: true)
        #expect(conversation.messages.map(\.text) == ["kept"])
        conversation.purge()
        #expect(Conversation(id: conversation.id, vault: vault).messages.map(\.text) == ["kept"])
    }

    @Test func olderStateKeepsItsContent() throws {
        struct Older: Codable { var blocked: [BlockedPerson] }
        let vault = try Vault(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), key: ProfileKeys().storage)
        let person = BlockedPerson(id: .random(), noiseKey: .random(32), name: "Kai")
        try vault.save(Older(blocked: [person]), as: "state")
        let state = try #require(try vault.load(AccountState.self, from: "state"))
        #expect(state.blocked == [person] && state.people.isEmpty)
    }

    @Test func unreadableStateIsNeverReplaced() throws {
        let maya = try Phone("Maya")
        maya.account.save()
        let file = maya.directory.appending(path: "state")
        var damaged = try Data(contentsOf: file)
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: file)
        #expect(throws: (any Error).self) { try maya.reopened() }
        #expect(try Data(contentsOf: file) == damaged)
    }

    @Test func storedFilesAreEncrypted() throws {
        let keys = ProfileKeys()
        let vault = try Vault(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), key: keys.storage)
        try vault.save(["secret words"], as: "note")
        #expect(try Data(contentsOf: vault.directory.appending(path: "note")).range(of: Data("secret words".utf8)) == nil)
        #expect(try vault.load([String].self, from: "note") == ["secret words"])
        let other = try Vault(directory: vault.directory, key: ProfileKeys().storage)
        #expect(throws: (any Error).self) { try other.load([String].self, from: "note") }
    }
}

@MainActor
struct GroupTests {
    private func summary(_ isPrivate: Bool) -> GroupSummary {
        GroupSummary(isPrivate: isPrivate, name: "Photo Walks", image: nil, about: isPrivate ? "" : "Weekly walk")
    }

    private func messages(_ phone: Phone, _ group: GroupID) -> [String] {
        phone.account.state.groups[group].map { phone.account.conversation($0.thread).messages.map(\.text) } ?? []
    }

    @Test func publicGroupsAdmitAnyoneNotBanned() async throws {
        let (alex, theo) = (try Phone("Alex"), try Phone("Theo"))
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        let id = try alex.account.createGroup(summary(false), allowsRequests: false, image: nil)
        #expect(await eventually { theo.account.joinableGroups.count == 1 })
        let offer = try #require(theo.account.joinableGroups.first)
        #expect(offer.summary.about == "Weekly walk")
        #expect(await theo.account.join(offer) == .joined)
        #expect(theo.account.state.groups[id]?.state.members.isEmpty == true)
        theo.account.sendText("Hello all", ephemeral: false, to: id)
        #expect(await eventually { self.messages(alex, id) == ["Hello all"] })
        #expect(!theo.account.change(id, .edit(summary(false))))

        alex.account.ban(GroupMember(theo.account.profile.card), in: id)
        #expect(await eventually { theo.account.state.groups[id]?.standing == .removed })
        theo.account.discard(id)
        alex.account.announceGroups(force: true)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty })
        let again = try #require(theo.account.joinableGroups.first)
        #expect(!theo.account.state.groups.keys.contains(id))
        #expect(alex.account.receiveGroupMessage(.groupAccessRequest(tag: again.tag), id: .random(), from: try #require(alex.account.live[theo.id])) == false)
    }

    @Test func privateRequestsNeedApproval() async throws {
        let (alex, theo, zoe) = (try Phone("Alex"), try Phone("Theo"), try Phone("Zoe"))
        Air.link(alex, theo)
        Air.link(alex, zoe)
        Air.link(theo, zoe)
        #expect(await meet(alex, theo))
        #expect(await meet(alex, zoe))
        #expect(await meet(theo, zoe))
        let id = try alex.account.createGroup(summary(true), allowsRequests: true, image: nil)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty && !zoe.account.joinableGroups.isEmpty })
        #expect(await theo.account.join(try #require(theo.account.joinableGroups.first)) == .requested)
        #expect(theo.account.groups.isEmpty)
        let applicant = try #require(alex.account.state.groups[id]?.applicants.first)
        alex.account.answer(applicant, in: id, approve: true)
        #expect(await eventually { theo.account.state.groups[id]?.isActive == true })
        alex.account.sendText("Members only", ephemeral: false, to: id)
        #expect(await eventually { self.messages(theo, id) == ["Members only"] })
        #expect(zoe.account.groups.isEmpty)

        // A removed member cannot read later messages.
        alex.account.change(id, .remove(theo.id))
        #expect(await eventually { theo.account.state.groups[id]?.standing == .removed })
        alex.account.sendText("After removal", ephemeral: false, to: id)
        try await Task.sleep(for: .milliseconds(200))
        #expect(messages(theo, id) == ["Members only"])
    }

    @Test func invitationsWorkOnceAndOnlyDirectly() async throws {
        let (alex, theo, zoe) = (try Phone("Alex"), try Phone("Theo"), try Phone("Zoe"))
        Air.link(alex, theo)
        Air.link(theo, zoe)
        alex.mesh.maintain()
        zoe.mesh.maintain()
        #expect(await meet(alex, theo))
        #expect(await meet(alex, zoe))
        let id = try alex.account.createGroup(summary(true), allowsRequests: false, image: nil)
        let invitation = try #require(alex.account.makeInvitation(for: id))
        #expect(await zoe.account.open(invitation) == nil)
        let scanned = try #require(Invitation(code: invitation.code))
        // The bare secret, or a proof meant for someone else, opens nothing.
        theo.mesh.post(.invitationAccepted(proof: scanned.secret), to: alex.id)
        theo.mesh.post(.invitationAccepted(proof: scanned.proof(admin: alex.account.me.noiseKey, guest: zoe.account.me.noiseKey)), to: alex.id)
        let review = try #require(await theo.account.open(scanned))
        #expect(alex.account.state.groups[id]?.state.isMember(theo.id) == false)
        #expect(review.summary.name == "Photo Walks")
        #expect(await theo.account.accept(invitation, from: review.admin.id) == .joined)
        #expect(alex.account.state.groups[id]?.state.isMember(theo.id) == true)
        #expect(alex.account.invitation == nil)
        #expect(theo.account.joinableGroups.isEmpty && zoe.account.joinableGroups.isEmpty)
    }

    @Test func simultaneousAdminChangesConverge() async throws {
        let (alex, theo) = (try Phone("Alex"), try Phone("Theo"))
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        let id = try alex.account.createGroup(summary(true), allowsRequests: true, image: nil)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty })
        #expect(await theo.account.join(try #require(theo.account.joinableGroups.first)) == .requested)
        alex.account.answer(try #require(alex.account.state.groups[id]?.applicants.first), in: id, approve: true)
        #expect(await eventually { theo.account.state.groups[id] != nil })
        alex.account.change(id, .promote(theo.account.me))
        #expect(await eventually { theo.account.state.groups[id]?.state.isAdmin(theo.id) == true })

        let (kai, eli) = (ProfileID.random(), ProfileID.random())
        #expect(alex.account.change(id, .ban(kai)))
        #expect(theo.account.change(id, .ban(eli)))
        #expect(await eventually {
            let states = [alex, theo].map { $0.account.state.groups[id]?.state }
            return states[0] == states[1] && Set(states[0]?.bans ?? []) == [kai, eli]
        })
        #expect(alex.account.state.groups[id]?.key == theo.account.state.groups[id]?.key)

        // The last admin leaves only after a successor confirms.
        alex.account.change(id, .edit(GroupSummary(isPrivate: true, name: "Night Walks", image: nil)))
        #expect(await alex.account.handOver(id, to: theo.account.me))
        #expect(alex.account.groups.isEmpty)
        #expect(await eventually { theo.account.state.groups[id]?.state.members.map(\.id) == [theo.id] })
        #expect(theo.account.state.groups[id]?.summary.name == "Night Walks")
        #expect(theo.account.isLastAdmin(try #require(theo.account.state.groups[id])))
    }

    @Test func membersCatchUpThroughAdminChanges() async throws {
        let (alex, theo, zoe) = (try Phone("Alex"), try Phone("Theo"), try Phone("Zoe"))
        Air.link(alex, theo)
        Air.link(alex, zoe)
        #expect(await meet(alex, theo))
        #expect(await meet(alex, zoe))
        let id = try alex.account.createGroup(summary(true), allowsRequests: true, image: nil)
        for phone in [theo, zoe] {
            alex.account.announceGroups(force: true)
            #expect(await eventually { !phone.account.joinableGroups.isEmpty })
            #expect(await phone.account.join(try #require(phone.account.joinableGroups.first)) == .requested)
            alex.account.answer(try #require(alex.account.state.groups[id]?.applicants.first), in: id, approve: true)
            #expect(await eventually { phone.account.state.groups[id] != nil })
        }
        #expect(await eventually { theo.account.state.groups[id]?.state.members.count == 3 })
        // Zoe goes away while Theo becomes admin and Alex leaves.
        zoe.port.close(try #require(zoe.port.ends.keys.first))
        alex.account.change(id, .promote(theo.account.me))
        #expect(await alex.account.handOver(id, to: theo.account.me))
        #expect(await eventually { theo.account.state.groups[id]?.state.admins.map(\.id) == [theo.id] })
        Air.link(theo, zoe)
        #expect(await meet(theo, zoe))
        #expect(await eventually { zoe.account.state.groups[id]?.state == theo.account.state.groups[id]?.state })
    }

    @Test func deletedProfilesLeaveTheMemberList() async throws {
        let (alex, theo) = (try Phone("Alex"), try Phone("Theo"))
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        let id = try alex.account.createGroup(summary(true), allowsRequests: true, image: nil)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty })
        #expect(await theo.account.join(try #require(theo.account.joinableGroups.first)) == .requested)
        alex.account.answer(try #require(alex.account.state.groups[id]?.applicants.first), in: id, approve: true)
        #expect(await eventually { theo.account.state.groups[id] != nil })
        theo.account.leaveAllGroups()
        #expect(await eventually { alex.account.state.groups[id]?.state.members.map(\.id) == [alex.id] })
        // The only admin keeps the group until it is handed over or deleted.
        alex.account.leaveAllGroups()
        #expect(alex.account.state.groups[id] != nil)
    }

    @Test func reportsReachOnlyOtherAdmins() async throws {
        let (alex, theo) = (try Phone("Alex"), try Phone("Theo"))
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        let id = try alex.account.createGroup(summary(false), allowsRequests: false, image: nil)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty })
        #expect(await theo.account.join(try #require(theo.account.joinableGroups.first)) == .joined)
        #expect(!(await theo.account.report(alex.account.me, reason: .spam, in: id)))
        let zoe = GroupMember(noiseKey: .random(32), signingKey: .random(32), name: "Zoe")
        alex.account.state.groups[id]?.authors.append(zoe)
        #expect(await theo.account.report(zoe, reason: .harassment, in: id))
        let report = try #require(alex.account.state.groups[id]?.reports.first)
        #expect(report.reported == zoe && report.reporter.id == theo.id)
        alex.account.ban(zoe, in: id)
        #expect(alex.account.state.groups[id]?.reports.isEmpty == true)
        #expect(alex.account.state.groups[id]?.state.isBanned(zoe.id) == true)
    }

    @Test func silentReadersLearnOfChanges() async throws {
        let (alex, theo, zoe) = (try Phone("Alex"), try Phone("Theo"), try Phone("Zoe"))
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        let id = try alex.account.createGroup(summary(false), allowsRequests: false, image: nil)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty })
        #expect(await theo.account.join(try #require(theo.account.joinableGroups.first)) == .joined)
        // Zoe gets the group from Theo. Alex, the admin, blocked Zoe, so only Theo can pass changes on.
        alex.account.block(zoe.account.me)
        alex.port.close(try #require(alex.port.ends.keys.first))
        Air.link(theo, zoe)
        #expect(await meet(theo, zoe))
        theo.account.announceGroups(force: true)
        #expect(await eventually { !zoe.account.joinableGroups.isEmpty })
        #expect(await zoe.account.join(try #require(zoe.account.joinableGroups.first)) == .joined)
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        #expect(try alex.account.edit(id, name: "Sunset Walks", about: "", image: nil))
        #expect(await eventually { theo.account.state.groups[id]?.summary.name == "Sunset Walks" })
        #expect(await eventually { zoe.account.state.groups[id]?.summary.name == "Sunset Walks" })
    }

    @Test func membersPassAClosingOn() async throws {
        let (alex, theo, zoe) = (try Phone("Alex"), try Phone("Theo"), try Phone("Zoe"))
        Air.link(alex, theo)
        Air.link(alex, zoe)
        #expect(await meet(alex, theo))
        #expect(await meet(alex, zoe))
        let id = try alex.account.createGroup(summary(true), allowsRequests: false, image: nil)
        for phone in [theo, zoe] {
            let invitation = try #require(alex.account.makeInvitation(for: id))
            #expect(await phone.account.accept(invitation, from: alex.id) == .joined)
        }
        #expect(await eventually { theo.account.state.groups[id]?.state.members.count == 3 })
        // Zoe is away when Alex deletes the group, and later meets only Theo.
        zoe.port.close(try #require(zoe.port.ends.keys.first))
        alex.account.deleteGroup(id)
        #expect(await eventually { theo.account.state.groups[id]?.standing == .closed })
        #expect(zoe.account.state.groups[id]?.isActive == true)
        Air.link(theo, zoe)
        #expect(await eventually { zoe.account.state.groups[id]?.standing == .closed })
    }

    @Test func losingAccessWithdrawsUnreadMessages() async throws {
        let (alex, theo) = (try Phone("Alex"), try Phone("Theo"))
        Air.link(alex, theo)
        #expect(await meet(alex, theo))
        let id = try alex.account.createGroup(summary(false), allowsRequests: false, image: nil)
        #expect(await eventually { !theo.account.joinableGroups.isEmpty })
        #expect(await theo.account.join(try #require(theo.account.joinableGroups.first)) == .joined)
        alex.account.sendText("Welcome", ephemeral: false, to: id)
        let thread = try #require(theo.account.state.groups[id]?.thread)
        #expect(await eventually { theo.account.state.unread == [thread] })
        alex.account.deleteGroup(id)
        #expect(await eventually { theo.account.state.groups[id]?.standing == .closed })
        #expect(theo.account.state.unread.isEmpty && theo.resolved.contains(thread))
    }
}
