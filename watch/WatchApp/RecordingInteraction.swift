import Combine
import Foundation

/// Display only. ActiveClimbDraft remains the single source of elapsed time.
enum TrainingClock {
    static func activityDay(_ date: Date, zone: TimeZone = .current) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var day = calendar.dateComponents([.era, .year, .month, .day], from: date)
        day.calendar = calendar
        return day
    }

    static func restTitle(_ seconds: Int) -> String {
        guard seconds > 0 else { return "休息" }
        if seconds < 60 { return "\(seconds)秒" }
        if seconds.isMultiple(of: 60) { return "\(seconds / 60)分钟" }
        return "\(seconds / 60)分\(seconds % 60)秒"
    }

    static func interval(_ seconds: Int) -> String {
        seconds >= 3600 ? text(TimeInterval(seconds)) : String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private static let pairs = (0..<100).map { $0 < 10 ? "0\($0)" : String($0) }

    static func text(_ elapsed: TimeInterval, dim: Bool = false) -> String {
        let seconds = Int(elapsed)
        let minutes = pairs[seconds / 60 % 60]
        let remainder = pairs[seconds % 60]
        if !dim && seconds < 3600 {
            // Truncate at the centisecond boundary. Never round 59:59.999 into an hour.
            return "\(minutes):\(remainder).\(pairs[Int(elapsed * 100) % 100])"
        }
        let hours = seconds / 3600
        let prefix = "\(hours < 100 ? pairs[hours] : String(hours)):\(minutes)"
        return dim ? prefix : "\(prefix):\(remainder)"
    }
}

/// One contact owns either a tap, a timed hold, or a drag. Only a fresh touch
/// can arm a new timer, even if the finger moves back to its starting point.
@MainActor
final class RecordingHold: ObservableObject {
    enum Phase { case idle, waiting, fired, cancelled }
    @Published private(set) var phase = Phase.idle
    private(set) var timer: Task<Void, Never>?
    private var started = ContinuousClock.now
    private var duration = Duration.zero

    func progress(closingAt: Duration? = nil, at now: ContinuousClock.Instant = .now) -> CGFloat {
        if phase == .fired { return 1 }
        guard phase == .waiting, duration > .zero else { return 0 }
        return Self.fraction(elapsed: started.duration(to: now), duration: closingAt ?? duration)
    }

    static func fraction(elapsed: Duration, duration: Duration) -> CGFloat {
        min(1, elapsed / duration)
    }

    func track(_ movement: CGSize, delay: Duration, at now: ContinuousClock.Instant = .now, perform: @escaping () -> Void) {
        if RecordingSwipe.moved(movement) {
            cancel()
            return
        }
        guard phase == .idle else { return }
        started = now
        duration = delay
        let deadline = started.advanced(by: delay)
        phase = .waiting
        timer = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            guard let self, !Task.isCancelled, self.phase == .waiting else { return }
            self.phase = .fired
            self.timer = nil
            perform()
        }
    }

    func release(_ movement: CGSize) -> Bool {
        defer { reset() }
        return phase == .waiting && !RecordingSwipe.moved(movement)
    }

    func cancel() {
        timer?.cancel()
        timer = nil
        if phase != .cancelled { phase = .cancelled }
    }

    func reset() {
        timer?.cancel()
        timer = nil
        if phase != .idle { phase = .idle }
    }
}

enum RecordingSwipe {
    enum Direction { case horizontal, vertical }

    static func direction(_ delta: CGSize) -> Direction? {
        guard moved(delta) else { return nil }
        if horizontal(delta) { return .horizontal }
        return abs(delta.height) > abs(delta.width) * 1.2 ? .vertical : nil
    }

    // Up reveals the lower page. Subtract the same slop used to lock the axis
    // so the first frame and a drag back through the origin stay continuous.
    private static let slop: CGFloat = 12

    static func progress(from rings: Bool, translation: CGFloat, height: CGFloat) -> CGFloat {
        let travel = translation * (rings ? 1 : -1)
        let progress = min(1, max(0, travel - slop) / max(1, height * 0.51))
        return rings ? 1 - progress : progress
    }

    static func landsOnRings(from rings: Bool, delta: CGSize, predicted: CGSize, height: CGFloat) -> Bool {
        let sign: CGFloat = rings ? 1 : -1
        let travel = delta.height * sign
        guard travel >= 16, abs(delta.height) > abs(delta.width) else { return rings }
        let projected = predicted.height * sign
        // A deliberate reverse flick cancels even after the distance threshold.
        if projected < travel - height * 0.12 && projected < height * 0.30 { return rings }
        return travel >= height * 0.30 || projected > height * 0.43 ? !rings : rings
    }

    static func moved(_ delta: CGSize) -> Bool {
        delta.width * delta.width + delta.height * delta.height >= slop * slop
    }

    static func horizontal(_ delta: CGSize) -> Bool {
        abs(delta.width) > abs(delta.height) * 1.2
    }

    static func commits(_ delta: CGSize, predicted: CGSize, width: CGFloat) -> Bool {
        guard horizontal(delta), abs(delta.width) >= 16 else { return false }
        return abs(delta.width) >= width * 0.16 ||
            (delta.width * predicted.width > 0 && abs(predicted.width) >= width * 0.36)
    }
}
