import Foundation

/// Remembers when each sentence began, so "highlight this" marks what the person was reacting to
/// and not whatever is being read by the time the words are recognised.
public struct ReadingTimeline: Sendable {
    private var starts: [(sentence: Int, at: TimeInterval)] = []
    public init() {}

    public mutating func began(sentence: Int, at time: TimeInterval) {
        starts.append((sentence, time))
        if starts.count > 60 { starts.removeFirst(starts.count - 60) }
    }

    /// Call after a jump: "this" must never reach back across it.
    public mutating func reset() { starts.removeAll() }

    /// People finish hearing something before they react. If a new sentence had only just begun,
    /// they mean the one before it.
    public func target(at onset: TimeInterval, reaction: TimeInterval = 1.1) -> Int? {
        guard let i = starts.lastIndex(where: { $0.at <= onset }) else { return starts.first?.sentence }
        if onset - starts[i].at < reaction, i > 0, starts[i - 1].sentence == starts[i].sentence - 1 {
            return starts[i - 1].sentence
        }
        return starts[i].sentence
    }
}
