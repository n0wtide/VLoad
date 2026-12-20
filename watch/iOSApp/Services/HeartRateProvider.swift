
import Foundation

struct HeartRatePoint: Equatable {
    let timestamp: Date
    let bpm: Double
}

enum HeartRateSeriesState: Equatable {
    case notRequested, loading, available([HeartRatePoint]), noSamples, unavailable, failed(String)
}

enum HeartRateProviderError: Error { case unavailable }

protocol HeartRateProviding {
    func samples(from start: Date, to end: Date) async throws -> [HeartRatePoint]
}

struct EmptyHeartRateProvider: HeartRateProviding {
    func samples(from start: Date, to end: Date) async throws -> [HeartRatePoint] { [] }
}

extension HeartRateProviding {
    func series(from start: Date, to end: Date) async -> HeartRateSeriesState {
        do {
            let points = try await samples(from: start, to: end)
            return points.isEmpty ? .noSamples : .available(points)
        } catch HeartRateProviderError.unavailable {
            return .unavailable
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
