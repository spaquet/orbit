import Foundation

/// Suspends callers until a value for a key arrives or time runs out.
final class Waiters<Key: Hashable, Value: Sendable> {
    private var pending: [Key: [UUID: CheckedContinuation<Value?, Never>]] = [:]

    func wait(for key: Key, timeout: Duration) async -> Value? {
        let id = UUID()
        let timer = Task {
            guard (try? await Task.sleep(for: timeout)) != nil else { return }
            finish(key, id, nil)
        }
        defer { timer.cancel() }
        return await withCheckedContinuation { pending[key, default: [:]][id] = $0 }
    }

    func resolve(_ key: Key, _ value: Value) {
        for waiter in (pending.removeValue(forKey: key) ?? [:]).values { waiter.resume(returning: value) }
    }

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

    init(burst: Double, perSecond: Double) {
        self.burst = burst
        self.perSecond = perSecond
        tokens = burst
    }

    mutating func allow(now: Date = .now) -> Bool {
        tokens = min(burst, tokens + now.timeIntervalSince(updated) * perSecond)
        updated = now
        guard tokens >= 1 else { return false }
        tokens -= 1
        return true
    }
}
