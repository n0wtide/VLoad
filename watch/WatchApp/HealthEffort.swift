import HealthKit

extension ClimbWorkoutManager {
    func deliver(_ job: EffortJob) async throws {
        guard #available(watchOS 11, *), canWriteEffort else { throw SyncInputError("健康耗能未授权") }
        // When finishWorkout returned no object (or the app died before saving
        // its UUID), use only our unique metadata. Never match by nearby times.
        let match = job.workoutID.map { HKQuery.predicateForObject(with: $0) }
            ?? HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [job.id])
        guard let workout = try await ownSample(HKObjectType.workoutType(), matching: match) as? HKWorkout,
              workout.workoutActivityType == .climbing else { throw SyncInputError("未读取到本次训练") }
        let type = HKQuantityType(.workoutEffortScore)
        let key = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [job.syncID])
        var stored = try await ownSample(type, matching: key) as? HKQuantitySample
        if stored == nil {
            let sample = HKQuantitySample(
                type: type, quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: Double(job.score)),
                start: workout.startDate, end: workout.endDate,
                metadata: [HKMetadataKeyWasUserEntered: true, HKMetadataKeySyncIdentifier: job.syncID,
                           HKMetadataKeySyncVersion: 1]
            )
            try await healthStore.save(sample)
            // A same-version retry may be a no-op. Always relate the stored UUID.
            stored = try await ownSample(type, matching: key) as? HKQuantitySample
        }
        guard let stored, stored.quantity.doubleValue(for: .appleEffortScore()) == Double(job.score) else {
            throw SyncInputError("未核对到已保存的耗能")
        }
        if try await linked(stored, to: workout) { return }
        _ = try await healthStore.relateWorkoutEffortSample(stored, with: workout, activity: nil)
        guard try await linked(stored, to: workout) else { throw SyncInputError("健康关联尚未确认") }
    }

    private func ownSample(_ type: HKSampleType, matching predicate: NSPredicate) async throws -> HKSample? {
        let own = HKQuery.predicateForObjects(from: HKSource.default())
        let filter = NSCompoundPredicate(andPredicateWithSubpredicates: [own, predicate])
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: filter, limit: 2, sortDescriptors: nil) { _, samples, error in
                if let error { continuation.resume(throwing: error) }
                else if let samples, samples.count > 1 { continuation.resume(throwing: SyncInputError("健康记录不唯一")) }
                else { continuation.resume(returning: samples?.first) }
            }
            healthStore.execute(query)
        }
    }

    @available(watchOS 11, *)
    private func linked(_ score: HKQuantitySample, to workout: HKWorkout) async throws -> Bool {
        let predicate = HKQuery.predicateForObject(with: workout.uuid)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKWorkoutEffortRelationshipQuery(predicate: predicate, anchor: nil, options: .default) {
                _, relationships, _, error in
                if let error { continuation.resume(throwing: error); return }
                let found = relationships?.contains { link in
                    link.workout.uuid == workout.uuid && link.activity == nil &&
                        link.samples?.contains { $0.uuid == score.uuid } == true
                }
                continuation.resume(returning: found == true)
            }
            healthStore.execute(query)
        }
    }
}
