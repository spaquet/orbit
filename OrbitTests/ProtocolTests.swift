import CryptoKit
import Foundation
import Testing
@testable import Orbit

/// Reads hexadecimal digits from a published vector or a sample.
func bytes(_ hex: String) -> Data {
    var data = Data()
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        data.append(UInt8(hex[index..<next], radix: 16)!)
        index = next
    }
    return data
}

@MainActor
struct NoiseTests {
    /// Published cacophony vector for Noise_XX_25519_ChaChaPoly_SHA256.
    @Test func matchesPublishedVector() throws {
        let prologue = bytes("4a6f686e2047616c74")
        var alice = NoiseHandshake(
            isInitiator: true,
            staticKey: try .init(rawRepresentation: bytes("e61ef9919cde45dd5f82166404bd08e38bceb5dfdfded0a34c8df7ed542214d1")),
            prologue: prologue,
            ephemeral: try .init(rawRepresentation: bytes("893e28b9dc6ca8d611ab664754b8ceb7bac5117349a4439a6b0569da977c464a")))
        var bob = NoiseHandshake(
            isInitiator: false,
            staticKey: try .init(rawRepresentation: bytes("4a3acbfdb163dec651dfa3194dece676d437029c62a408b4c5ea9114246e4893")),
            prologue: prologue,
            ephemeral: try .init(rawRepresentation: bytes("bbdb4cdbd309f1a1f2e1456967fe288cadd6f712d65dc7b7793d5e63da6b375b")))

        let first = try alice.write(bytes("4c756477696720766f6e204d69736573"))
        #expect(first == bytes("ca35def5ae56cec33dc2036731ab14896bc4c75dbb07a61f879f8e3afa4c79444c756477696720766f6e204d69736573"))
        _ = try bob.read(first)
        let second = try bob.write(bytes("4d757272617920526f746862617264"))
        #expect(second == bytes("95ebc60d2b1fa672c1f46a8aa265ef51bfe38e7ccb39ec5be34069f14480884381cbad1f276e038c48378ffce2b65285e08d6b68aaa3629a5a8639392490e5b9bd5269c2f1e4f488ed8831161f19b7815528f8982ffe09be9b5c412f8a0db50f8814c7194e83f23dbd8d162c9326ad"))
        _ = try alice.read(second)
        let third = try alice.write(bytes("462e20412e20486179656b"))
        #expect(third == bytes("c7195ffacac1307ff99046f219750fc47693e23c3cb08b89c2af808b444850a80ae475b9df0f169ae80a89be0865b57f58c9fea0d4ec82a286427402f113e4b6ae769a1d95941d49b25030"))
        _ = try bob.read(third)
        #expect(alice.hash == bytes("c8e5f64e846193be2a834104c2a009868d6c9f3bd3c186299888b488b2f1f58e"))

        var sender = try alice.split()
        var receiver = try bob.split()
        // The vector's fourth message comes from the responder.
        #expect(try receiver.seal(bytes("4361726c204d656e676572")).ciphertext == bytes("96763ed773f8e47bb3712f0e29b3060ffc956ffc146cee53d5e1df"))
        #expect(try sender.seal(bytes("4a65616e2d426170746973746520536179")).ciphertext == bytes("3e40f15f6f3a46ae446b253bf8b1d9ffb6ed9b174d272328ff91a7e2e5c79c07f5"))
    }

    @Test func rejectsReplaysAndAcceptsReordering() throws {
        let key = SymmetricKey(size: .bits256)
        var sender = NoiseTransport(sendKey: key, receiveKey: key)
        var receiver = NoiseTransport(sendKey: key, receiveKey: key)
        let sealed = try (0..<1_100).map { try sender.seal(Data([UInt8($0 % 256)])) }
        #expect(try receiver.open(sealed[5].ciphertext, counter: 5) == Data([5]))
        #expect(try receiver.open(sealed[2].ciphertext, counter: 2) == Data([2]))
        #expect(throws: (any Error).self) { try receiver.open(sealed[5].ciphertext, counter: 5) }
        _ = try receiver.open(sealed[1_099].ciphertext, counter: 1_099)
        #expect(throws: (any Error).self) { try receiver.open(sealed[3].ciphertext, counter: 3) }
        #expect(throws: (any Error).self) { try receiver.open(sealed[1_000].ciphertext, counter: 1_001) }
    }
}

@MainActor
struct PacketTests {
    private let source = RoutingID.random()

    @Test func roundTripsAndKeepsHeaderSize() throws {
        let packet = Packet(.handshake, from: source, to: .random(), payload: .random(96))
        #expect(packet.encoded.count == 34 + 96)
        #expect(try Packet(decoding: packet.encoded) == packet)
    }

