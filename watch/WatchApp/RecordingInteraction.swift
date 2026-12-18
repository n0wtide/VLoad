import Combine
import Foundation

/// Split the readout so the hundredths can have a quieter typographic weight.
struct DashboardTime {
    let main: String
    let fraction: String

    init(elapsed: TimeInterval, dim: Bool) {
        let hundredths = Int(max(0, elapsed) * 100)
        let seconds = hundredths / 100
        let hours = seconds / 3600
        let minutes = seconds / 60 % 60
        if dim {
            main = String(format: "%02d:%02d", hours, minutes)
            fraction = ""
        } else if hours > 0 {
            main = String(format: "%02d:%02d:%02d", hours, minutes, seconds % 60)
            fraction = ""
        } else {
            main = String(format: "%02d:%02d", minutes, seconds % 60)
            fraction = String(format: ".%02d", hundredths % 100)
        }
    }

    static func nextTick(after elapsed: TimeInterval, lowFrequency: Bool) -> TimeInterval {
        if lowFrequency { return (floor(elapsed / 60) + 1) * 60 }
        if elapsed >= 3600 { return floor(elapsed) + 1 }
        return min(elapsed + 1.0 / 30, 3600)
    }
}

/// One contact owns either a tap, a timed hold, or a drag. Only a fresh touch
/// can arm a new timer, even if the finger moves back to its starting point.
@MainActor
final class RecordingHold: ObservableObject {
    enum Phase { case idle, waiting, fired, cancelled }
    @Published private(set) var phase = Phase.idle
    private var timer: Task<Void, Never>?

    func track(_ movement: CGSize, delay: Duration, perform: @escaping () -> Void) {
        if RecordingSwipe.moved(movement) {
            cancel()
            return
        }
        guard phase == .idle else { return }
        phase = .waiting
        timer = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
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
    static func moved(_ delta: CGSize) -> Bool {
        delta.width * delta.width + delta.height * delta.height >= 12 * 12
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
