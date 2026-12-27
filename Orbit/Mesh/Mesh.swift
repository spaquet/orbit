import CryptoKit
import Foundation
import Observation

/// An authenticated profile that can be reached now.
struct MeshPeer: Identifiable, Equatable {
    var card: ProfileCard
    var routing: RoutingID
    /// Bluetooth links to reach this person. One is direct.
    var hops: Int

    var id: ProfileID { card.id }
}

/// Decisions and events that belong to the active profile.
protocol MeshDelegate: AnyObject {
    /// The card shared inside sessions.
    var meshCard: ProfileCard { get }
    /// Public keys of connected contacts, for recognizing a lookup from beyond two links.
    var meshLookupKeys: [Data] { get }
    /// Whether the owner of a public key is blocked. Asked before this profile reveals anything.
    func meshIsBlocked(noiseKey: Data) -> Bool
    /// A profile was authenticated, or its card changed.
    func meshPeerAppeared(_ peer: MeshPeer)
    /// No route to a profile is left.
    func meshPeerDisappeared(_ id: ProfileID)
    /// Returns whether the message was valid and should be acknowledged.
    func meshReceived(_ message: PrivateMessage, id: MessageID, from peer: MeshPeer) -> Bool
    /// An encrypted group text passed by. It may belong to a group this profile doesn't know.
    func meshReceivedGroupText(_ payload: Data)
    /// Someone announced a group that can be joined. The notice isn't authenticated.
    func meshReceivedNotice(_ notice: GroupNotice, from source: RoutingID)
    /// An image this profile may give to an authenticated peer.
    func meshPhoto(_ hash: Data, for peer: MeshPeer) -> Data?
    /// An image already announced in a group notice.
    func meshNoticeImage(_ hash: Data) -> Data?
    /// Periodic work while neighbors are connected.
    func meshMaintain()
}

/// Relays live packets and keeps encrypted sessions with nearby profiles.
///
/// Without a profile it only relays: no presence, no handshakes, nothing that identifies the person.
@Observable
final class Mesh {
    private(set) var peers: [ProfileID: MeshPeer] = [:]

    @ObservationIgnored weak var delegate: (any MeshDelegate)?
    @ObservationIgnored private let links: any LinkLayer
    @ObservationIgnored private var keys: ProfileKeys?
    @ObservationIgnored private var isRunning = false

    // Addressing
    @ObservationIgnored private(set) var routing = RoutingID.random()
    @ObservationIgnored private var previousRouting: (id: RoutingID, until: Date)?
    @ObservationIgnored private var routingSince = Date.now
    @ObservationIgnored private var neighbors: [LinkID: Neighbor] = [:]
    @ObservationIgnored private var routes: [RoutingID: [LinkID: Route]] = [:]

    // Relaying
    @ObservationIgnored private var seen: [Data: Date] = [:]
    @ObservationIgnored private var relays: [Data: Set<LinkID>] = [:]
    @ObservationIgnored private var reassembler = Reassembler()

    // Sessions
    @ObservationIgnored private var sessions: [RoutingID: Session] = [:]
    @ObservationIgnored private var handshakes: [RoutingID: Handshake] = [:]
    @ObservationIgnored private var candidates: [RoutingID: Int] = [:]
    @ObservationIgnored private var cooldowns: [RoutingID: Date] = [:]
    @ObservationIgnored private var handled: [Data: (date: Date, accepted: Bool)] = [:]
    @ObservationIgnored private var lookupKeys: [Data: SymmetricKey] = [:]

    @ObservationIgnored private let acknowledgments = Waiters<MessageID, Bool>()
    @ObservationIgnored private let imageParts = Waiters<Data, ImagePart>()
    @ObservationIgnored private let arrivals = Waiters<RoutingID, ProfileID>()
    @ObservationIgnored private var maintenance: Task<Void, Never>?
    @ObservationIgnored private var restart: Task<Void, Never>?

    private static let prologue = Data("orbit-mesh-v1".utf8)
    private static let routeLifetime: TimeInterval = 75
    private static let routingLifetime: TimeInterval = 15 * 60
    private static let sessionLifetime: TimeInterval = 60 * 60
    private static let maxHandshakes = 4
    private static let maxResponses = 8
    private static let crowd = 6

    private struct Neighbor {
        let isOutgoing: Bool
        var limit = RateLimit(burst: 400, perSecond: 120)
    }

