import Foundation

/// Formats the recording pill timer (`0:05` or `0:32 / 0:45`), clamping the
/// elapsed time to the configured limit so the pill never counts past it.
public enum RecordingPillClock {
    public static func timeString(from interval: TimeInterval) -> String {
        guard interval.isFinite else { return "0:00" }
        let total = max(0, Int(interval))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    public static func display(elapsed: TimeInterval, limit: TimeInterval?) -> String {
        let clampedElapsed = limit.map { min(max(0, elapsed), $0) } ?? elapsed
        let current = timeString(from: clampedElapsed)
        guard let limit else { return current }
        return "\(current) / \(timeString(from: limit))"
    }
}
