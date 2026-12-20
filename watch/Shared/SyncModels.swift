import Foundation
import SwiftUI

public struct GradeBand: Codable, Equatable, Hashable, Identifiable {
    public let code: String
    public let colorName: String
    public let gymGradeLabel: String?
    public let label: String
    public let colorHex: String
    public let textColorHex: String
    public let nominalVMin: Double?
    public let nominalVMax: Double?
    public let sortOrder: Int

    public var id: String { "\(sortOrder)-\(code)" }

    public var nominalVMidpoint: Double? {
        guard let minV = nominalVMin, let maxV = nominalVMax else { return nil }
        return (minV + maxV) / 2.0
    }

    public init(
        code: String,
        colorName: String,
        gymGradeLabel: String?,
        label: String,
        colorHex: String,
        textColorHex: String,
        nominalVMin: Double?,
        nominalVMax: Double?,
        sortOrder: Int
    ) {
        self.code = code
        self.colorName = colorName
        self.gymGradeLabel = gymGradeLabel
        self.label = label
        self.colorHex = colorHex
        self.textColorHex = textColorHex
        self.nominalVMin = nominalVMin
        self.nominalVMax = nominalVMax
        self.sortOrder = sortOrder
    }

    private enum CodingKeys: String, CodingKey {
        case code
        case colorName
        case gymGradeLabel
        case label
        case colorHex
        case textColorHex
        case nominalVMin
        case nominalVMax
        case sortOrder
    }

    // Explicitly encode nil optionals as JSON null so server Zod .nullable() validation accepts them.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(code, forKey: .code)
        try container.encode(colorName, forKey: .colorName)
        try container.encode(gymGradeLabel, forKey: .gymGradeLabel)
        try container.encode(label, forKey: .label)
        try container.encode(colorHex, forKey: .colorHex)
        try container.encode(textColorHex, forKey: .textColorHex)
        try container.encode(nominalVMin, forKey: .nominalVMin)
        try container.encode(nominalVMax, forKey: .nominalVMax)
        try container.encode(sortOrder, forKey: .sortOrder)
    }
}

public struct GymRecord: Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let brand: String?
    public let branchName: String?
    public let latitude: Double?
    public let longitude: Double?
    public let geofenceRadiusM: Int
    public let gradeBands: [GradeBand]
    public let hardnessOffset: Double
    public let notes: String?
    public let createdAt: String?
    public let updatedAt: String?

    public init(
        id: String,
        name: String,
        brand: String? = nil,
        branchName: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        geofenceRadiusM: Int = 300,
        gradeBands: [GradeBand],
        hardnessOffset: Double = 0,
        notes: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.branchName = branchName
        self.latitude = latitude
        self.longitude = longitude
        self.geofenceRadiusM = geofenceRadiusM
        self.gradeBands = gradeBands
        self.hardnessOffset = hardnessOffset
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var sortedGradeBands: [GradeBand] {
        gradeBands.sorted { $0.sortOrder < $1.sortOrder }
    }

    var isWorkoutGym: Bool {
        id != "upper-template" && id != "banana-template"
    }

    public var createRequest: GymCreateRequest {
        GymCreateRequest(
            id: id,
            name: name,
            brand: brand,
            branchName: branchName,
            latitude: latitude,
            longitude: longitude,
            geofenceRadiusM: geofenceRadiusM,
            gradeBands: sortedGradeBands,
            hardnessOffset: hardnessOffset,
            notes: notes
        )
    }
}

public struct GymCreateRequest: Codable, Equatable {
    public let id: String
    public let name: String
    public let brand: String?
    public let branchName: String?
    public let latitude: Double?
    public let longitude: Double?
    public let geofenceRadiusM: Int
    public let gradeBands: [GradeBand]
    public let hardnessOffset: Double
    public let notes: String?

