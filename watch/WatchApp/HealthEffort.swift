import HealthKit

extension ClimbWorkoutManager {
    func deliver(_ job: EffortJob) async throws {
        guard #available(watchOS 11, *) else { throw SyncInputError("需 watchOS 11") }
        guard canWriteWorkout, canWriteEffort else { throw SyncInputError("请允许写入训练及耗能") }
        // A replay can follow a crash just after HealthKit committed the relation.
        // Check the specific workout before creating anything.
        var stage = "读取训练"
        do {
            let match = job.workoutID.map { HKQuery.predicateForObject(with: $0) }
                ?? HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [job.id])
            let workouts = try await samples(HKObjectType.workoutType(), match)
            guard workouts.count == 1, let workout = workouts.first as? HKWorkout,
                  workout.sourceRevision.source == HKSource.default(), workout.workoutActivityType == .climbing
            else { throw SyncInputError("未找到本应用的对应攀岩训练") }

            let type = HKQuantityType(.workoutEffortScore)
            let related = HKQuery.predicateForWorkoutEffortSamplesRelated(workout: workout, activity: nil)
            func matches(_ sample: HKSample) -> Bool {
                guard let score = sample as? HKQuantitySample else { return false }
                return score.quantity.doubleValue(for: .appleEffortScore()) == Double(job.score)
            }
            stage = "核对现有耗能"
            let current = try await samples(type, related)
            func isOurs(_ sample: HKSample) -> Bool {
                let syncID = sample.metadata?[HKMetadataKeySyncIdentifier] as? String
                return sample.sourceRevision.source == HKSource.default() && syncID == job.syncID && matches(sample)
            }
            if current.contains(where: isOurs) { return }
            guard current.isEmpty else { throw SyncInputError("健康已有其他评分，保留原值") }

            // Old installations may already have stored an unattached sample.
            stage = "查找旧评分"
            let key = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [job.syncID])
            let existing = try await samples(type, key)
            let score: HKQuantitySample
            if let old = existing.first as? HKQuantitySample {
                guard existing.count == 1, old.sourceRevision.source == HKSource.default(), matches(old)
                else { throw SyncInputError("旧评分不一致，未覆盖") }
                score = old
            } else {
                score = HKQuantitySample(type: type, quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: Double(job.score)),
                                         start: workout.startDate, end: workout.endDate,
                                         metadata: [HKMetadataKeyWasUserEntered: true, HKMetadataKeySyncIdentifier: job.syncID,
                                                    HKMetadataKeySyncVersion: 1])
            }

            stage = "关联耗能"
            guard try await healthStore.relateWorkoutEffortSample(score, with: workout, activity: nil)
            else { throw SyncInputError("健康未接受关联") }
            stage = "回查耗能"
            let verified = try await samples(type, related)
            guard verified.contains(where: { isOurs($0) || ($0.uuid == score.uuid && matches($0)) }) else { throw SyncInputError("评分已提交，待健康回查") }
        } catch let error as SyncInputError {
            throw error
        } catch {
            throw SyncInputError("\(stage)失败（\((error as NSError).code)）\(error.localizedDescription)")
        }
    }

    // HKSampleQuery is one-shot. The workout relationship observer can call its handler repeatedly.
    private func samples(_ type: HKSampleType, _ predicate: NSPredicate) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: nil) { _, samples, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: samples ?? []) }
            }
            healthStore.execute(query)
        }
    }
}