    private struct Route {
        var hops: Int
        var updated: Date
    }

    private struct Handshake {
        let id = UUID()
        var noise: NoiseHandshake
        let isInitiator: Bool
    }

    private final class Session {
        var transport: NoiseTransport
        /// Decrypts packets already on their way when a new handshake replaced this session.
        var previous: NoiseTransport?
        let hash: Data
        let remoteStatic: Data
        let created = Date.now
        var card: ProfileCard?
        var requests = RateLimit(burst: 40, perSecond: 1)

        init(_ handshake: NoiseHandshake, remoteStatic: Data, replacing old: Session?) throws {
            transport = try handshake.split()
            hash = handshake.hash
            self.remoteStatic = remoteStatic
            previous = old?.transport
            card = old?.remoteStatic == remoteStatic ? old?.card : nil
        }
    }

    /// Creates an idle mesh. Call ``run(as:delegate:)`` to take part.
    ///
    /// - Parameter links: Bluetooth, or an in-memory replacement in tests.
    init(links: any LinkLayer) {
        self.links = links
        links.onEvent = { [weak self] in self?.handle($0) }
    }

    // MARK: Lifecycle

    var isSharing: Bool { keys != nil }

    /// Starts over with new temporary identifiers. Pass nil to relay without a profile.
    ///
    /// - Parameters:
    ///   - keys: Keys of the shared profile. `nil` hides every profile.
    ///   - delegate: The account of the shared profile. Held weakly.
    func run(as keys: ProfileKeys?, delegate: (any MeshDelegate)?) {
        let wasRunning = isRunning
        stop()
        self.keys = keys
        self.delegate = delegate
        routing = .random()
        routingSince = .now
        isRunning = true
        restart = Task { [links] in
            // !!!: Workaround. iOS doesn't let an app change its Bluetooth address. A random pause makes it harder to
            // connect the old and new appearance by timing. Don't remove it to make switching feel faster.
            if wasRunning { try? await Task.sleep(for: .milliseconds(Int.random(in: 500...2_500))) }
            guard !Task.isCancelled else { return }
            links.start()
        }
    }

    /// Drops every link and forgets all sessions, routes and pending work, so nothing carries over to another profile.
    func stop() {
        isRunning = false
        restart?.cancel()
        maintenance?.cancel()
        maintenance = nil
        links.stop()
        keys = nil
        delegate = nil
        previousRouting = nil
        neighbors = [:]
        routes = [:]
        seen = [:]
        relays = [:]
        reassembler = Reassembler()
        sessions = [:]
        handshakes = [:]
        candidates = [:]
        cooldowns = [:]
        handled = [:]
        lookupKeys = [:]
        peers = [:]
        acknowledgments.cancelAll()
        imageParts.cancelAll()
        arrivals.cancelAll()
    }

    private func handle(_ event: LinkEvent) {
        guard isRunning else { return }
        switch event {
        case .up(let link, let isOutgoing):
            neighbors[link] = Neighbor(isOutgoing: isOutgoing)
            if let packet = presence() {
                remember(packet)
                links.send(packet.encoded, on: link)
            }
            startMaintenance()
        case .down(let link):
            neighbors[link] = nil
            for source in routes.keys { routes[source]?[link] = nil }
            refreshPeers()
            if neighbors.isEmpty {
                maintenance?.cancel()
                maintenance = nil
            }
        case .packet(let data, let link):
            guard neighbors[link]?.limit.allow() == true, let packet = try? Packet(decoding: data) else { return }
            receive(packet, on: link)
        }
    }

    // MARK: Maintenance

    /// Runs only while a neighbor is connected, so an isolated phone has no timer.
    private func startMaintenance() {
        guard maintenance == nil else { return }
        maintenance = Task { [weak self] in
            while !Task.isCancelled {
                guard (try? await Task.sleep(for: .seconds(Double.random(in: 15...30)), tolerance: .seconds(3))) != nil else { return }
                self?.maintain()
            }
        }
    }

    /// Removes expired state, repeats presence and renews old sessions and addresses.
    ///
    /// - Parameter now: The current time. Tests pass a later one.
    func maintain(now: Date = .now) {
        seen = seen.filter { now.timeIntervalSince($0.value) < 300 }
        handled = handled.filter { now.timeIntervalSince($0.value.date) < 600 }
        cooldowns = cooldowns.filter { $0.value > now }
        if let previousRouting, previousRouting.until < now { self.previousRouting = nil }
        refreshPeers(now: now)
        guard isSharing else { return }
        if now.timeIntervalSince(routingSince) > Self.routingLifetime { rotateNow() }
        if let packet = presence() { broadcast(packet) }
        for (source, session) in sessions where now.timeIntervalSince(session.created) > Self.sessionLifetime && routing < source {
            initiate(source)
        }
        delegate?.meshMaintain()
    }

