import Foundation

/// Fixed-size rolling window of mic levels feeding the listening waveform.
/// Newest sample last; the window is always exactly `capacity` long so the bar
/// count never changes while recording.
struct LevelHistory: Equatable {
    let capacity: Int
    private(set) var samples: [Float]

    init(capacity: Int = 24) {
        self.capacity = capacity
        self.samples = Array(repeating: 0, count: capacity)
    }

    /// Appends a linear 0…1 level, dropping the oldest. Out-of-range values are
    /// clamped and NaN is treated as silence.
    mutating func append(_ level: Float) {
        let clamped = level.isNaN ? 0 : min(max(level, 0), 1)
        samples.removeFirst()
        samples.append(clamped)
    }

    mutating func reset() {
        samples = Array(repeating: 0, count: capacity)
    }
}
