
import Foundation
import HealthKit

struct HealthKitHeartRateProvider: HeartRateProviding {
    private let store = HKHealthStore()

    func samples(from start: Date, to end: Date) async throws -> [HeartRatePoint] {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else {
            throw HeartRateProviderError.unavailable
        }
        guard start <= end else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [.strictStartDate])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) {
                _, samples, error in
                if let error { continuation.resume(throwing: error); return }
                let unit = HKUnit.count().unitDivided(by: .minute())
                var points: [HeartRatePoint] = []
                for sample in samples as? [HKQuantitySample] ?? [] {
                    let bpm = sample.quantity.doubleValue(for: unit)
                    guard bpm.isFinite, bpm > 0, sample.startDate >= start, sample.startDate <= end else { continue }
                    points.append(HeartRatePoint(timestamp: sample.startDate, bpm: bpm))
                }
                points.sort { lhs, rhs in
                    if lhs.timestamp == rhs.timestamp { return lhs.bpm < rhs.bpm }
                    return lhs.timestamp < rhs.timestamp
                }
                var timestamps = Set<Date>()
                continuation.resume(returning: points.filter { timestamps.insert($0.timestamp).inserted })
            }
            store.execute(query)
        }
    }
}
