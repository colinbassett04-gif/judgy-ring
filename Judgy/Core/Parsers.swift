import Foundation

enum FeedResult: Equatable, Sendable {
    case more
    case done
    case empty
}

// MARK: - Heart rate history (0x15)
//
// Packet 0: [0x15, 0x00, packetCount, slotMinutes, ...]
// Packet 1: [0x15, 0x01, ts0, ts1, ts2, ts3, 9 x bpm, crc]
// Packet n: [0x15, n, 13 x bpm, crc]
// A 0 bpm means "no reading in this slot". 0xFF in byte 1 means "no data".

final class HRHistoryAssembler {
    let dayStart: Date
    let now: Date
    let calendar: Calendar
    private(set) var total = 0
    private(set) var slotMinutes = 5
    private var raw: [Int: Int] = [:]

    init(dayStart: Date, now: Date = Date(), calendar: Calendar = RingClock().calendar) {
        self.dayStart = dayStart
        self.now = now
        self.calendar = calendar
    }

    func feed(_ p: [UInt8]) -> FeedResult {
        guard p.count >= 15, p[0] == Cmd.hrHistory else { return .more }
        let sub = Int(p[1])
        if sub == 0xFF { return .empty }
        if sub == 0 {
            total = Int(p[2])
            let r = Int(p[3])
            let capacity = 9 + max(0, total - 2) * 13
            if r > 0, r <= 60, 1440 / r <= capacity { slotMinutes = r }
            return total <= 1 ? .empty : .more
        }
        if sub == 1 {
            for i in 0..<9 { raw[i] = Int(p[6 + i]) }
        } else {
            let base = 9 + (sub - 2) * 13
            for i in 0..<13 { raw[base + i] = Int(p[2 + i]) }
        }
        if total > 0, sub >= total - 1 { return .done }
        return .more
    }

    var samples: [HRSample] {
        let slotsPerDay = 1440 / slotMinutes
        return raw.keys.sorted().compactMap { slot in
            guard slot < slotsPerDay, let bpm = raw[slot], bpm > 0 else { return nil }
            guard let t = calendar.date(byAdding: .minute, value: slot * slotMinutes, to: dayStart), t <= now else { return nil }
            return HRSample(time: t, bpm: bpm)
        }
    }
}

// MARK: - Activity history (0x43)
//
// Header: [0x43, 0xF0, ?, newCalorieProtocol(1), ...]
// Data:   [0x43, YY(bcd), MM(bcd), DD(bcd), quarterOfDay, index, count, calLo, calHi, stepsLo, stepsHi, mLo, mHi, ...]

final class ActivityAssembler {
    let calendar: Calendar
    private(set) var newCalorieProtocol = false
    private(set) var slots: [ActivitySlot] = []
    private var sawHeader = false

    init(calendar: Calendar = RingClock().calendar) {
        self.calendar = calendar
    }

    func feed(_ p: [UInt8]) -> FeedResult {
        guard p.count >= 15, p[0] == Cmd.activity else { return .more }
        if p[1] == 0xFF, slots.isEmpty { return .empty }
        if p[1] == 0xF0 {
            sawHeader = true
            newCalorieProtocol = p[3] == 1
            return .more
        }
        var dc = DateComponents()
        dc.year = 2000 + Packet.fromBCD(p[1])
        dc.month = Packet.fromBCD(p[2])
        dc.day = Packet.fromBCD(p[3])
        let quarter = Int(p[4])
        let index = Int(p[5])
        let count = Int(p[6])
        if let day = calendar.date(from: dc),
           quarter < 96,
           let t = calendar.date(byAdding: .minute, value: quarter * 15, to: day) {
            let rawCal = Double(Packet.u16le(p, 7))
            let kcal = (newCalorieProtocol ? rawCal * 10 : rawCal) / 1000
            slots.append(ActivitySlot(time: t, steps: Packet.u16le(p, 9), kcal: kcal, meters: Packet.u16le(p, 11)))
        }
        return index >= count - 1 ? .done : .more
    }
}

// MARK: - Stress (0x37) and HRV (0x39) history: 30-minute slots
//
// Packet 0: [cmd, 0x00, packetCount?, ...]
// Packet 1: [cmd, 0x01, ?, 12 x value, crc]
// Packet n: [cmd, n, 13 x value, crc]

final class HalfHourAssembler {
    let command: UInt8
    let dayStart: Date
    let now: Date
    let calendar: Calendar
    private(set) var total = 0
    private(set) var samples: [ValueSample] = []