    public init(
        id: String,
        name: String,
        brand: String? = nil,
        branchName: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        geofenceRadiusM: Int = 300,
        gradeBands: [GradeBand],
        hardnessOffset: Double = 0,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.branchName = branchName
        self.latitude = latitude
        self.longitude = longitude
        self.geofenceRadiusM = geofenceRadiusM
        self.gradeBands = gradeBands
        self.hardnessOffset = hardnessOffset
        self.notes = notes
    }
}

public struct GymUpdateRequest: Codable, Equatable {
    public let name: String?
    public let brand: String?
    public let branchName: String?
    public let latitude: Double?
    public let longitude: Double?
    public let geofenceRadiusM: Int?
    public let hardnessOffset: Double?
    public let notes: String?

    public init(
        name: String? = nil,
        brand: String? = nil,
        branchName: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        geofenceRadiusM: Int? = nil,
        hardnessOffset: Double? = nil,
        notes: String? = nil
    ) {
        self.name = name
        self.brand = brand
        self.branchName = branchName
        self.latitude = latitude
        self.longitude = longitude
        self.geofenceRadiusM = geofenceRadiusM
        self.hardnessOffset = hardnessOffset
        self.notes = notes
    }
}

public enum WallAngle: String, Codable, CaseIterable, Identifiable {
    case slab
    case vertical
    case slightOverhang = "slight_overhang"
    case steepOverhang = "steep_overhang"
    case roof

    public var id: String { rawValue }

    public var chineseLabel: String {
        switch self {
        case .slab: return "Slab"
        case .vertical: return "直壁"
        case .slightOverhang: return "小仰角"
        case .steepOverhang: return "大仰角"
        case .roof: return "屋檐"
        }
    }
}

public enum ClimbStyle: String, Codable, CaseIterable, Identifiable {
    case coordination
    case balance
    case power
    case technique
    case endurance

    public var id: String { rawValue }
}

public enum ClimbTechnique: String, Codable, CaseIterable, Identifiable {
    case crimp
    case sloper
    case pinch
    case shoulderBack = "shoulder_back"
    case tension

    public var id: String { rawValue }
}

public enum AttemptBucket: String, Codable, CaseIterable, Identifiable {
    case flash
    case two = "2"
    case three = "3"
    case four = "4"
    case five = "5"
    case six = "6"
    case seven = "7"
    case gt7 = "gt7"
    case project

    public var id: String { rawValue }

    public var defaultCount: Int? {
        switch self {
        case .flash: return 1
        case .two: return 2
        case .three: return 3
        case .four: return 4
        case .five: return 5
        case .six: return 6
        case .seven: return 7
        case .gt7: return 8
        case .project: return nil
        }
    }

    public var chineseLabel: String {
        switch self {
        case .flash: return "Flash"
        case .two: return "2把"
        case .three: return "3把"
        case .four: return "4把"
        case .five: return "5把"
        case .six: return "6把"
        case .seven: return "7把"
        case .gt7: return ">7把"
        case .project: return "未完攀"
        }
    }
}

extension AttemptBucket {
    static func completed(in tries: Int) -> Self {
        switch tries {
        case ...1: return .flash
        case 2: return .two
        case 3: return .three
        case 4: return .four
        case 5: return .five
        case 6: return .six
        case 7: return .seven
        default: return .gt7
        }
    }
}

public enum AttemptResult: String, Codable, CaseIterable {
    case sent
    case unfinished
}

public enum ProblemStatus: String, Codable, CaseIterable {
    case sent
    case projecting
    case archived
}

public struct SyncSessionInput: Codable, Equatable {
    public let id: String
    public let gymId: String
    public let startedAt: String
    public let endedAt: String?
    public let durationSec: Int?
    public let warmupDurationSec: Int?
    public let avgHr: Double?
    public let maxHr: Double?
    public let activeKcal: Double?
    public let hrZones: [String: Double]?
    public let srpe: Int?
    public let notes: String?
    public let source: String
    public let syncVersion: Int

