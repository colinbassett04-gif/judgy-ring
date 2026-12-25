import Foundation

// Colmi R0x ring protocol (R02/R03/R06/R09/R10 family).
//
// Sources this is based on:
//  - Gadgetbridge's Colmi R0x support (explicitly lists the R09)
//  - tahnok/colmi_r02_client (Python) and its packet captures
//
// Every "normal" packet is exactly 16 bytes: [command, 14 bytes payload, checksum],
// where checksum = (sum of the first 15 bytes) & 0xFF.
// "Big data" requests (sleep, SpO2 history) go to a second service and are NOT padded.

enum RingUUID {
    // Nordic-UART-like service used for nearly everything
    static let uartService   = "6E40FFF0-B5A3-F393-E0A9-E50E24DCCA9E"
    static let uartWrite     = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"
    static let uartNotify    = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"
    // "V2" service used for big-data transfers (sleep, SpO2 history)
    static let v2Service     = "DE5BF728-D711-4E47-AF26-65E3012A5DC7"
    static let v2Write       = "DE5BF72A-D711-4E47-AF26-65E3012A5DC7"
    static let v2Notify      = "DE5BF729-D711-4E47-AF26-65E3012A5DC7"
    // Standard device information service
    static let deviceInfo    = "180A"
    static let firmwareRev   = "2A26"
    static let hardwareRev   = "2A27"
}

enum Cmd {
    static let setTime: UInt8        = 0x01
    static let battery: UInt8        = 0x03
    static let phoneName: UInt8      = 0x04
    static let powerOff: UInt8       = 0x08
    static let userPrefs: UInt8      = 0x0A
    static let blink: UInt8          = 0x10
    static let hrHistory: UInt8      = 0x15
    static let hrPref: UInt8         = 0x16
    static let realtimeHRKick: UInt8 = 0x1E
    static let goals: UInt8          = 0x21
    static let spo2Pref: UInt8       = 0x2C
    static let packetSize: UInt8     = 0x2F
    static let stressPref: UInt8     = 0x36
    static let stressHistory: UInt8  = 0x37
    static let hrvPref: UInt8        = 0x38
    static let hrvHistory: UInt8     = 0x39
    static let tempPref: UInt8       = 0x3A
    static let activity: UInt8       = 0x43
    static let findDevice: UInt8     = 0x50
    static let realtime: UInt8       = 0x69
    static let realtimeStop: UInt8   = 0x6A
    static let notify: UInt8         = 0x73
    static let bigData: UInt8        = 0xBC
}

enum PrefOp {
    static let read: UInt8 = 0x01
    static let write: UInt8 = 0x02
}

enum BigDataType {
    static let temperature: UInt8 = 0x25
    static let sleep: UInt8 = 0x27
    static let spo2: UInt8 = 0x2A
}

enum RingNotification {
    static let newHR: UInt8 = 0x01
    static let newSpO2: UInt8 = 0x03
    static let newSteps: UInt8 = 0x04
    static let battery: UInt8 = 0x0C
    static let liveActivity: UInt8 = 0x12
}

enum RealtimeKind: UInt8, CaseIterable, Codable, Sendable {
    case heartRate = 1
    case spo2 = 3
    case hrv = 10

    var label: String {
        switch self {
        case .heartRate: return "Heart rate"
        case .spo2: return "Blood oxygen"
        case .hrv: return "HRV"
        }
    }
    var unit: String {
        switch self {
        case .heartRate: return "bpm"
        case .spo2: return "%"
        case .hrv: return "ms"
        }
    }
}

enum Packet {
    static func checksum(_ bytes: [UInt8]) -> UInt8 {
        UInt8(bytes.reduce(0) { ($0 + Int($1)) } & 0xFF)
    }

    /// Builds a 16-byte packet: command + payload (max 14 bytes) + checksum.
    static func make(_ command: UInt8, _ payload: [UInt8] = []) -> Data {
        precondition(payload.count <= 14, "payload too long")
        var p = [UInt8](repeating: 0, count: 16)
        p[0] = command
        for (i, b) in payload.enumerated() { p[i + 1] = b }
        p[15] = checksum(Array(p[0..<15]))
        return Data(p)
    }

    static func isValid(_ p: [UInt8]) -> Bool {
        p.count == 16 && checksum(Array(p[0..<15])) == p[15]
    }

    static func bcd(_ v: Int) -> UInt8 {
        let v = max(0, min(99, v))
        return UInt8(((v / 10) << 4) | (v % 10))
    }

    static func fromBCD(_ b: UInt8) -> Int {
        Int((b >> 4) & 0x0F) * 10 + Int(b & 0x0F)
    }

    static func u16le(_ p: [UInt8], _ i: Int) -> Int {
        guard i + 1 < p.count else { return 0 }
        return Int(p[i]) | (Int(p[i + 1]) << 8)
    }

    static func u32le(_ p: [UInt8], _ i: Int) -> UInt32 {
        guard i + 3 < p.count else { return 0 }
        return UInt32(p[i]) | (UInt32(p[i + 1]) << 8) | (UInt32(p[i + 2]) << 16) | (UInt32(p[i + 3]) << 24)
    }

