import Foundation

struct DayStats: Sendable {
    var day: Date
    var steps = 0
    var kcal = 0.0
    var meters = 0
    var activity: [ActivitySlot] = []

    var hr: [HRSample] = []
    var hrMin: Int?
    var hrMax: Int?
    var hrAvg: Int?
    var restingHR: Int?
    var latestHR: HRSample?

    var sleep: SleepSession?
    var sleepHR: [HRSample] = []

    var spo2: [Spo2Sample] = []
    var spo2Avg: Double?
    var spo2Low: Int?
    var sleepSpo2Avg: Double?

    var stress: [ValueSample] = []
    var stressAvg: Int?
    var latestStress: ValueSample?

    var hrv: [ValueSample] = []
    var hrvAvg: Int?
    var sleepHRVAvg: Int?

    var temp: [TempSample] = []
    /// Average skin temperature while asleep (most stable reading), else the day average
    var nightTemp: Double?

    var hasAnyData: Bool {
        steps > 0 || !hr.isEmpty || sleep != nil || !spo2.isEmpty || !stress.isEmpty || !hrv.isEmpty || !temp.isEmpty
    }
}

struct Baselines: Sendable {
    var restingHR: Double?
    var steps: Double?
    var sleepMinutes: Double?
    var hrv: Double?
    var stress: Double?
    var temp: Double?
    var days = 0
}

enum Insights {
    static func dayInterval(_ day: Date, calendar: Calendar) -> DateInterval {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        return DateInterval(start: start, end: end.addingTimeInterval(-0.001))
    }

    static func stats(for day: Date, data: Dataset, calendar: Calendar = RingClock().calendar) -> DayStats {
        let r = dayInterval(day, calendar: calendar)
        var s = DayStats(day: r.start)

        s.activity = data.activitySlots(r)
        s.steps = s.activity.reduce(0) { $0 + $1.steps }
        s.kcal = s.activity.reduce(0) { $0 + $1.kcal }
        s.meters = s.activity.reduce(0) { $0 + $1.meters }

        s.hr = data.hrSamples(r)
        let bpms = s.hr.map(\.bpm)
        s.hrMin = bpms.min()
        s.hrMax = bpms.max()
        s.hrAvg = mean(bpms).map { Int($0.rounded()) }
        s.latestHR = s.hr.last

        s.sleep = data.sleepSession(wakeDay: day, calendar: calendar)
        if let sl = s.sleep {
            let window = DateInterval(start: sl.start, end: max(sl.start, sl.end))
            s.sleepHR = data.hrSamples(window)
            s.sleepSpo2Avg = mean(data.spo2Samples(window).map(\.avg))
            s.sleepHRVAvg = mean(data.values(data.hrv, window).map(\.value)).map { Int($0.rounded()) }
        }
        s.restingHR = restingHR(sleepHR: s.sleepHR, dayHR: s.hr)

        s.spo2 = data.spo2Samples(r)
        s.spo2Avg = mean(s.spo2.map(\.avg))
        s.spo2Low = s.spo2.map(\.min).min()

        s.stress = data.values(data.stress, r)
        s.stressAvg = mean(s.stress.map(\.value)).map { Int($0.rounded()) }
        s.latestStress = s.stress.last

        s.hrv = data.values(data.hrv, r)
        s.hrvAvg = mean(s.hrv.map(\.value)).map { Int($0.rounded()) }

        s.temp = data.tempSamples(r)
        if let sl = s.sleep {
            s.nightTemp = mean(data.tempSamples(DateInterval(start: sl.start, end: max(sl.start, sl.end))).map(\.celsius))
        }
        if s.nightTemp == nil { s.nightTemp = mean(s.temp.map(\.celsius)) }
        return s
    }

    /// Resting HR: lowest 15-minute rolling average while asleep. Falls back to the
    /// 10th percentile of the day's readings when there's no sleep data.
    static func restingHR(sleepHR: [HRSample], dayHR: [HRSample]) -> Int? {
        if sleepHR.count >= 3 {
            var best = Double.greatestFiniteMagnitude
            for i in 0...(sleepHR.count - 3) {
                let w = sleepHR[i..<(i + 3)]
                // only count windows of consecutive-ish readings (within 20 min)
                guard let a = w.first?.time, let b = w.last?.time, b.timeIntervalSince(a) <= 20 * 60 else { continue }
                best = min(best, Double(w.reduce(0) { $0 + $1.bpm }) / 3)
            }
            if best < .greatestFiniteMagnitude { return Int(best.rounded()) }
        }
        let sorted = dayHR.map(\.bpm).sorted()
        guard sorted.count >= 6 else { return nil }
        return sorted[Int(Double(sorted.count - 1) * 0.1)]
    }