    @Test func rejectsMalformedPackets() {
        let good = Packet(.encrypted, from: source, to: .random(), payload: .random(20)).encoded
        func changed(_ offset: Int, _ value: UInt8) -> Data {
            var data = good
            data[offset] = value
            return data
        }
        for bad in [Data(), good.dropLast(), good + [0], changed(0, 2), changed(1, 0x7F), changed(2, 0), changed(2, 8), changed(3, 1), changed(28, 0)] {
            #expect(throws: (any Error).self) { try Packet(decoding: Data(bad)) }
        }
        #expect(throws: (any Error).self) {
            try Packet(decoding: Packet(.presence, from: source, payload: Data([1]), now: .now - 121).encoded)
        }
    }

    @Test func fragmentsAndRejoinsOutOfOrder() throws {
        let packet = Packet(.encrypted, from: source, to: .random(), payload: .random(4_500))
        let fragments = try Fragment.split(packet)
        #expect(fragments.count == 10)
        #expect(fragments.allSatisfy { $0.encoded.count <= Packet.sizeLimit })
        var reassembler = Reassembler()
        let joined = fragments.shuffled().compactMap { reassembler.add($0) }
        #expect(joined == [packet])
        #expect(throws: (any Error).self) { try Fragment.split(Packet(.encrypted, from: source, payload: .random(15_000))) }
    }

    @Test(arguments: [20, 23, 185, 512, 600]) func linkSegmentsRejoin(limit: Int) {
        let packet = Data.random(512)
        let segments = LinkSegmenter.split(packet, limit: limit)
        #expect(segments.allSatisfy { $0.count <= limit })
        var joiner = LinkSegmenter()
        #expect(segments.compactMap { joiner.join($0) } == [packet])
        // A missing segment drops the packet and the next one still works.
        if segments.count > 2 {
            for (index, segment) in segments.enumerated() where index != 1 { #expect(joiner.join(segment) == nil) }
        }
        #expect(segments.compactMap { joiner.join($0) } == [packet])
    }
}

@MainActor
struct ContentTests {
    private func roundTrip(_ message: PrivateMessage) throws -> PrivateMessage {
        try PrivateMessage.decode(message.encoded(id: .random())).message
    }

    @Test func textsSurviveInEveryScript() throws {
        for text in ["Hi", "Été à la plage", "שלום עולם", "こんにちは 👩‍🚀", String(repeating: "Same words again. ", count: 220)] {
            let message = PrivateMessage.text(TextContent(text: text, sentAt: .now, isEphemeral: true))
            #expect(try roundTrip(message) == message)
        }
    }

