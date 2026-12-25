import Foundation

/// Everything the app has ever pulled off the ring. Stored as one JSON file on the phone.
/// Keys are Unix epoch seconds, so re-syncing the same data just overwrites it (no duplicates).
struct Dataset: Codable, Sendable {
    var version = 1
    var hr: [Int: Int] = [:]
    var activity: [Int: ActivitySlot] = [:]
    var spo2: [Int: Spo2Sample] = [:]
    var stress: [Int: Int] = [:]
    var hrv: [Int: Int] = [:]
    /// Keyed by the local wake-up day, "yyyy-MM-dd"
    var sleep: [String: SleepSession] = [:]
    var manual: [ManualReading] = []
    /// Skin temperature in °C, keyed by epoch seconds (30-minute slots)
    var temperature: [Int: Double] = [:]

    init() {}

    // Tolerant decoding: missing fields (e.g. from an older app version) just start empty.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        hr = try c.decodeIfPresent([Int: Int].self, forKey: .hr) ?? [:]
        activity = try c.decodeIfPresent([Int: ActivitySlot].self, forKey: .activity) ?? [:]
        spo2 = try c.decodeIfPresent([Int: Spo2Sample].self, forKey: .spo2) ?? [:]
        stress = try c.decodeIfPresent([Int: Int].self, forKey: .stress) ?? [:]
        hrv = try c.decodeIfPresent([Int: Int].self, forKey: .hrv) ?? [:]
        sleep = try c.decodeIfPresent([String: SleepSession].self, forKey: .sleep) ?? [:]
        manual = try c.decodeIfPresent([ManualReading].self, forKey: .manual) ?? []
        temperature = try c.decodeIfPresent([Int: Double].self, forKey: .temperature) ?? [:]
    }

    // MARK: Plausibility limits. Cheap optical sensors produce junk sometimes; drop the obvious junk.
    static let hrRange = 30...220
    static let spo2Range = 70...100
    static let stressRange = 1...100
    static let hrvRange = 5...250
    static let tempRange = 25.0...42.0

    @discardableResult
    mutating func merge(hr samples: [HRSample]) -> Int {
        var n = 0
        for s in samples where Self.hrRange.contains(s.bpm) {
            hr[Self.key(s.time)] = s.bpm; n += 1
        }
        return n
    }

    @discardableResult
    mutating func merge(activity slots: [ActivitySlot]) -> Int {
        var n = 0
        for s in slots where s.steps >= 0 && s.steps < 6000 {
            activity[Self.key(s.time)] = s; n += 1
        }
        return n
    }

    @discardableResult
    mutating func merge(spo2 samples: [Spo2Sample]) -> Int {
        var n = 0
        for s in samples where Self.spo2Range.contains(s.min) && Self.spo2Range.contains(s.max) {
            spo2[Self.key(s.time)] = s; n += 1
        }
        return n
    }

    @discardableResult
    mutating func merge(stress samples: [ValueSample]) -> Int {
        var n = 0
        for s in samples where Self.stressRange.contains(s.value) {
            stress[Self.key(s.time)] = s.value; n += 1
        }
        return n
    }

    @discardableResult
    mutating func merge(hrv samples: [ValueSample]) -> Int {
        var n = 0
        for s in samples where Self.hrvRange.contains(s.value) {
            hrv[Self.key(s.time)] = s.value; n += 1
        }
        return n
    }

    @discardableResult
    mutating func merge(temperature samples: [TempSample]) -> Int {
        var n = 0
        for s in samples where Self.tempRange.contains(s.celsius) {
            temperature[Self.key(s.time)] = s.celsius; n += 1
        }
        return n
    }

    @discardableResult
    mutating func merge(sleep sessions: [SleepSession], calendar: Calendar = RingClock().calendar) -> Int {
        for s in sessions { sleep[Self.dayKey(s.end, calendar: calendar)] = s }
        return sessions.count
    }

    mutating func add(manual r: ManualReading) {
        manual.append(r)
        if r.kind == .heartRate, Self.hrRange.contains(r.value) { hr[Self.key(r.time)] = r.value }
    }

    static func key(_ d: Date) -> Int { Int(d.timeIntervalSince1970.rounded(.down)) }

    static func dayKey(_ d: Date, calendar: Calendar = RingClock().calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: Queries

    func hrSamples(_ r: DateInterval) -> [HRSample] {
        hr.filter { r.contains(Date(timeIntervalSince1970: Double($0.key))) }
            .map { HRSample(time: Date(timeIntervalSince1970: Double($0.key)), bpm: $0.value) }
            .sorted { $0.time < $1.time }
    }

    func activitySlots(_ r: DateInterval) -> [ActivitySlot] {
        activity.values.filter { r.contains($0.time) }.sorted { $0.time < $1.time }
    }

    func spo2Samples(_ r: DateInterval) -> [Spo2Sample] {
        spo2.values.filter { r.contains($0.time) }.sorted { $0.time < $1.time }
    }

    func values(_ dict: [Int: Int], _ r: DateInterval) -> [ValueSample] {
        dict.filter { r.contains(Date(timeIntervalSince1970: Double($0.key))) }
            .map { ValueSample(time: Date(timeIntervalSince1970: Double($0.key)), value: $0.value) }
            .sorted { $0.time < $1.time }
    }

    func tempSamples(_ r: DateInterval) -> [TempSample] {
        temperature.filter { r.contains(Date(timeIntervalSince1970: Double($0.key))) }
            .map { TempSample(time: Date(timeIntervalSince1970: Double($0.key)), celsius: $0.value) }
            .sorted { $0.time < $1.time }
    }

    func sleepSession(wakeDay d: Date, calendar: Calendar = RingClock().calendar) -> SleepSession? {
        sleep[Self.dayKey(d, calendar: calendar)]
    }

    var isEmpty: Bool {
        hr.isEmpty && activity.isEmpty && spo2.isEmpty && stress.isEmpty && hrv.isEmpty && sleep.isEmpty && temperature.isEmpty
    }
}
