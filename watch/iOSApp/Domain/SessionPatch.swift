
import Foundation

enum FieldChange<Value> {
    case unchanged, set(Value), clear

    func applying(to value: Value?) -> Value? {
        switch self {
        case .unchanged: return value
        case .set(let replacement): return replacement
        case .clear: return nil
        }
    }
}

struct SessionPatch {
    var srpe: FieldChange<Int> = .unchanged
    var notes: FieldChange<String> = .unchanged
    var gym: GymReassignment?
}

struct AttemptPatch {
    var gradeCode: String?
    var wallAngle: WallAngle?
    var attemptCount: Int?
    var result: AttemptResult?
    var styles: [ClimbStyle]?
    var techniques: [ClimbTechnique]?
}

struct GymReassignment {
    let targetGymID: String
    let gradeMapping: [String: String]
}