    @Test func longTextCompressesAndHostileTextIsRejected() throws {
        let long = PrivateMessage.text(TextContent(text: String(repeating: "a", count: 4_096), sentAt: .now, isEphemeral: false))
        #expect(long.encoded(id: .random()).count <= 454)
        let bomb = try (Data(repeating: 97, count: 200_000) as NSData).compressed(using: .zlib) as Data
        var content = ByteWriter()
        content.put(UInt8(2))
        content.putDate(.now)
        content.putField(bomb)
        #expect(throws: (any Error).self) {
            var reader = ByteReader(content.data)
            _ = try TextContent(from: &reader)
        }
    }

    @Test func paddingHidesShortLengths() {
        func size(_ text: String) -> Int {
            PrivateMessage.text(TextContent(text: text, sentAt: .now, isEphemeral: false)).encoded(id: .random()).count
        }
        #expect(size("a") == size("a longer sentence"))
    }

    @Test func emojiMustStandAlone() {
        for emoji in ["👋🏽", "👩‍🚀", "❤️", "😊", "🇫🇷", "1️⃣"] { #expect(TextRules.isSingleEmoji(emoji)) }
        for other in ["", "a", "1", "👋👋", "👋 hi", "#"] { #expect(!TextRules.isSingleEmoji(other)) }
    }

    @Test func limitsCountBytesWithoutSplittingCharacters() {
        #expect(TextRules.limited("ab👋", to: 5) == "ab")
        #expect(TextRules.limited("ab👋", to: 6) == "ab👋")
        #expect(TextRules.name("Ma\u{202E}ya\n") == "Maya")
    }

    @Test func bioKeepsFormatting() {
        let runs = [
            BioMarkup.Run(text: "Hi ", bold: true), .init(text: "there", bold: true, italic: true),
            .init(text: " 2*3 \\ done ", italic: true), .init(text: "☕️"),
        ]
        #expect(BioMarkup.runs(BioMarkup.markup(runs)) == runs)
        #expect(BioMarkup.plain("**a***b*") == "ab")
    }

    @Test func cardsAreBoundToTheirSessionAndKeys() throws {
        let keys = ProfileKeys()
        var card = ProfileCard(noiseKey: keys.noiseKey, signingKey: keys.signingKey, name: "Maya")
        card.bio = "**Hello**"
        card.photo = .random(32)
        let session = Data.random(32)
        let signature = try card.signature(session: session, key: keys.signing)
        #expect(card.isSigned(signature, session: session))
        #expect(!card.isSigned(signature, session: .random(32)))
        let message = PrivateMessage.profile(card, signature: signature)
        #expect(try roundTrip(message) == message)
        #expect(try ProfileKeys(serialized: keys.serialized).noiseKey == keys.noiseKey)
    }
}

@MainActor
struct GroupProtocolTests {
    private let keys = ProfileKeys()
    private var admin: GroupMember { GroupMember(noiseKey: keys.noiseKey, signingKey: keys.signingKey, name: "Alex") }

    private func state(isPrivate: Bool = true) -> GroupState {
        GroupState(id: .random(), summary: GroupSummary(isPrivate: isPrivate, name: "Photo Walks", image: nil), allowsRequests: isPrivate, creator: admin)
    }

    @Test func largestStateFitsInOneMessage() throws {
        var state = state()
        let filler = (0..<64).map { _ in
            GroupMember(noiseKey: .random(32), signingKey: .random(32), name: String(repeating: "n", count: 40))
        }
        state.members = filler
        state.admins = Array(filler.prefix(GroupState.maxAdmins))
        state.bans = (0..<GroupState.maxBans).map { _ in .random() }
        try state.sign(key: .random(32), by: keys)
        let message = PrivateMessage.groupState(state, key: .random(32))
        let encoded = message.encoded(id: .random())
        #expect(encoded.count + 24 + Packet.headerSize <= Fragment.maxPacket)
        #expect(try PrivateMessage.decode(encoded).message == message)
    }

    @Test func onlyListedAdminsAuthorizeChanges() throws {
        var first = state()
        let key = Data.random(32)
        try first.sign(key: key, by: keys)
        #expect(first.matches(key: key))
        var next = first
        next.epoch += 1
        try next.sign(key: .random(32), by: keys)
        #expect(first.authorizes(next))
        next.summary.name = "Changed after signing"
        #expect(!first.authorizes(next))
        try next.sign(key: .random(32), by: ProfileKeys())
        #expect(!first.authorizes(next))
    }

    @Test func textRequiresMembershipAndCurrentKey() throws {
        var state = state()
        let key = Data.random(32)
        try state.sign(key: key, by: keys)
        let text = GroupText(id: .random(), author: admin, content: TextContent(text: "Hello", sentAt: .now, isEphemeral: false))
        let sealed = try text.sealed(group: state, key: key, keys: keys)
        #expect(try GroupText(opening: sealed, group: state, key: key) == text)
        #expect(GroupText.tags(key: key).contains(Data(sealed.prefix(8))))
        #expect(throws: (any Error).self) { try GroupText(opening: sealed, group: state, key: .random(32)) }
        // Another member cannot write in Alex's name.
        let forged = try text.sealed(group: state, key: key, keys: ProfileKeys())
        #expect(throws: (any Error).self) { try GroupText(opening: forged, group: state, key: key) }
        state.bans = [admin.id]
        #expect(throws: (any Error).self) { try GroupText(opening: sealed, group: state, key: key) }
    }

    @Test func invitationsExpire() {
        let invitation = Invitation(admin: .random())
        #expect(Invitation(code: invitation.code) == invitation)
        #expect(invitation.isValid())
        #expect(!invitation.isValid(now: .now + 121))
        #expect(Invitation(code: "https://example.com") == nil)
    }
}

struct WebLinkTests {
    private func links(_ text: String) -> [String] {
        let result = WebLinks.attributed(text)
        #expect(String(result.characters) == text)
        return result.runs.compactMap { $0.link?.absoluteString }
    }

    @Test func webAddressesBecomeLinks() {
        #expect(links("See https://example.com/a?b=1, or HTTP://Example.org.") == ["https://example.com/a?b=1", "HTTP://Example.org"])
        #expect(links("(https://example.com/x) and https://example.com/a_(b)") == ["https://example.com/x", "https://example.com/a_(b)"])
        #expect(links("👋 https://example.com\nbye") == ["https://example.com"])
    }

    @Test func unsafeOrOtherAddressesStayText() {
        for text in ["javascript:alert(1)", "ftp://example.com", "example.com", "https://", "https://user:pass@example.com",
                     "https://a@example.com", "https://example.com\\@evil.com", "https://exa\u{202E}mple.com", "xhttps://example.com",
                     "[name](javascript:x)", "<a href=x>https</a>"] {
            #expect(links(text).isEmpty, "\(text)")
        }
    }
}