    public init(
        id: String,
        gymId: String,
        startedAt: String,
        endedAt: String? = nil,
        durationSec: Int? = nil,
        warmupDurationSec: Int? = nil,
        avgHr: Double? = nil,
        maxHr: Double? = nil,
        activeKcal: Double? = nil,
        hrZones: [String: Double]? = nil,
        srpe: Int? = nil,
        notes: String? = nil,
        source: String = "watch",
        syncVersion: Int = 1
    ) {
        self.id = id
        self.gymId = gymId
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSec = durationSec
        self.warmupDurationSec = warmupDurationSec
        self.avgHr = avgHr
        self.maxHr = maxHr
        self.activeKcal = activeKcal
        self.hrZones = hrZones
        self.srpe = srpe
        self.notes = notes
        self.source = source
        self.syncVersion = syncVersion
    }

    private enum CodingKeys: String, CodingKey {
        case id, gymId, startedAt, endedAt, durationSec, warmupDurationSec
        case avgHr, maxHr, activeKcal, hrZones, srpe, notes, source, syncVersion
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(gymId, forKey: .gymId)
        try container.encode(startedAt, forKey: .startedAt)
        try container.encodeIfPresent(endedAt, forKey: .endedAt)
        try container.encodeIfPresent(durationSec, forKey: .durationSec)
        try container.encodeIfPresent(warmupDurationSec, forKey: .warmupDurationSec)
        try container.encodeIfPresent(avgHr, forKey: .avgHr)
        try container.encodeIfPresent(maxHr, forKey: .maxHr)
        try container.encodeIfPresent(activeKcal, forKey: .activeKcal)
        try container.encode(hrZones, forKey: .hrZones)
        if syncVersion >= 2 {
            try container.encode(srpe, forKey: .srpe)
            try container.encode(notes, forKey: .notes)
        } else {
            try container.encodeIfPresent(srpe, forKey: .srpe)
            try container.encodeIfPresent(notes, forKey: .notes)
        }
        try container.encode(source, forKey: .source)
        try container.encode(syncVersion, forKey: .syncVersion)
    }
}

extension SyncSessionInput {
    func replacing(gymID: String, srpe: Int?, notes: String?, syncVersion: Int) -> Self {
        Self(id: id, gymId: gymID, startedAt: startedAt, endedAt: endedAt,
             durationSec: durationSec, warmupDurationSec: warmupDurationSec,
             avgHr: avgHr, maxHr: maxHr, activeKcal: activeKcal, hrZones: hrZones,
             srpe: srpe, notes: notes, source: source, syncVersion: syncVersion)
    }
}

public struct SyncProblemInput: Codable, Equatable {
    public let id: String
    public let gymId: String?
    public var gradeCode: String
    public var gradeLabel: String
    public var nominalV: Double?
    public var effectiveV: Double?
    public var wallAngle: WallAngle
    public var styles: [ClimbStyle]
    public var techniques: [ClimbTechnique]
    public var status: ProblemStatus
    public let firstSeenAt: String?

    public init(
        id: String,
        gymId: String? = nil,
        gradeCode: String,
        gradeLabel: String,
        nominalV: Double? = nil,
        effectiveV: Double? = nil,
        wallAngle: WallAngle,
        styles: [ClimbStyle] = [],
        techniques: [ClimbTechnique] = [],
        status: ProblemStatus = .projecting,
        firstSeenAt: String? = nil
    ) {
        self.id = id
        self.gymId = gymId
        self.gradeCode = gradeCode
        self.gradeLabel = gradeLabel
        self.nominalV = nominalV
        self.effectiveV = effectiveV
        self.wallAngle = wallAngle
        self.styles = styles
        self.techniques = techniques
        self.status = status
        self.firstSeenAt = firstSeenAt
    }
}

public struct SyncAttemptInput: Codable, Equatable, Identifiable {
    public let id: String
    public let problemId: String
    public var attemptBucket: AttemptBucket
    public var result: AttemptResult
    public let isContinuation: Bool
    public let recordedAt: String
    public var undoneAt: String?
    public var attemptCount: Int?

    public var effectiveAttemptCount: Int {
        if let attemptCount, attemptCount > 0 { return attemptCount }
        return attemptBucket.defaultCount ?? 0
    }

