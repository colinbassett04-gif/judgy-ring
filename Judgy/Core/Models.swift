import Foundation

struct HRSample: Codable, Hashable, Sendable {
    var time: Date
    var bpm: Int
}

struct ActivitySlot: Codable, Hashable, Sendable {
    /// Start of the 15-minute slot
    var time: Date
    var steps: Int
    var kcal: Double
    var meters: Int
}

struct Spo2Sample: Codable, Hashable, Sendable {
    /// Start of the hour
    var time: Date
    var min: Int
    var max: Int
    var avg: Double { Double(min + max) / 2 }
}

struct TempSample: Codable, Hashable, Sendable {
    var time: Date
    var celsius: Double
}

struct ValueSample: Codable, Hashable, Sendable {
    var time: Date
    var value: Int
}

enum SleepStage: Int, Codable, CaseIterable, Sendable {
    case light = 2
    case deep = 3
    case rem = 4
    case awake = 5

    var label: String {
        switch self {
        case .light: return "Light"
        case .deep: return "Deep"
        case .rem: return "REM"
        case .awake: return "Awake"
        }
    }
    /// Ordering for a hypnogram (top = awake)
    var depth: Int {
        switch self {
        case .awake: return 3
        case .rem: return 2
        case .light: return 1
        case .deep: return 0
        }
    }
}

struct SleepSegment: Codable, Hashable, Sendable {
    var start: Date
    var minutes: Int
    var stage: SleepStage
    var end: Date { start.addingTimeInterval(Double(minutes) * 60) }
}

struct SleepSession: Codable, Hashable, Sendable {
    var start: Date
    var end: Date
    var segments: [SleepSegment]

    func minutes(_ stage: SleepStage) -> Int {
        segments.filter { $0.stage == stage }.reduce(0) { $0 + $1.minutes }
    }
    var asleepMinutes: Int { minutes(.light) + minutes(.deep) + minutes(.rem) }
    var inBedMinutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
    var efficiency: Double {
        inBedMinutes > 0 ? min(1, Double(asleepMinutes) / Double(inBedMinutes)) : 0
    }
}

struct ManualReading: Codable, Hashable, Sendable, Identifiable {
    var id = UUID()
    var time: Date
    var kind: RealtimeKind
    var value: Int
}

struct BatteryInfo: Codable, Hashable, Sendable {
    var level: Int
    var charging: Bool
}

struct LiveActivity: Hashable, Sendable {
    var steps: Int
    var kcal: Double
    var meters: Int
}

enum RealtimeEvent: Hashable, Sendable {
    case value(RealtimeKind, Int)
    case measuring(RealtimeKind)
    case notWorn(RealtimeKind)
    case error(RealtimeKind, Int)
}

struct RingPrefs: Hashable, Sendable {
    var hrEnabled: Bool?
    var hrInterval: Int?
    var spo2: Bool?
    var stress: Bool?
    var hrv: Bool?
    var temp: Bool?
}
