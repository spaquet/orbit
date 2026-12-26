import Foundation

/// Suspends callers until a value for a key arrives or time runs out.
final class Waiters<Key: Hashable, Value: Sendable> {
    private var pending: [Key: [UUID: CheckedContinuation<Value?, Never>]] = [:]

    /// Waits for the next value of a key.
    ///
    /// - Returns: The value, or `nil` when time runs out or every wait is canceled.
    func wait(for key: Key, timeout: Duration) async -> Value? {
        let id = UUID()
        let timer = Task {
            guard (try? await Task.sleep(for: timeout)) != nil else { return }
            finish(key, id, nil)
        }
        defer { timer.cancel() }
        return await withCheckedContinuation { pending[key, default: [:]][id] = $0 }
    }

    /// Resumes everyone waiting for a key. A value nobody waits for is dropped.
    func resolve(_ key: Key, _ value: Value) {
        for waiter in (pending.removeValue(forKey: key) ?? [:]).values { waiter.resume(returning: value) }
    }

    /// Resumes every caller with `nil`. A continuation that is never resumed would leak its task.
    func cancelAll() {
        let all = pending.values.flatMap(\.values)
        pending = [:]
        for waiter in all { waiter.resume(returning: nil) }
    }

    private func finish(_ key: Key, _ id: UUID, _ value: Value?) {
        guard let waiter = pending[key]?.removeValue(forKey: id) else { return }
        if pending[key]?.isEmpty == true { pending[key] = nil }
        waiter.resume(returning: value)
    }
}

/// Limits how often something may happen.
struct RateLimit {
    let burst: Double
    let perSecond: Double
    private var tokens: Double
    private var updated = Date.now

    /// Creates a full bucket.
    ///
    /// - Parameters:
    ///   - burst: How many events may happen at once.
    ///   - perSecond: How many events become available again each second.
    init(burst: Double, perSecond: Double) {
        self.burst = burst
        self.perSecond = perSecond
        tokens = burst
    }

    /// Takes one event from the budget. Returns `false` when it is used up.
    mutating func allow(now: Date = .now) -> Bool {
        tokens = min(burst, tokens + now.timeIntervalSince(updated) * perSecond)
        updated = now
        guard tokens >= 1 else { return false }
        tokens -= 1
        return true
    }
}