    public init(
        id: String,
        problemId: String,
        attemptBucket: AttemptBucket,
        result: AttemptResult,
        isContinuation: Bool = false,
        recordedAt: String,
        undoneAt: String? = nil,
        attemptCount: Int? = nil
    ) {
        self.id = id
        self.problemId = problemId
        self.attemptBucket = attemptBucket
        self.result = result
        self.isContinuation = isContinuation
        self.recordedAt = recordedAt
        self.undoneAt = undoneAt
        self.attemptCount = attemptCount
    }
}

public struct SyncSessionPayload: Codable, Equatable {
    public let session: SyncSessionInput
    public let problems: [SyncProblemInput]
    public let attempts: [SyncAttemptInput]

    public init(
        session: SyncSessionInput,
        problems: [SyncProblemInput],
        attempts: [SyncAttemptInput]
    ) {
        self.session = session
        self.problems = problems
        self.attempts = attempts
    }
}

public enum GymColorTemplate: String, Codable, CaseIterable, Identifiable {
    case banana
    case upper
    case yanlang
    case genericV

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .banana: return "香蕉 8色 (0-20)"
        case .upper: return "UPPER 10色"
        case .yanlang: return "岩浪 8色 (V0-V7+)"
        case .genericV: return "通用 V0-V7+ (8色)"
        }
    }

    public var defaultBrand: String? {
        switch self {
        case .banana: return "香蕉攀岩"
        case .upper: return "Upper"
        case .yanlang: return nil
        case .genericV: return nil
        }
    }

    public var gradeBands: [GradeBand] {
        switch self {
        case .banana:
            return [
                GradeBand(code: "gray", colorName: "灰", gymGradeLabel: "0", label: "灰 (0)", colorHex: "#a0a0a0", textColorHex: "#111827", nominalVMin: nil, nominalVMax: nil, sortOrder: 0),
                GradeBand(code: "pink", colorName: "粉", gymGradeLabel: "1-2", label: "粉 (1-2)", colorHex: "#cd4b8b", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 1),
                GradeBand(code: "red", colorName: "红", gymGradeLabel: "3-4", label: "红 (3-4)", colorHex: "#d51918", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 2),
                GradeBand(code: "yellow", colorName: "黄", gymGradeLabel: "5-6", label: "黄 (5-6)", colorHex: "#e3c62d", textColorHex: "#111827", nominalVMin: nil, nominalVMax: nil, sortOrder: 3),
                GradeBand(code: "green", colorName: "绿", gymGradeLabel: "7-8", label: "绿 (7-8)", colorHex: "#59ac50", textColorHex: "#052e16", nominalVMin: nil, nominalVMax: nil, sortOrder: 4),
                GradeBand(code: "blue", colorName: "蓝", gymGradeLabel: "9-10", label: "蓝 (9-10)", colorHex: "#419bcf", textColorHex: "#0f172a", nominalVMin: nil, nominalVMax: nil, sortOrder: 5),
                GradeBand(code: "purple", colorName: "紫", gymGradeLabel: "11-12", label: "紫 (11-12)", colorHex: "#7b4590", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 6),
                GradeBand(code: "black", colorName: "黑", gymGradeLabel: "13-20", label: "黑 (13-20)", colorHex: "#0d0b0c", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 7)
            ]
        case .upper:
            return [
                GradeBand(code: "white", colorName: "白", gymGradeLabel: nil, label: "白", colorHex: "#f4f4f6", textColorHex: "#0f172a", nominalVMin: nil, nominalVMax: nil, sortOrder: 0),
                GradeBand(code: "pink", colorName: "粉", gymGradeLabel: nil, label: "粉", colorHex: "#ea1882", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 1),
                GradeBand(code: "green", colorName: "绿", gymGradeLabel: nil, label: "绿", colorHex: "#35c633", textColorHex: "#052e16", nominalVMin: nil, nominalVMax: nil, sortOrder: 2),
                GradeBand(code: "yellow", colorName: "黄", gymGradeLabel: nil, label: "黄", colorHex: "#f4ee24", textColorHex: "#111827", nominalVMin: nil, nominalVMax: nil, sortOrder: 3),
                GradeBand(code: "brown", colorName: "棕", gymGradeLabel: nil, label: "棕", colorHex: "#9c3318", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 4),
                GradeBand(code: "red", colorName: "红", gymGradeLabel: nil, label: "红", colorHex: "#e3061a", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 5),
                GradeBand(code: "purple", colorName: "紫", gymGradeLabel: nil, label: "紫", colorHex: "#7b0870", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 6),
                GradeBand(code: "dark_green", colorName: "深绿", gymGradeLabel: nil, label: "深绿", colorHex: "#02712c", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 7),
                GradeBand(code: "blue", colorName: "蓝", gymGradeLabel: nil, label: "蓝", colorHex: "#0a2887", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 8),
                GradeBand(code: "black", colorName: "黑", gymGradeLabel: nil, label: "黑", colorHex: "#141413", textColorHex: "#ffffff", nominalVMin: nil, nominalVMax: nil, sortOrder: 9)
            ]
        case .yanlang, .genericV:
            return [
                GradeBand(code: "pink", colorName: "粉", gymGradeLabel: "V0-V1", label: "粉 (V0-V1)", colorHex: "#e574a1", textColorHex: "#111827", nominalVMin: 0, nominalVMax: 1, sortOrder: 0),
                GradeBand(code: "green", colorName: "绿", gymGradeLabel: "V1-V2", label: "绿 (V1-V2)", colorHex: "#79a878", textColorHex: "#052e16", nominalVMin: 1, nominalVMax: 2, sortOrder: 1),
                GradeBand(code: "yellow", colorName: "黄", gymGradeLabel: "V2-V3", label: "黄 (V2-V3)", colorHex: "#ebd042", textColorHex: "#111827", nominalVMin: 2, nominalVMax: 3, sortOrder: 2),
                GradeBand(code: "orange", colorName: "橙", gymGradeLabel: "V3-V4", label: "橙 (V3-V4)", colorHex: "#f08420", textColorHex: "#111827", nominalVMin: 3, nominalVMax: 4, sortOrder: 3),
                GradeBand(code: "red", colorName: "红", gymGradeLabel: "V4-V5", label: "红 (V4-V5)", colorHex: "#c4243b", textColorHex: "#ffffff", nominalVMin: 4, nominalVMax: 5, sortOrder: 4),
                GradeBand(code: "purple", colorName: "紫", gymGradeLabel: "V5-V6", label: "紫 (V5-V6)", colorHex: "#a65ea8", textColorHex: "#ffffff", nominalVMin: 5, nominalVMax: 6, sortOrder: 5),
                GradeBand(code: "blue", colorName: "蓝", gymGradeLabel: "V6-V7", label: "蓝 (V6-V7)", colorHex: "#5798d6", textColorHex: "#0f172a", nominalVMin: 6, nominalVMax: 7, sortOrder: 6),
                GradeBand(code: "black", colorName: "黑", gymGradeLabel: "V7-V7+", label: "黑 (V7-V7+)", colorHex: "#292328", textColorHex: "#ffffff", nominalVMin: 7, nominalVMax: 8, sortOrder: 7)
            ]
        }
    }
}

public enum VLoadDateCodec {
    private static let formatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func date(_ value: String) -> Date? {
        formatterWithFractional.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    public static func isoString(from date: Date = Date()) -> String {
        formatterWithFractional.string(from: date)
    }
}

public enum GymSlugGenerator {
    public static func makeCustomId() -> String {
        let suffix = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(12)
        return "custom-\(suffix)"
    }
}

public extension Color {
    init(vloadHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        if cleaned.count == 6 {
            r = (int >> 16) & 0xFF
            g = (int >> 8) & 0xFF
            b = int & 0xFF
        } else {
            r = 128
            g = 128
            b = 128
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
