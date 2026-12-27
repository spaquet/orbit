import Foundation
import Observation

/// Messages of one chat. Read ephemeral messages live only in `visit`, never on disk.
@Observable
final class Conversation: Identifiable {
    let id: UUID
    private var stored: [Message]
    private var visit: [Message] = []
    @ObservationIgnored private let vault: Vault

    /// Loads the stored messages and removes expired ones.
    convenience init(id: UUID, vault: Vault) {
        self.init(id: id, vault: vault, stored: Self.load(id, from: vault))
    }

    /// Takes messages already read with ``load(_:from:)`` and removes expired ones.
    init(id: UUID, vault: Vault, stored messages: [Message]) {
        self.id = id
        self.vault = vault
        stored = messages
        // Sending stopped with the previous session.
        for index in stored.indices where stored[index].delivery == .sending { stored[index].delivery = .failed }
        purge()
    }

    /// Reads and decrypts the stored messages. Safe to call away from the main thread.
    nonisolated static func load(_ id: UUID, from vault: Vault) -> [Message] {
        (try? vault.load([Message].self, from: file(id))) ?? []
    }

    /// Name of the vault file that holds a conversation.
    nonisolated static func file(_ id: UUID) -> String { "thread-\(id.uuidString)" }

    /// Stored messages and those of this visit, oldest first. A message being read stays visible even if it expires meanwhile.
    var messages: [Message] {
        let now = Date.now
        return (stored + visit).filter { !$0.isExpired(now: now) || visit.contains($0) }.sorted { $0.arrivedAt < $1.arrivedAt }
    }

    var hasUnreadEphemeral: Bool { stored.contains(where: \.isEphemeral) }

    /// Whether a message is already here, so a repeated delivery adds nothing.
    func contains(_ id: MessageID) -> Bool {
        stored.contains { $0.id == id } || visit.contains { $0.id == id }
    }

    /// Adds a sent or received message.
    func add(_ message: Message) {
        // The sender's own ephemeral messages never reach storage.
        if message.isEphemeral, message.isMine {
            visit.append(message)
        } else {
            stored.append(message)
            save()
        }
    }

    /// Consumes an ephemeral message on first view and deletes its stored copy.
    func read(_ id: MessageID) {
        guard let index = stored.firstIndex(where: { $0.id == id && $0.isEphemeral }) else { return }
        visit.append(stored.remove(at: index))
        save()
    }

    /// Updates the state shown below one of this profile's own messages.
    func setDelivery(_ delivery: Message.Delivery, of id: MessageID) {
        if let index = visit.firstIndex(where: { $0.id == id }) {
            visit[index].delivery = delivery
        } else if let index = stored.firstIndex(where: { $0.id == id }) {
            stored[index].delivery = delivery
            save()
        }
    }

    /// Clears what was readable only during this visit.
    func endVisit() {
        if !visit.isEmpty { visit = [] }
    }

    /// Deletes messages whose lifetime ended, counted from the time they were sent.
    func purge(now: Date = .now) {
        let current = stored.filter { !$0.isExpired(now: now) }
        guard current.count != stored.count else { return }
        stored = current
        save()
    }

    private func save() {
        if stored.isEmpty {
            vault.remove(Self.file(id))
        } else {
            try? vault.save(stored, as: Self.file(id))
        }
    }
}