    /// Replaces the temporary address. People in a session learn the next one privately.
    func rotateNow() {
        let next = RoutingID.random()
        for source in sessions.keys { _ = send(.nextRouting(next), id: .random(), to: source) }
        // Packets addressed to the old ID can still be on their way.
        previousRouting = (routing, .now + 120)
        routing = next
        routingSince = .now
    }

    private func presence() -> Packet? {
        guard isSharing else { return nil }
        return Packet(.presence, from: routing, payload: Data([Packet.version]))
    }

    private func isMine(_ id: RoutingID) -> Bool {
        id == routing || id == previousRouting?.id
    }

    // MARK: Receiving

    private func receive(_ packet: Packet, on link: LinkID) {
        guard !isMine(packet.source) else { return }
        // !!!: Workaround. Keep this line before `learnRoute`, which would make the link look known.
        if packet.kind == .presence, packet.hops == 1, routes[packet.source]?[link] == nil { startOver(with: packet.source) }
        // Every copy teaches a route, even one that was already processed.
        learnRoute(to: packet.source, hops: packet.hops, through: link)
        if seen[packet.key] != nil {
            relays[packet.key]?.remove(link)
            return
        }
        remember(packet)
        if packet.kind == .presence, packet.hops == 1 { closeDuplicateLink(to: packet.source, link) }

        if isMine(packet.destination) { return process(packet) }
        relay(packet, from: link)
        if packet.destination == .broadcast { process(packet) }
    }

    private func process(_ packet: Packet) {
        switch packet.kind {
        case .fragment:
            if isSharing, let original = reassembler.add(packet) { process(original) }
        case .presence:
            if packet.payload.contains(Packet.version) { consider(packet.source, hops: packet.hops) }
        case .lookup: answerLookup(packet)
        case .handshake: receiveHandshake(packet)
        case .encrypted: receiveEncrypted(packet)
        case .groupMessage: delegate?.meshReceivedGroupText(packet.payload)
        case .groupNotice:
            if let notice = try? GroupNotice(decoding: packet.payload) { delegate?.meshReceivedNotice(notice, from: packet.source) }
        case .groupImageRequest: serveNoticeImage(packet)
        case .groupImagePart:
            var reader = ByteReader(packet.payload)
            if let part = try? ImagePart(from: &reader) { imageParts.resolve(part.hash + [part.index], part) }
        }
    }

    private func remember(_ packet: Packet) {
        if seen.count >= 1_000 {
            let oldest = seen.sorted { $0.value < $1.value }.prefix(200)
            for entry in oldest { seen[entry.key] = nil }
        }
        seen[packet.key] = .now
    }

    // MARK: Routes and relaying

    private func learnRoute(to source: RoutingID, hops: Int, through link: LinkID) {
        let now = Date.now
        if let known = routes[source]?[link], known.hops < hops, now.timeIntervalSince(known.updated) < 45 { return }
        if routes[source] == nil, routes.count >= 500 { return }
        routes[source, default: [:]][link] = Route(hops: hops, updated: now)
        updateHops(for: source)
    }

    private func bestRoute(to destination: RoutingID) -> (link: LinkID, hops: Int)? {
        let now = Date.now
        return routes[destination]?
            .filter { now.timeIntervalSince($0.value.updated) < Self.routeLifetime }
            .min { $0.value.hops < $1.value.hops }
            .map { ($0.key, $0.value.hops) }
    }

    private func updateHops(for source: RoutingID) {
        guard let id = sessions[source]?.card?.id, peers[id]?.routing == source, let route = bestRoute(to: source),
              peers[id]?.hops != route.hops else { return }
        peers[id]?.hops = route.hops
    }

