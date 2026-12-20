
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
                let points = (samples as? [HKQuantitySample] ?? []).map {
                    HeartRatePoint(timestamp: $0.startDate, bpm: $0.quantity.doubleValue(for: unit))
                }.filter { $0.bpm.isFinite && $0.bpm > 0 && $0.timestamp >= start && $0.timestamp <= end }
                    .sorted { $0.timestamp == $1.timestamp ? $0.bpm < $1.bpm : $0.timestamp < $1.timestamp }
                var timestamps = Set<Date>()
                continuation.resume(returning: points.filter { timestamps.insert($0.timestamp).inserted })
            }
            store.execute(query)
        }
    }
}
