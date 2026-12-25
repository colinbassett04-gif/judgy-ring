import Foundation

/// UserDefaults keys. Views use @AppStorage with these; non-view code reads `Settings`.
enum Keys {
    static let spice = "spice"
    static let stepGoal = "stepGoal"
    static let sleepGoalMinutes = "sleepGoalMinutes"
    static let hrInterval = "hrIntervalMinutes"
    static let spo2AllDay = "spo2AllDay"
    static let stressAllDay = "stressAllDay"
    static let hrvAllDay = "hrvAllDay"
    static let tempAllDay = "tempAllDay"
    static let metric = "metric"
    static let sex = "sex"
    static let age = "age"
    static let heightCm = "heightCm"
    static let weightKg = "weightKg"
    static let profileSet = "profileSet"
    static let reroll = "reroll"
    static let ringID = "ringID"
    static let ringName = "ringName"
    static let lastSync = "lastSync"
}

enum AppSettings {
    static var d: UserDefaults { .standard }

    static func register() {
        d.register(defaults: [
            Keys.spice: Spice.spicy.rawValue,
            Keys.stepGoal: 8000,
            Keys.sleepGoalMinutes: 480,
            Keys.hrInterval: 5,          // most accurate the ring supports
            Keys.spo2AllDay: true,
            Keys.stressAllDay: true,
            Keys.hrvAllDay: true,
            Keys.tempAllDay: true,
            Keys.metric: true,
            Keys.sex: BiologicalSex.other.rawValue,
            Keys.age: 30,
            Keys.heightCm: 170,
            Keys.weightKg: 70,
            Keys.profileSet: false,
            Keys.reroll: 0
        ])
    }

    static var spice: Spice { Spice(rawValue: d.string(forKey: Keys.spice) ?? "") ?? .spicy }
    static var stepGoal: Int { max(500, d.integer(forKey: Keys.stepGoal)) }
    static var sleepGoalMinutes: Int { max(180, d.integer(forKey: Keys.sleepGoalMinutes)) }
    static var hrInterval: Int { d.integer(forKey: Keys.hrInterval) }
    static var spo2AllDay: Bool { d.bool(forKey: Keys.spo2AllDay) }
    static var stressAllDay: Bool { d.bool(forKey: Keys.stressAllDay) }
    static var hrvAllDay: Bool { d.bool(forKey: Keys.hrvAllDay) }
    static var tempAllDay: Bool { d.bool(forKey: Keys.tempAllDay) }
    static var reroll: Int { d.integer(forKey: Keys.reroll) }

    static var roaster: Roaster {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return Roaster(spice: spice, seed: day &* 31 &+ reroll)
    }

    static var userPrefsPacket: Data? {
        guard d.bool(forKey: Keys.profileSet) else { return nil }
        return RingCommands.userPrefs(
            metric: d.bool(forKey: Keys.metric),
            sex: BiologicalSex(rawValue: d.string(forKey: Keys.sex) ?? "") ?? .other,
            age: d.integer(forKey: Keys.age),
            heightCm: d.integer(forKey: Keys.heightCm),
            weightKg: d.integer(forKey: Keys.weightKg)
        )
    }
}