    private func relay(_ packet: Packet, from link: LinkID) {
        var copy = packet
        let isBroadcast = packet.destination == .broadcast
        if isBroadcast, neighbors.count >= Self.crowd { copy.linksRemaining = min(copy.linksRemaining, 5) }
        copy.linksRemaining -= 1
        guard copy.linksRemaining > 0 else { return }
        if !isBroadcast, let route = bestRoute(to: packet.destination), route.link != link {
            links.send(copy.encoded, on: route.link)
            return
        }
        // Wait briefly. A neighbor that sends the packet meanwhile already has it.
        relays[packet.key] = Set(neighbors.keys).subtracting([link])
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int.random(in: 10...220)))
            guard let self, let targets = relays.removeValue(forKey: packet.key) else { return }
            for target in targets { links.send(copy.encoded, on: target) }
        }
    }

    /// Sends a new packet from this phone. Returns false when there is nobody to carry it.
    @discardableResult
    private func broadcast(_ packet: Packet) -> Bool {
        guard !neighbors.isEmpty, let packets = try? Fragment.split(packet) else { return false }
        let route = packet.destination == .broadcast ? nil : bestRoute(to: packet.destination)
        for packet in packets {
            remember(packet)
            for link in route.map({ [$0.link] }) ?? Array(neighbors.keys) { links.send(packet.encoded, on: link) }
        }
        return true
    }

    /// When two phones connected both ways, both keep the link opened by the lower routing ID.
    private func closeDuplicateLink(to source: RoutingID, _ link: LinkID) {
        let direct = (routes[source] ?? [:]).filter { $0.value.hops == 1 && neighbors[$0.key] != nil }.keys
        guard direct.count > 1, source < routing,
              let outgoing = direct.first(where: { neighbors[$0]?.isOutgoing == true }),
              direct.contains(where: { neighbors[$0]?.isOutgoing == false }) else { return }
        links.close(outgoing)
    }

    private func refreshPeers(now: Date = .now) {
        for (source, known) in routes {
            let fresh = known.filter { now.timeIntervalSince($0.value.updated) < Self.routeLifetime }
            routes[source] = fresh.isEmpty ? nil : fresh
        }
        for peer in peers.values {
            if routes[peer.routing] == nil {
                peers[peer.id] = nil
                delegate?.meshPeerDisappeared(peer.id)
            } else {
                updateHops(for: peer.routing)
            }
        }
        sessions = sessions.filter { routes[$0.key] != nil }
        candidates = candidates.filter { routes[$0.key] != nil }
    }

    // MARK: Handshakes

    private func consider(_ source: RoutingID, hops: Int) {
        guard isSharing, sessions[source] == nil, handshakes[source] == nil,
              (cooldowns[source] ?? .distantPast) <= .now else { return }
        candidates[source] = hops
        if routing < source { return pumpHandshakes() }
        // !!!: Workaround. Both phones hear each other at once. The lower ID goes first to avoid two crossing handshakes.
        // The other steps in after two seconds, because its own presence may have been lost.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.pumpHandshakes(including: source)
        }
    }

    /// Forgets an unfinished handshake when its phone returns on a new direct link.
    ///
    /// - Important: Workaround for a race. The handshake's messages may have been lost with the old link. Without this,
    ///   both phones wait for its timeout and cooldown, and someone who comes back stays invisible for about 40 seconds.
    ///   `returningNeighborRestartsAnInterruptedHandshake` covers it.
    private func startOver(with source: RoutingID) {
        handshakes[source] = nil
        // Longer cooldowns belong to blocked people and stay.
        if let cooldown = cooldowns[source], cooldown.timeIntervalSinceNow <= 30 { cooldowns[source] = nil }
    }

    private func pumpHandshakes(including waiting: RoutingID? = nil) {
        while handshakes.values.count(where: \.isInitiator) < Self.maxHandshakes {
            // Direct neighbors come first in crowded places.
            guard let next = candidates.filter({ routing < $0.key || $0.key == waiting }).min(by: { $0.value < $1.value })?.key else { return }
            candidates[next] = nil
            if sessions[next] == nil, handshakes[next] == nil { initiate(next) }
        }
    }

    private func initiate(_ source: RoutingID) {
        guard let keys, handshakes[source] == nil else { return }
        var noise = NoiseHandshake(isInitiator: true, staticKey: keys.agreement, prologue: Self.prologue)
        guard let message = try? noise.write() else { return }
        track(Handshake(noise: noise, isInitiator: true), with: source)
        broadcast(Packet(.handshake, from: routing, to: source, payload: message))
    }

    private func track(_ handshake: Handshake, with source: RoutingID) {
        handshakes[source] = handshake
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard let self, handshakes[source]?.id == handshake.id else { return }
            handshakes[source] = nil
            cooldowns[source] = .now + 30
            pumpHandshakes()
        }
    }

    private func receiveHandshake(_ packet: Packet) {
        guard let keys, packet.destination != .broadcast else { return }
        let source = packet.source
        switch packet.payload.count {
        case NoiseHandshake.messageLengths.first:
            guard (cooldowns[source] ?? .distantPast) <= .now else { return }
            if let own = handshakes[source], own.isInitiator, routing < source { return }
            guard handshakes[source] != nil || handshakes.values.count(where: { !$0.isInitiator }) < Self.maxResponses else { return }
            var noise = NoiseHandshake(isInitiator: false, staticKey: keys.agreement, prologue: Self.prologue)
            guard (try? noise.read(packet.payload)) != nil, let reply = try? noise.write() else { return }
            candidates[source] = nil
            track(Handshake(noise: noise, isInitiator: false), with: source)
            broadcast(Packet(.handshake, from: routing, to: source, payload: reply))
        case NoiseHandshake.messageLengths.second:
            guard var handshake = handshakes[source], handshake.isInitiator,
                  (try? handshake.noise.read(packet.payload)) != nil, !rejectIfBlocked(handshake, source),
                  let reply = try? handshake.noise.write() else { return }
            broadcast(Packet(.handshake, from: routing, to: source, payload: reply))
            complete(handshake, with: source)
        case NoiseHandshake.messageLengths.third:
            guard var handshake = handshakes[source], !handshake.isInitiator,
                  (try? handshake.noise.read(packet.payload)) != nil, !rejectIfBlocked(handshake, source) else { return }
            complete(handshake, with: source)
        default: break
        }
    }

    /// Stops silently before sharing this profile's card with a blocked person.
    private func rejectIfBlocked(_ handshake: Handshake, _ source: RoutingID) -> Bool {
        guard let key = handshake.noise.remoteStatic, delegate?.meshIsBlocked(noiseKey: key) == true else { return false }
        handshakes[source] = nil
        cooldowns[source] = .now + 600
        pumpHandshakes()
        return true
    }

    private func complete(_ handshake: Handshake, with source: RoutingID) {
        handshakes[source] = nil
        defer { pumpHandshakes() }
        guard let remote = handshake.noise.remoteStatic else { return }
        // !!!: Security check. Anyone can write someone else's address in a packet header. Without this, a stranger could finish a
        // handshake under a contact's address and receive the messages meant for that contact.
        if let current = sessions[source], current.card != nil, current.remoteStatic != remote { return }
        guard let session = try? Session(handshake.noise, remoteStatic: remote, replacing: sessions[source]) else { return }
        sessions[source] = session
        sendCard(to: source)
        guard session.card == nil else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, sessions[source] === session, session.card == nil else { return }
            sessions[source] = nil
            cooldowns[source] = .now + 15
        }
    }

    private func sendCard(to source: RoutingID) {
        guard let keys, let session = sessions[source], let card = delegate?.meshCard,
              let signature = try? card.signature(session: session.hash, key: keys.signing) else { return }
        _ = send(.profile(card, signature: signature), id: .random(), to: source)
    }

    /// Shares an edited card with everyone already in a session.
    func cardChanged() {
        for source in sessions.keys { sendCard(to: source) }
    }

    /// Ends the session with someone who was just blocked and refuses new ones from the same address for a while.
    func forget(_ id: ProfileID) {
        guard let peer = peers.removeValue(forKey: id) else { return }
        sessions[peer.routing] = nil
        cooldowns[peer.routing] = .now + 600
    }

    // MARK: Private messages

    private func send(_ message: PrivateMessage, id: MessageID, to source: RoutingID) -> Bool {
        guard let session = sessions[source], let sealed = try? session.transport.seal(message.encoded(id: id)) else { return false }
        var payload = ByteWriter()
        payload.put(sealed.counter)
        payload.putRaw(sealed.ciphertext)
        return broadcast(Packet(.encrypted, from: routing, to: source, payload: payload.data))
    }

    /// Sends to an authenticated profile.
    ///
    /// - Important: Security check. The session must belong to this profile. An address alone proves nothing.
    private func send(_ message: PrivateMessage, id: MessageID, to recipient: ProfileID) -> Bool {
        guard let peer = peers[recipient], sessions[peer.routing]?.card?.id == recipient else { return false }
        return send(message, id: id, to: peer.routing)
    }

    /// Sends once without waiting.
    @discardableResult
    func post(_ message: PrivateMessage, to id: ProfileID) -> Bool {
        send(message, id: .random(), to: id)
    }

    /// Sends with bounded retries. True only after the recipient's authenticated acknowledgment.
    ///
    /// - Parameters:
    ///   - message: The content to encrypt for the recipient.
    ///   - id: Stays the same for every attempt, so the recipient handles the message once.
    ///   - recipient: Someone reachable now. Nothing is kept for later.
    func deliver(_ message: PrivateMessage, id: MessageID = .random(), to recipient: ProfileID) async -> Bool {
        for timeout in [4, 6, 10] {
            guard send(message, id: id, to: recipient) else { return false }
            if await acknowledgments.wait(for: id, timeout: .seconds(timeout)) == true { return true }
        }
        return false
    }

    private func receiveEncrypted(_ packet: Packet) {
        guard let session = sessions[packet.source] else { return }
        var reader = ByteReader(packet.payload)
        guard let counter = try? reader.int(UInt64.self) else { return }
        let ciphertext = reader.rest()
        let plaintext: Data
        if let opened = try? session.transport.open(ciphertext, counter: counter) {
            plaintext = opened
            session.previous = nil
        } else if let opened = try? session.previous?.open(ciphertext, counter: counter) {
            plaintext = opened
        } else {
            return
        }
        guard let (id, message) = try? PrivateMessage.decode(plaintext) else { return }

        if case .profile(let card, let signature) = message {
            return accept(card, signature: signature, session: session, from: packet.source)
        }
        guard let card = session.card, let peer = peers[card.id] else { return }
        switch message {
        case .alive: break
        case .acknowledgment(let id): acknowledgments.resolve(id, true)
        case .nextRouting(let next): follow(peer, to: next)
        case .photoPart(let part): imageParts.resolve(part.hash + [part.index], part)
        case .photoRequest(let hash, let index):
            guard session.requests.allow(), let image = delegate?.meshPhoto(hash, for: peer),
                  let part = ImagePart(of: image, hash: hash, index: index) else { return }
            _ = send(.photoPart(part), id: .random(), to: packet.source)
        default:
            // A retry of something already handled only needs its acknowledgment again.
            let key = card.id.bytes + id.bytes
            if handled[key] == nil {
                handled[key] = (.now, delegate?.meshReceived(message, id: id, from: peer) ?? false)
            }
            if handled[key]?.accepted == true { _ = send(.acknowledgment(id), id: .random(), to: packet.source) }
        }
    }

    private func accept(_ card: ProfileCard, signature: Data, session: Session, from source: RoutingID) {
        guard card.noiseKey == session.remoteStatic, card.isSigned(signature, session: session.hash),
              card.id != delegate?.meshCard.id, delegate?.meshIsBlocked(noiseKey: card.noiseKey) == false else { return }
        session.card = card
        if let old = peers[card.id], old.routing != source { sessions[old.routing] = nil }
        let peer = MeshPeer(card: card, routing: source, hops: bestRoute(to: source)?.hops ?? 1)
        peers[card.id] = peer
        delegate?.meshPeerAppeared(peer)
        arrivals.resolve(source, card.id)
    }

    private func follow(_ peer: MeshPeer, to next: RoutingID) {
        guard sessions[next] == nil, next != .broadcast, !isMine(next) else { return }
        sessions[next] = sessions[peer.routing]
        routes[next] = routes[peer.routing]
        peers[peer.id]?.routing = next
    }

    // MARK: Lookups

    /// Looks for a connected contact beyond the reach of presence.
    func lookUp(noiseKey: Data) {
        guard let tag = lookupTag(from: keys?.noiseKey, to: noiseKey, contact: noiseKey, source: routing, date: .now) else { return }
        broadcast(Packet(.lookup, from: routing, payload: tag))
    }

    private func answerLookup(_ packet: Packet) {
        guard let keys, let delegate, packet.payload.count == 8 else { return }
        if let id = sessions[packet.source]?.card?.id, peers[id] != nil {
            post(.alive, to: id)
            return
        }
        guard handshakes[packet.source] == nil, (cooldowns[packet.source] ?? .distantPast) <= .now else { return }
        for contact in delegate.meshLookupKeys {
            for shift in [0.0, -3_600, 3_600] where lookupTag(
                from: contact, to: keys.noiseKey, contact: contact, source: packet.source, date: .now + shift) == packet.payload {
                return initiate(packet.source)
            }
        }
    }

    /// Only the two connected profiles can compute this value.
    private func lookupTag(from sender: Data?, to recipient: Data, contact: Data, source: RoutingID, date: Date) -> Data? {
        guard let keys, let sender else { return nil }
        if lookupKeys[contact] == nil {
            guard let publicKey = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: contact),
                  let secret = try? keys.agreement.sharedSecretFromKeyAgreement(with: publicKey) else { return nil }
            lookupKeys[contact] = secret.hkdfDerivedSymmetricKey(
                using: SHA256.self, salt: Data(), sharedInfo: Data("orbit-lookup-v1".utf8), outputByteCount: 32)
        }
        guard let key = lookupKeys[contact] else { return nil }
        var writer = ByteWriter()
        writer.put(UInt32(date.timeIntervalSince1970 / 3_600))
        writer.putRaw(sender)
        writer.putRaw(recipient)
        writer.putRaw(source.bytes)
        return Data(HMAC<SHA256>.authenticationCode(for: writer.data, using: key).prefix(8))
    }

    // MARK: Groups

    /// Floods an encrypted group text.
    ///
    /// - Returns: Whether at least one neighbor could carry it. This doesn't confirm that a member received it.
    @discardableResult
    func broadcastGroupText(_ payload: Data) -> Bool {
        guard isSharing else { return false }
        return broadcast(Packet(.groupMessage, from: routing, payload: payload))
    }

    /// Announces a group that can be joined to everyone within reach.
    func broadcast(_ notice: GroupNotice) {
        guard isSharing else { return }
        broadcast(Packet(.groupNotice, from: routing, payload: notice.encoded))
    }

    /// Opens a session with a temporary address from a notice or invitation.
    ///
    /// - Returns: The authenticated profile, or `nil` when it can't be reached within 12 seconds.
    func connect(to source: RoutingID) async -> MeshPeer? {
        guard isSharing else { return nil }
        if let id = sessions[source]?.card?.id, let peer = peers[id] { return peer }
        cooldowns[source] = nil
        initiate(source)
        guard let id = await arrivals.wait(for: source, timeout: .seconds(12)) else { return nil }
        return peers[id]
    }

    private func serveNoticeImage(_ packet: Packet) {
        guard packet.destination != .broadcast, packet.payload.count == 33, allowImageRequest(from: packet.source) else { return }
        let hash = Data(packet.payload.prefix(32))
        guard let image = delegate?.meshNoticeImage(hash), let part = ImagePart(of: image, hash: hash, index: packet.payload[32]) else { return }
        var writer = ByteWriter()
        part.encode(to: &writer)
        broadcast(Packet(.groupImagePart, from: routing, to: packet.source, payload: writer.data))
    }

    @ObservationIgnored private var imageRequests: [RoutingID: RateLimit] = [:]

    private func allowImageRequest(from source: RoutingID) -> Bool {
        if imageRequests.count > 100 { imageRequests = [:] }
        return imageRequests[source, default: RateLimit(burst: 18, perSecond: 0.3)].allow()
    }

    // MARK: Images

    /// Requests a profile or group image through an encrypted session.
    ///
    /// - Returns: The image, only if its hash and format are valid.
    func fetchPhoto(_ hash: Data, from id: ProfileID) async -> Data? {
        await fetch(hash) { index in
            send(.photoRequest(hash: hash, index: index), id: .random(), to: id)
        }
    }

    /// Requests the public image of an announced group, without revealing this profile.
    ///
    /// - Returns: The image, only if its hash and format are valid.
    func fetchNoticeImage(_ hash: Data, from source: RoutingID) async -> Data? {
        await fetch(hash) { index in
            broadcast(Packet(.groupImageRequest, from: routing, to: source, payload: hash + [index]))
        }
    }

    private func fetch(_ hash: Data, request: (UInt8) -> Bool) async -> Data? {
        var data = Data()
        var index: UInt8 = 0
        while true {
            var part: ImagePart?
            for _ in 0..<3 where part == nil {
                guard request(index) else { return nil }
                part = await imageParts.wait(for: hash + [index], timeout: .seconds(8))
            }
            guard let part else { return nil }
            data += part.bytes
            index += 1
            if index >= part.count || data.count > StandardImage.maxBytes { break }
        }
        return StandardImage.isValid(data, hash: hash) ? data : nil
    }
}