    static func baselines(before day: Date, days: Int = 14, data: Dataset, calendar: Calendar = RingClock().calendar) -> Baselines {
        var rhr: [Double] = [], steps: [Double] = [], sleep: [Double] = [], hrv: [Double] = [], stress: [Double] = [], temp: [Double] = []
        var counted = 0
        for i in 1...max(1, days) {
            guard let d = calendar.date(byAdding: .day, value: -i, to: calendar.startOfDay(for: day)) else { continue }
            let s = stats(for: d, data: data, calendar: calendar)
            guard s.hasAnyData else { continue }
            counted += 1
            if let v = s.restingHR { rhr.append(Double(v)) }
            if s.steps > 0 { steps.append(Double(s.steps)) }
            if let sl = s.sleep { sleep.append(Double(sl.asleepMinutes)) }
            if let v = s.sleepHRVAvg ?? s.hrvAvg { hrv.append(Double(v)) }
            if let v = s.stressAvg { stress.append(Double(v)) }
            if let v = s.nightTemp { temp.append(v) }
        }
        return Baselines(restingHR: mean(rhr), steps: mean(steps), sleepMinutes: mean(sleep), hrv: mean(hrv), stress: mean(stress), temp: mean(temp), days: counted)
    }

    /// How many steps "should" exist by now, assuming a 7am-10pm waking day.
    static func expectedStepsSoFar(goal: Int, now: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let minutes = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        let frac = min(1, max(0, (minutes - 7 * 60) / (15 * 60)))
        return Int(Double(goal) * frac)
    }

    struct Score: Sendable {
        var total: Int
        var sleep: Int
        var moves: Int
        var heart: Int
        var chill: Int
    }

    /// The Judgment Score: 0-100. Sleep 35, steps 30, resting HR 15, stress 20.
    static func score(_ s: DayStats, baseline: Baselines, stepGoal: Int, sleepGoalMinutes: Int, isToday: Bool, now: Date, calendar: Calendar) -> Score {
        func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

        var sleepPts = 17.0
        if let sl = s.sleep {
            sleepPts = 35 * (0.8 * clamp(Double(sl.asleepMinutes) / Double(max(60, sleepGoalMinutes))) + 0.2 * sl.efficiency)
        }

        let goal = isToday ? max(500, expectedStepsSoFar(goal: stepGoal, now: now, calendar: calendar)) : stepGoal
        let movePts = 30 * clamp(Double(s.steps) / Double(max(1, goal)))

        var heartPts = 10.0
        if let r = s.restingHR, let b = baseline.restingHR {
            heartPts = 15 * clamp(1 - (Double(r) - b) / 10)
        } else if let r = s.restingHR {
            heartPts = 15 * clamp(1 - (Double(r) - 55) / 40)
        }

        var chillPts = 12.0
        if let st = s.stressAvg {
            chillPts = 20 * clamp(1 - (Double(st) - 20) / 60)
        }

        let total = Int((sleepPts + movePts + heartPts + chillPts).rounded())
        return Score(total: min(100, max(0, total)), sleep: Int(sleepPts.rounded()), moves: Int(movePts.rounded()), heart: Int(heartPts.rounded()), chill: Int(chillPts.rounded()))
    }

    static func mean<T: BinaryInteger>(_ xs: [T]) -> Double? {
        xs.isEmpty ? nil : Double(xs.reduce(0, +)) / Double(xs.count)
    }

    static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    static func stressLabel(_ v: Int) -> String {
        switch v {
        case ..<30: return "Relaxed"
        case 30..<60: return "Normal"
        case 60..<80: return "Medium"
        default: return "High"
        }
    }

    static func formatMinutes(_ m: Int) -> String {
        "\(m / 60)h \(String(format: "%02d", m % 60))m"
    }
}