    init(command: UInt8, dayStart: Date, now: Date = Date(), calendar: Calendar = RingClock().calendar) {
        self.command = command
        self.dayStart = dayStart
        self.now = now
        self.calendar = calendar
    }

    func feed(_ p: [UInt8]) -> FeedResult {
        guard p.count >= 15, p[0] == command else { return .more }
        let sub = Int(p[1])
        if sub == 0xFF { return .empty }
        if sub == 0 {
            total = Int(p[2])
            return .more
        }
        let start = sub == 1 ? 3 : 2
        let previous = sub == 1 ? 0 : 12 + (sub - 2) * 13
        for i in start..<15 {
            let v = Int(p[i])
            guard v != 0 else { continue }
            let slot = previous + (i - start)
            guard slot < 48, let t = calendar.date(byAdding: .minute, value: slot * 30, to: dayStart), t <= now else { continue }
            samples.append(ValueSample(time: t, value: v))
        }
        if sub >= 4 { return .done }
        if total > 1, sub >= total - 1 { return .done }
        return .more
    }
}

// MARK: - Big data (V2 service): sleep and SpO2
//
// [0xBC, type, lenLo, lenHi, ?, ?, payload(len)...] possibly split over several notifications.

final class BigDataAssembler {
    private(set) var buffer: [UInt8] = []

    func reset() { buffer = [] }

    /// Returns a complete big-data frame once all chunks have arrived.
    func feed(_ chunk: [UInt8]) -> [UInt8]? {
        if buffer.isEmpty {
            guard chunk.first == Cmd.bigData else { return nil }
        }
        buffer += chunk
        guard buffer.count >= 4 else { return nil }
        let len = Packet.u16le(buffer, 2)
        if buffer.count >= len + 6 {
            let out = buffer
            buffer = []
            return out
        }
        return nil
    }
}

enum BigDataParser {
    /// SpO2: payload is per day: [daysAgo, 24 x (min, max)] until daysAgo == 0.
    static func spo2(_ d: [UInt8], clock: RingClock = RingClock(), now: Date = Date()) -> [Spo2Sample] {
        guard d.count >= 7, d[0] == Cmd.bigData, d[1] == BigDataType.spo2 else { return [] }
        let len = Packet.u16le(d, 2)
        var idx = 6
        var daysAgo = -1
        var out: [Spo2Sample] = []
        outer: while daysAgo != 0, idx - 6 < len, idx < d.count {
            daysAgo = Int(d[idx])
            idx += 1
            let day = clock.startOfDay(daysAgo: daysAgo, now: now)
            for hour in 0..<24 {
                guard idx + 1 < d.count else { break outer }
                let mn = Int(d[idx]), mx = Int(d[idx + 1])
                idx += 2
                if mn > 0, mx > 0,
                   let t = clock.calendar.date(byAdding: .hour, value: hour, to: day), t <= now {
                    out.append(Spo2Sample(time: t, min: min(mn, mx), max: max(mn, mx)))
                }
                if idx - 6 >= len { break }
            }
        }
        return out
    }

    /// Skin temperature: per day [daysAgo, ?, 24 x (value at :00, value at :30)], °C = raw / 10 + 20.
    static func temperature(_ d: [UInt8], clock: RingClock = RingClock(), now: Date = Date()) -> [TempSample] {
        guard d.count >= 7, d[0] == Cmd.bigData, d[1] == BigDataType.temperature else { return [] }
        let len = Packet.u16le(d, 2)
        guard len >= 50 else { return [] }
        var idx = 6
        var daysAgo = -1
        var out: [TempSample] = []
        outer: while daysAgo != 0, idx - 6 < len, idx + 1 < d.count {
            daysAgo = Int(d[idx])
            idx += 2 // day number + one unknown byte (observed 0x1E)
            let day = clock.startOfDay(daysAgo: daysAgo, now: now)
            for hour in 0..<24 {
                guard idx + 1 < d.count else { break outer }
                for (half, raw) in [(0, d[idx]), (1, d[idx + 1])] where raw > 0 {
                    if let t = clock.calendar.date(byAdding: .minute, value: hour * 60 + half * 30, to: day), t <= now {
                        out.append(TempSample(time: t, celsius: Double(raw) / 10 + 20))
                    }
                }
                idx += 2
                if idx - 6 >= len { break }
            }
        }
        return out
    }