    static func le32(_ v: UInt32) -> [UInt8] {
        [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)]
    }

    static func hex(_ d: Data) -> String {
        d.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

/// The ring keeps a naive local clock (we set it to the phone's local time,
/// like Gadgetbridge does). All day-based requests are expressed in that clock.
struct RingClock: Sendable {
    var calendar: Calendar

    init(timeZone: TimeZone = .current) {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        calendar = c
    }

    func startOfDay(daysAgo: Int, now: Date = Date()) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
    }

    /// Local wall-clock time expressed as if it were UTC seconds. That's how the
    /// ring wants the heart-rate history day start.
    func ringEpoch(_ date: Date) -> UInt32 {
        let offset = calendar.timeZone.secondsFromGMT(for: date)
        return UInt32(max(0, Int(date.timeIntervalSince1970) + offset))
    }
}

enum RingCommands {
    static func setTime(_ date: Date, clock: RingClock = RingClock()) -> Data {
        let c = clock.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return Packet.make(Cmd.setTime, [
            Packet.bcd((c.year ?? 2000) % 100),
            Packet.bcd(c.month ?? 1),
            Packet.bcd(c.day ?? 1),
            Packet.bcd(c.hour ?? 0),
            Packet.bcd(c.minute ?? 0),
            Packet.bcd(c.second ?? 0),
            0x01 // language: English
        ])
    }

    static let battery = Packet.make(Cmd.battery)
    static let phoneName = Packet.make(Cmd.phoneName, [0x02, 0x0A, 0x4A, 0x44]) // "JD"
    static let blink = Packet.make(Cmd.blink)
    static let findDevice = Packet.make(Cmd.findDevice, [0x55, 0xAA])

    static func heartRateHistory(dayStart: Date, clock: RingClock = RingClock()) -> Data {
        Packet.make(Cmd.hrHistory, Packet.le32(clock.ringEpoch(dayStart)))
    }

    static func activityHistory(daysAgo: Int) -> Data {
        Packet.make(Cmd.activity, [UInt8(clamping: daysAgo), 0x0F, 0x00, 0x5F, 0x01])
    }

    /// Stress history: only "today" is known to work reliably.
    static let stressHistory = Packet.make(Cmd.stressHistory)

    static func hrvHistory(daysAgo: Int) -> Data {
        Packet.make(Cmd.hrvHistory, Packet.le32(UInt32(clamping: daysAgo)))
    }

    /// Big-data requests are raw 7-byte writes to the V2 characteristic.
    static func bigData(_ type: UInt8) -> Data {
        Data([Cmd.bigData, type, 0x01, 0x00, 0xFF, 0x00, 0xFF])
    }

    static func readPref(_ cmd: UInt8) -> Data { Packet.make(cmd, [PrefOp.read]) }

    /// Skin-temperature history uses its own request parameters (per current Gadgetbridge).
    static let temperatureHistory = Data([Cmd.bigData, BigDataType.temperature, 0x01, 0x00, 0x3E, 0x81, 0x02])

    /// Temperature setting has an extra 0x03 sub-byte before the read/write op.
    static let readTempPref = Packet.make(Cmd.tempPref, [0x03, PrefOp.read])
    static func writeTempPref(enabled: Bool) -> Data {
        Packet.make(Cmd.tempPref, [0x03, PrefOp.write, enabled ? 0x01 : 0x00])
    }

    /// Heart-rate logging: interval in minutes (5...60). 0 disables.
    static func writeHRPref(intervalMinutes: Int) -> Data {
        let mins = max(0, min(60, intervalMinutes))
        return Packet.make(Cmd.hrPref, [PrefOp.write, mins > 0 ? 0x01 : 0x02, UInt8(mins)])
    }

    static func writeTogglePref(_ cmd: UInt8, enabled: Bool) -> Data {
        Packet.make(cmd, [PrefOp.write, enabled ? 0x01 : 0x00])
    }

    /// Body profile helps the ring estimate distance and calories.
    static func userPrefs(metric: Bool, sex: BiologicalSex, age: Int, heightCm: Int, weightKg: Int) -> Data {
        Packet.make(Cmd.userPrefs, [
            PrefOp.write,
            0x00,                     // 24h clock
            metric ? 0x00 : 0x01,
            sex.ringValue,
            UInt8(clamping: age),
            UInt8(clamping: heightCm),
            UInt8(clamping: weightKg),
            0x00, 0x00, 0x00
        ])
    }

    static func realtimeStart(_ kind: RealtimeKind) -> Data {
        Packet.make(Cmd.realtime, [kind.rawValue, 0x01])
    }

    static func realtimeContinue(_ kind: RealtimeKind) -> Data {
        Packet.make(Cmd.realtime, [kind.rawValue, 0x03])
    }

    static func realtimeStop(_ kind: RealtimeKind) -> Data {
        Packet.make(Cmd.realtimeStop, [kind.rawValue, 0x00, 0x00])
    }
}

enum BiologicalSex: String, Codable, CaseIterable, Sendable {
    case male, female, other
    var ringValue: UInt8 {
        switch self {
        case .male: return 0x00
        case .female: return 0x01
        case .other: return 0x02
        }
    }
}
