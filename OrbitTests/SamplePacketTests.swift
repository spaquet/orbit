import CryptoKit
import Foundation
import Testing
@testable import Orbit

/// The bytes in SamplePackets.json, which every Orbit app must read the same way.
///
/// - Important: Never regenerate the file to make a failing test pass. A failure means this app no longer understands phones
///   that run an earlier version or another platform. Add samples when the protocol gains something new.
nonisolated struct SamplePackets: Codable, Sendable {
    /// One encoded value. `content` lists what a valid one means, and is absent when it must be rejected.
    struct Sample: Codable, Sendable, CustomTestStringConvertible {
        let name: String
        /// Uppercase hexadecimal, or the scanned text for invitations.
        let data: String
        var content: [String: String]?
        /// False when another encoder may produce different bytes for the same content, such as compressed text.
        var isExact = true

        var testDescription: String { name }
    }

    /// Unix time to assume when checking packets and invitations.
    let now: TimeInterval
    /// Handshake hash that the profile card is signed for.
    let session: String
    let packets: [Sample]
    /// Decrypted content of an encrypted payload.
    let messages: [Sample]
    let notices: [Sample]
    let invitations: [Sample]
    /// Fragments in the order they arrive, and the packet they form.
    let fragments: [String]
    let joined: String

    private final class BundleToken {}

    static let shared: SamplePackets = {
        let url = Bundle(for: BundleToken.self).url(forResource: "SamplePackets", withExtension: "json")
            ?? URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SamplePackets.json")
        return try! JSONDecoder().decode(SamplePackets.self, from: Data(contentsOf: url))
    }()
}

@MainActor
struct SamplePacketTests {
    private nonisolated static let samples = SamplePackets.shared
    private var now: Date { Date(timeIntervalSince1970: Self.samples.now) }

    @Test(arguments: samples.packets) func packet(_ sample: SamplePackets.Sample) throws {
        let data = bytes(sample.data)
        guard let content = sample.content else {
            #expect(throws: (any Error).self) { try Packet(decoding: data, now: now) }
            return
        }
        let packet = try Packet(decoding: data, now: now)
        #expect(packet.sampleContent == content)
        #expect(packet.encoded == data)
    }