    /// Sleep: [daysInPacket] then per day:
    /// [daysAgo, dayBytes, startMinLo, startMinHi, endMinLo, endMinHi, (stage, minutes)...]
    /// Start/end are minutes after midnight; start > end means it began the previous evening.
    static func sleep(_ d: [UInt8], clock: RingClock = RingClock(), now: Date = Date()) -> [SleepSession] {
        guard d.count >= 7, d[0] == Cmd.bigData, d[1] == BigDataType.sleep else { return [] }
        let len = Packet.u16le(d, 2)
        guard len >= 2 else { return [] }
        let days = Int(d[6])
        var idx = 7
        var out: [SleepSession] = []
        let cal = clock.calendar
        for _ in 0..<days {
            guard idx + 5 < d.count else { break }
            let daysAgo = Int(d[idx])
            let dayBytes = Int(d[idx + 1])
            let startMin = Packet.u16le(d, idx + 2)
            let endMin = Packet.u16le(d, idx + 4)
            idx += 6
            let midnight = clock.startOfDay(daysAgo: daysAgo, now: now)
            let startOffset = startMin > endMin ? startMin - 1440 : startMin
            guard let start = cal.date(byAdding: .minute, value: startOffset, to: midnight),
                  let end = cal.date(byAdding: .minute, value: endMin, to: midnight) else { break }
            var cursor = start
            var segments: [SleepSegment] = []
            var j = 4
            while j < dayBytes {
                guard idx + 1 < d.count else { break }
                let stageRaw = Int(d[idx])
                let minutes = Int(d[idx + 1])
                if minutes > 0 {
                    if let stage = SleepStage(rawValue: stageRaw) {
                        segments.append(SleepSegment(start: cursor, minutes: minutes, stage: stage))
                    }
                    cursor = cursor.addingTimeInterval(Double(minutes) * 60)
                }
                idx += 2
                j += 2
            }
            if end > start, !segments.isEmpty {
                out.append(SleepSession(start: start, end: end, segments: segments))
            }
        }
        return out
    }
}

// MARK: - Small single-packet responses

enum SimpleParser {
    static func battery(_ p: [UInt8]) -> BatteryInfo? {
        guard p.count >= 3, p[0] == Cmd.battery else { return nil }
        return BatteryInfo(level: Int(p[1]), charging: p[2] == 1)
    }

    static func realtime(_ p: [UInt8]) -> RealtimeEvent? {
        guard p.count >= 4, p[0] == Cmd.realtime, let kind = RealtimeKind(rawValue: p[1]) else { return nil }
        switch p[2] {
        case 0: return p[3] > 0 ? .value(kind, Int(p[3])) : .measuring(kind)
        case 1: return .notWorn(kind)
        case 2: return .measuring(kind)
        default: return .error(kind, Int(p[2]))
        }
    }

    /// 0x73 notifications pushed by the ring on its own
    enum Push: Equatable {
        case newData
        case battery(BatteryInfo)
        case live(LiveActivity)
        case other(UInt8)
    }

    static func push(_ p: [UInt8]) -> Push? {
        guard p.count >= 12, p[0] == Cmd.notify else { return nil }
        switch p[1] {
        case RingNotification.newHR, RingNotification.newSpO2, RingNotification.newSteps:
            return .newData
        case RingNotification.battery:
            return .battery(BatteryInfo(level: Int(p[2]), charging: p[3] == 1))
        case RingNotification.liveActivity:
            let steps = (Int(p[2]) << 16) | (Int(p[3]) << 8) | Int(p[4])
            let cal = (Int(p[5]) << 16) | (Int(p[6]) << 8) | Int(p[7])
            let meters = (Int(p[8]) << 16) | (Int(p[9]) << 8) | Int(p[10])
            return .live(LiveActivity(steps: steps, kcal: Double(cal) / 10, meters: meters))
        default:
            return .other(p[1])
        }
    }

    /// Preference read responses: [cmd, 0x01, enabled, value...]. Write acks have 0x02 and are ignored.
    static func pref(_ p: [UInt8], into prefs: inout RingPrefs) -> Bool {
        if p.count >= 4, p[0] == Cmd.tempPref {
            // [0x3A, 0x03, op, enabled]
            guard p[1] == 0x03, p[2] != PrefOp.write else { return false }
            prefs.temp = p[3] == 1
            return true
        }
        guard p.count >= 4, p[1] == PrefOp.read else { return false }
        switch p[0] {
        case Cmd.hrPref:
            prefs.hrEnabled = p[2] == 1
            prefs.hrInterval = Int(p[3])
        case Cmd.spo2Pref: prefs.spo2 = p[2] == 1
        case Cmd.stressPref: prefs.stress = p[2] == 1
        case Cmd.hrvPref: prefs.hrv = p[2] == 1
        default: return false
        }
        return true
    }
}