    @Test(arguments: samples.messages) func message(_ sample: SamplePackets.Sample) throws {
        let data = bytes(sample.data)
        guard let content = sample.content else {
            #expect(throws: (any Error).self) { try PrivateMessage.decode(data) }
            return
        }
        let (id, message) = try PrivateMessage.decode(data)
        #expect(message.sampleContent.merging(["id": id.bytes.hex]) { $1 } == content)
        if sample.isExact { #expect(message.encoded(id: id) == data) }
        switch message {
        case .profile(let card, let signature): #expect(card.isSigned(signature, session: bytes(Self.samples.session)))
        case .groupState(let state, let key):
            #expect(state.isSigned(by: try #require(state.admins.first)))
            if let key { #expect(state.matches(key: key)) }
        default: break
        }
    }

    @Test(arguments: samples.notices) func notice(_ sample: SamplePackets.Sample) throws {
        let data = bytes(sample.data)
        guard let content = sample.content else {
            #expect(throws: (any Error).self) { try GroupNotice(decoding: data) }
            return
        }
        let notice = try GroupNotice(decoding: data)
        #expect(notice.summary.sampleContent.merging(["tag": notice.tag.hex]) { $1 } == content)
        #expect(notice.encoded == data)
    }

    @Test(arguments: samples.invitations) func invitation(_ sample: SamplePackets.Sample) {
        let invitation = Invitation(code: sample.data).flatMap { $0.isValid(now: now) ? $0 : nil }
        #expect(invitation?.sampleContent == sample.content)
        if let invitation { #expect(invitation.code == sample.data) }
    }

    @Test func fragments() throws {
        var reassembler = Reassembler()
        let joined = try Self.samples.fragments.compactMap {
            reassembler.add(try Packet(decoding: bytes($0), now: now), now: now)
        }
        #expect(joined.map(\.encoded) == [bytes(Self.samples.joined)])
    }
}

// MARK: Content as text

private func seconds(_ date: Date) -> String { String(Int(date.timeIntervalSince1970)) }

extension Packet {
    var sampleContent: [String: String] {
        [
            "type": String(kind.rawValue), "linksRemaining": String(linksRemaining), "id": id.hex, "source": source.bytes.hex,
            "destination": destination.bytes.hex, "created": seconds(created), "payload": payload.hex,
        ]
    }
}

extension Invitation {
    var sampleContent: [String: String] { ["secret": secret.hex, "admin": admin.bytes.hex, "expires": seconds(expires)] }
}

extension GroupSummary {
    var sampleContent: [String: String] {
        ["private": String(isPrivate), "name": name, "image": image?.hex ?? "", "description": about]
    }
}

extension PrivateMessage {
    /// Every field except the message ID.
    var sampleContent: [String: String] {
        switch self {
        case .alive: ["type": "alive"]
        case .profile(let card, let signature):
            [
                "type": "profile", "profile": card.id.bytes.hex, "noiseKey": card.noiseKey.hex, "signingKey": card.signingKey.hex,
                "name": card.name, "bio": card.bio, "allowsMeetingDetails": String(card.allowsMeetingDetails),
                "allowsSaving": String(card.allowsSaving), "photo": card.photo?.hex ?? "", "signature": signature.hex,
            ]
        case .photoRequest(let hash, let index): ["type": "photoRequest", "hash": hash.hex, "index": String(index)]
        case .photoPart(let part):
            ["type": "photoPart", "hash": part.hash.hex, "index": String(part.index), "count": String(part.count), "bytes": part.bytes.hex]
        case .nextRouting(let id): ["type": "nextRouting", "routing": id.bytes.hex]
        case .acknowledgment(let id): ["type": "acknowledgment", "message": id.bytes.hex]
        case .emoji(let emoji): ["type": "emoji", "emoji": emoji]
        case .connectionRequest: ["type": "connectionRequest"]
        case .connectionResponse(let accepted): ["type": "connectionResponse", "accepted": String(accepted)]
        case .connectionEnded: ["type": "connectionEnded"]
        case .saveRequest: ["type": "saveRequest"]
        case .saveResponse(let accepted): ["type": "saveResponse", "accepted": String(accepted)]
        case .text(let text):
            ["type": "text", "text": text.text, "sentAt": seconds(text.sentAt), "ephemeral": String(text.isEphemeral)]
        case .groupSync(let id, let epoch): ["type": "groupSync", "group": id.bytes.hex, "epoch": String(epoch)]
        case .groupState(let state, let key):
            state.summary.sampleContent.merging([
                "type": "groupState", "group": state.id.bytes.hex, "epoch": String(state.epoch), "key": key?.hex ?? "",
                "allowsRequests": String(state.allowsRequests), "closed": String(state.isClosed),
                "admins": state.admins.map(\.id.bytes.hex).joined(separator: ","),
                "members": state.members.map(\.id.bytes.hex).joined(separator: ","),
                "bans": state.bans.map(\.bytes.hex).joined(separator: ","), "keyHash": state.keyHash.hex,
                "parent": state.parent.hex, "signer": state.signer.bytes.hex, "signature": state.signature.hex,
            ]) { $1 }
        case .groupAccessRequest(let tag): ["type": "groupAccessRequest", "tag": tag.hex]
        case .groupDeclined(let name): ["type": "groupDeclined", "name": name]
        case .groupRemoved(let id): ["type": "groupRemoved", "group": id.bytes.hex]
        case .groupLeft(let id): ["type": "groupLeft", "group": id.bytes.hex]
        case .groupReport(let id, let reported, let reason):
            ["type": "groupReport", "group": id.bytes.hex, "reported": reported.bytes.hex, "reason": String(reason.rawValue)]
        case .groupReportResolved(let id, let reported, let reporter):
            ["type": "groupReportResolved", "group": id.bytes.hex, "reported": reported.bytes.hex, "reporter": reporter.bytes.hex]
        case .invitationOpened(let secret): ["type": "invitationOpened", "secret": secret.hex]
        case .invitationDetails(let summary): summary.sampleContent.merging(["type": "invitationDetails"]) { $1 }
        case .invitationAccepted(let secret): ["type": "invitationAccepted", "secret": secret.hex]
        }
    }
}
