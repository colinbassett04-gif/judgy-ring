import Foundation
import CoreBluetooth
import Combine

/// Talks to the ring over Bluetooth LE: scanning, connecting, syncing history,
/// live measurements and ring settings. Everything runs on the main queue.
@MainActor
final class RingManager: NSObject, ObservableObject {
    enum Phase: Equatable {
        case bluetoothOff, unauthorized, idle, scanning, connecting, connected, syncing
    }

    struct Discovered: Identifiable, Hashable {
        let id: UUID
        var name: String
        var rssi: Int
        var likelyRing: Bool
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var discovered: [Discovered] = []
    @Published private(set) var battery: BatteryInfo?
    @Published private(set) var liveActivity: LiveActivity?
    @Published private(set) var prefs = RingPrefs()
    @Published private(set) var syncStatus: String?
    @Published private(set) var syncProgress: Double = 0
    @Published private(set) var lastSync: Date?
    @Published private(set) var firmware: String?
    @Published private(set) var hardware: String?
    @Published private(set) var ringName: String?
    @Published private(set) var hasBigDataService = false
    @Published var lastError: String?

    let store: DataStore
    let log = PacketLog()

    var isReady: Bool { (phase == .connected || phase == .syncing) && uartWrite != nil }
    var savedRingID: UUID? { UserDefaults.standard.string(forKey: Keys.ringID).flatMap(UUID.init(uuidString:)) }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var seen: [UUID: CBPeripheral] = [:]
    private var uartWrite: CBCharacteristic?
    private var v2Write: CBCharacteristic?
    private var readyScheduled = false
    private var userDisconnected = false
    private var pending: Pending?
    private let bigData = BigDataAssembler()
    private var realtimeHandler: ((RealtimeEvent) -> Void)?
    private var realtimeKind: RealtimeKind?
    private var keepAlive: Task<Void, Never>?
    private var quickSyncTask: Task<Void, Never>?

    private final class Pending {
        let id = UUID()
        let cmd: UInt8
        let sub: UInt8?
        let feed: ([UInt8]) -> FeedResult
        let continuation: CheckedContinuation<FeedResult?, Never>
        var lastActivity = Date()
        init(cmd: UInt8, sub: UInt8?, feed: @escaping ([UInt8]) -> FeedResult, continuation: CheckedContinuation<FeedResult?, Never>) {
            self.cmd = cmd; self.sub = sub; self.feed = feed; self.continuation = continuation
        }
    }

    init(store: DataStore) {
        self.store = store
        super.init()
        lastSync = UserDefaults.standard.object(forKey: Keys.lastSync) as? Date
        ringName = UserDefaults.standard.string(forKey: Keys.ringName)
        central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: true])
    }

    // MARK: - Scanning & connecting

    func startScan() {
        guard central.state == .poweredOn else { return }
        discovered = []
        phase = .scanning
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        log.note("scan started")
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard let self, self.phase == .scanning else { return }
            self.stopScan()
        }
    }

    func stopScan() {
        central.stopScan()
        if phase == .scanning { phase = .idle }
    }

    func connect(_ id: UUID) {
        stopScan()
        guard let p = seen[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else {
            lastError = "Can't find that ring anymore. Scan again?"
            return
        }
        UserDefaults.standard.set(id.uuidString, forKey: Keys.ringID)
        if let n = p.name {
            UserDefaults.standard.set(n, forKey: Keys.ringName)
            ringName = n
        }
        connect(peripheral: p)
    }

    private func connect(peripheral p: CBPeripheral) {
        userDisconnected = false
        peripheral = p
        p.delegate = self
        phase = .connecting
        log.note("connecting to \(p.name ?? p.identifier.uuidString)")
        // No timeout: iOS keeps this pending and connects whenever the ring is in range.
        central.connect(p, options: nil)
    }

    func reconnectSaved() {
        guard central.state == .poweredOn, let id = savedRingID, !isReady, phase != .connecting else { return }
        if let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            connect(peripheral: p)
        }
    }

    func disconnect() {
        userDisconnected = true
        if let p = peripheral { central.cancelPeripheralConnection(p) }
    }

    func forgetRing() {
        disconnect()
        UserDefaults.standard.removeObject(forKey: Keys.ringID)
        UserDefaults.standard.removeObject(forKey: Keys.ringName)
        ringName = nil
        peripheral = nil
        battery = nil
        firmware = nil
        hardware = nil
        phase = .idle
    }

    // MARK: - Writing

    private func write(_ data: Data, v2: Bool = false) {
        guard let p = peripheral, let c = v2 ? v2Write : uartWrite else { return }
        let type: CBCharacteristicWriteType = c.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(data, for: c, type: type)
        log.add(v2 ? .v2tx : .tx, data)
    }

    /// Send a request and wait until the matching response has fully arrived
    /// (feed returns .done/.empty) or the ring goes quiet for `timeout` seconds (returns nil).
    private func transact(_ data: Data, v2: Bool = false, expect cmd: UInt8, sub: UInt8? = nil,
                          timeout: TimeInterval = 4, feed: @escaping ([UInt8]) -> FeedResult) async -> FeedResult? {
        guard isReady else { return nil }
        if v2 && v2Write == nil { return nil }
        if pending != nil { finishPending(nil) }
        return await withCheckedContinuation { (cont: CheckedContinuation<FeedResult?, Never>) in
            let p = Pending(cmd: cmd, sub: sub, feed: feed, continuation: cont)
            pending = p
            write(data, v2: v2)
            Task { [weak self] in
                while true {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard let self, let cur = self.pending, cur.id == p.id else { return }
                    if Date().timeIntervalSince(cur.lastActivity) > timeout {
                        self.log.note("timeout waiting for 0x\(String(format: "%02X", cmd))")
                        self.finishPending(nil)
                        return
                    }
                }
            }
        }
    }

    private func finishPending(_ r: FeedResult?) {
        guard let p = pending else { return }
        pending = nil
        p.continuation.resume(returning: r)
    }

    // MARK: - After connecting

    private func ringIsReady() {
        guard uartWrite != nil else { return }
        phase = .connected
        log.note("ready (big-data service: \(v2Write != nil ? "yes" : "no"))")
        write(RingCommands.phoneName)
        write(RingCommands.setTime(Date()))
        if let prefsPacket = AppSettings.userPrefsPacket { write(prefsPacket) }
        write(RingCommands.battery)
        applyTrackingSettings()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard let self, self.isReady else { return }
            let stale = (self.lastSync.map { Date().timeIntervalSince($0) } ?? .infinity) > 5 * 60
            if stale { await self.sync() }
        }
    }

    /// Push the tracking settings from the app to the ring, then read them back.
    func applyTrackingSettings() {
        guard isReady else { return }
        write(RingCommands.writeHRPref(intervalMinutes: AppSettings.hrInterval))
        write(RingCommands.writeTogglePref(Cmd.spo2Pref, enabled: AppSettings.spo2AllDay))
        write(RingCommands.writeTogglePref(Cmd.stressPref, enabled: AppSettings.stressAllDay))
        write(RingCommands.writeTogglePref(Cmd.hrvPref, enabled: AppSettings.hrvAllDay))
        write(RingCommands.writeTempPref(enabled: AppSettings.tempAllDay))
        if let prefsPacket = AppSettings.userPrefsPacket { write(prefsPacket) }
        for c in [Cmd.hrPref, Cmd.spo2Pref, Cmd.stressPref, Cmd.hrvPref] { write(RingCommands.readPref(c)) }
        write(RingCommands.readTempPref)
    }

    func findRing() {
        write(RingCommands.findDevice)
    }

    func refreshBattery() {
        write(RingCommands.battery)
    }

    // MARK: - Sync

    /// How many days back to fetch. The ring keeps about a week.
    private func daysToSync(full: Bool) -> Int {
        if full { return 7 }
        guard let last = lastSync else { return 7 }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: last), to: cal.startOfDay(for: Date())).day ?? 7
        return min(7, max(2, days + 1))
    }

    func sync(full: Bool = false) async {
        guard isReady, phase != .syncing else { return }
        phase = .syncing
        syncProgress = 0
        lastError = nil
        let clock = RingClock()
        let now = Date()
        let days = daysToSync(full: full)
        let roaster = AppSettings.roaster
        let totalSteps = Double(days * 3 + 5)
        var step = 0.0
        func progress(_ what: String) {
            syncStatus = roaster.syncLine(what)
            syncProgress = min(1, step / totalSteps)
            step += 1
        }
        log.note("sync start: \(days) day(s)")
        write(RingCommands.setTime(now))

        // Steps / calories / distance
        for d in 0..<days {
            guard isReady else { break }
            progress("steps")
            let a = ActivityAssembler(calendar: clock.calendar)
            _ = await transact(RingCommands.activityHistory(daysAgo: d), expect: Cmd.activity) { a.feed($0) }
            store.update { $0.merge(activity: a.slots) }
        }

        // Heart rate (5-minute slots)
        for d in 0..<days {
            guard isReady else { break }
            progress("heart rate")
            let day = clock.startOfDay(daysAgo: d, now: now)
            let a = HRHistoryAssembler(dayStart: day, now: now, calendar: clock.calendar)
            _ = await transact(RingCommands.heartRateHistory(dayStart: day, clock: clock), expect: Cmd.hrHistory) { a.feed($0) }
            store.update { $0.merge(hr: a.samples) }
        }

        // Stress (today only; 30-minute slots)
        if isReady {
            progress("stress")
            let a = HalfHourAssembler(command: Cmd.stressHistory, dayStart: clock.startOfDay(daysAgo: 0, now: now), now: now, calendar: clock.calendar)
            _ = await transact(RingCommands.stressHistory, expect: Cmd.stressHistory) { a.feed($0) }
            store.update { $0.merge(stress: a.samples) }
        }

        // HRV (30-minute slots)
        for d in 0..<days {
            guard isReady else { break }
            progress("HRV")
            let a = HalfHourAssembler(command: Cmd.hrvHistory, dayStart: clock.startOfDay(daysAgo: d, now: now), now: now, calendar: clock.calendar)
            let r = await transact(RingCommands.hrvHistory(daysAgo: d), expect: Cmd.hrvHistory, timeout: 3) { a.feed($0) }
            store.update { $0.merge(hrv: a.samples) }
            if r == nil && d == 0 { log.note("no HRV response; skipping older days"); break }
        }

        // Big data: SpO2 and sleep (V2 service)
        if isReady, v2Write != nil {
            progress("blood oxygen")
            var spo2: [Spo2Sample] = []
            _ = await transact(RingCommands.bigData(BigDataType.spo2), v2: true, expect: Cmd.bigData, sub: BigDataType.spo2, timeout: 6) { frame in
                spo2 = BigDataParser.spo2(frame, clock: clock, now: now)
                return .done
            }
            store.update { $0.merge(spo2: spo2) }

            progress("sleep")
            var sleep: [SleepSession] = []
            _ = await transact(RingCommands.bigData(BigDataType.sleep), v2: true, expect: Cmd.bigData, sub: BigDataType.sleep, timeout: 6) { frame in
                sleep = BigDataParser.sleep(frame, clock: clock, now: now)
                return .done
            }
            store.update { $0.merge(sleep: sleep, calendar: clock.calendar) }

            // Skin temperature (R09 has the sensor; other rings just won't answer)
            progress("temperature")
            var temps: [TempSample] = []
            _ = await transact(RingCommands.temperatureHistory, v2: true, expect: Cmd.bigData, sub: BigDataType.temperature, timeout: 6) { frame in
                temps = BigDataParser.temperature(frame, clock: clock, now: now)
                return .done
            }
            store.update { $0.merge(temperature: temps) }
        }

        write(RingCommands.battery)
        store.saveNow()
        if isReady {
            lastSync = Date()
            UserDefaults.standard.set(lastSync, forKey: Keys.lastSync)
            phase = .connected
            log.note("sync finished")
        } else {
            lastError = "Ring disconnected mid-sync. Whatever we got is saved."
        }
        syncStatus = nil
        syncProgress = 1
    }

    private func scheduleQuickSync() {
        guard quickSyncTask == nil else { return }
        quickSyncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self else { return }
            self.quickSyncTask = nil
            let recent = (self.lastSync.map { Date().timeIntervalSince($0) } ?? .infinity) < 10 * 60
            if self.phase == .connected && !recent { await self.sync() }
        }
    }

    // MARK: - Live measurements

    func startRealtime(_ kind: RealtimeKind, handler: @escaping (RealtimeEvent) -> Void) {
        guard isReady, phase != .syncing else {
            handler(.error(kind, -1))
            return
        }
        realtimeKind = kind
        realtimeHandler = handler
        write(RingCommands.realtimeStart(kind))
        keepAlive?.cancel()
        keepAlive = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard let self, !Task.isCancelled, self.realtimeKind == kind else { return }
                self.write(RingCommands.realtimeContinue(kind))
            }
        }
    }

    func stopRealtime() {
        keepAlive?.cancel()
        keepAlive = nil
        if let k = realtimeKind { write(RingCommands.realtimeStop(k)) }
        realtimeKind = nil
        realtimeHandler = nil
    }

    // MARK: - Incoming packets

    fileprivate func handleUART(_ data: Data) {
        log.add(.rx, data)
        let p = [UInt8](data)
        guard let cmd = p.first else { return }

        if let pend = pending, pend.cmd == cmd, pend.sub == nil {
            pend.lastActivity = Date()
            let r = pend.feed(p)
            if r != .more { finishPending(r) }
            return
        }

        switch cmd {
        case Cmd.battery:
            if let b = SimpleParser.battery(p) { battery = b }
        case Cmd.realtime:
            if let e = SimpleParser.realtime(p) { realtimeHandler?(e) }
        case Cmd.hrPref, Cmd.spo2Pref, Cmd.stressPref, Cmd.hrvPref, Cmd.tempPref:
            var copy = prefs
            if SimpleParser.pref(p, into: &copy) { prefs = copy }
        case Cmd.notify:
            switch SimpleParser.push(p) {
            case .battery(let b): battery = b
            case .live(let a): liveActivity = a
            case .newData: scheduleQuickSync()
            default: break
            }
        default:
            break
        }
    }

    fileprivate func handleV2(_ data: Data) {
        log.add(.v2rx, data)
        pending?.lastActivity = Date()
        guard let frame = bigData.feed([UInt8](data)) else { return }
        if let pend = pending, pend.cmd == Cmd.bigData, frame.count > 1, pend.sub == frame[1] {
            let r = pend.feed(frame)
            if r != .more { finishPending(r) }
        } else {
            log.note("unexpected big-data frame type 0x\(String(format: "%02X", frame.count > 1 ? frame[1] : 0))")
        }
    }

    fileprivate func characteristicsReady() {
        guard !readyScheduled, uartWrite != nil else { return }
        readyScheduled = true
        // Give the ring a moment to settle (Gadgetbridge waits 2s too).
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.ringIsReady()
        }
    }

    fileprivate func resetConnectionState() {
        uartWrite = nil
        v2Write = nil
        readyScheduled = false
        hasBigDataService = false
        bigData.reset()
        finishPending(nil)
        stopRealtime()
    }
}

// MARK: - CBCentralManagerDelegate

extension RingManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        MainActor.assumeIsolated {
            switch state {
            case .poweredOn:
                if self.phase == .bluetoothOff || self.phase == .unauthorized { self.phase = .idle }
                self.reconnectSaved()
            case .poweredOff:
                self.resetConnectionState()
                self.phase = .bluetoothOff
            case .unauthorized:
                self.phase = .unauthorized
            default:
                break
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let rssi = RSSI.intValue
        MainActor.assumeIsolated {
            guard let name = peripheral.name ?? advName, !name.isEmpty else { return }
            let upper = name.uppercased()
            let prefixes = ["R0", "R1", "COLMI", "RING", "QRING", "YAWELL"]
            let likely = prefixes.contains { upper.hasPrefix($0) }
                || services.contains(CBUUID(string: RingUUID.uartService))
            self.seen[peripheral.identifier] = peripheral
            let item = Discovered(id: peripheral.identifier, name: name, rssi: rssi, likelyRing: likely)
            if let i = self.discovered.firstIndex(where: { $0.id == item.id }) {
                self.discovered[i] = item
            } else {
                self.discovered.append(item)
            }
            self.discovered.sort { ($0.likelyRing ? 1 : 0, $0.rssi) > ($1.likelyRing ? 1 : 0, $1.rssi) }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            self.log.note("connected")
            if let n = peripheral.name {
                self.ringName = n
                UserDefaults.standard.set(n, forKey: Keys.ringName)
            }
            peripheral.delegate = self
            peripheral.discoverServices([
                CBUUID(string: RingUUID.uartService),
                CBUUID(string: RingUUID.v2Service),
                CBUUID(string: RingUUID.deviceInfo)
            ])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription
        MainActor.assumeIsolated {
            self.log.note("failed to connect: \(msg ?? "unknown")")
            self.lastError = "Couldn't connect: \(msg ?? "unknown error")"
            self.phase = .idle
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription
        MainActor.assumeIsolated {
            self.log.note("disconnected \(msg ?? "")")
            self.resetConnectionState()
            self.phase = .idle
            // Unless you asked to disconnect, queue a reconnect for when the ring is back in range.
            if !self.userDisconnected, self.savedRingID == peripheral.identifier {
                self.connect(peripheral: peripheral)
            }
        }
    }
}

// MARK: - CBPeripheralDelegate

extension RingManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            for s in peripheral.services ?? [] {
                peripheral.discoverCharacteristics(nil, for: s)
                if s.uuid == CBUUID(string: RingUUID.v2Service) { self.hasBigDataService = true }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            for c in service.characteristics ?? [] {
                switch c.uuid {
                case CBUUID(string: RingUUID.uartWrite): self.uartWrite = c
                case CBUUID(string: RingUUID.v2Write): self.v2Write = c
                case CBUUID(string: RingUUID.uartNotify), CBUUID(string: RingUUID.v2Notify):
                    peripheral.setNotifyValue(true, for: c)
                case CBUUID(string: RingUUID.firmwareRev), CBUUID(string: RingUUID.hardwareRev):
                    peripheral.readValue(for: c)
                default: break
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let isUART = characteristic.uuid == CBUUID(string: RingUUID.uartNotify)
        let ok = characteristic.isNotifying
        MainActor.assumeIsolated {
            self.log.note("notify \(characteristic.uuid.uuidString) = \(ok)")
            if isUART && ok { self.characteristicsReady() }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let value = characteristic.value else { return }
        let uuid = characteristic.uuid
        MainActor.assumeIsolated {
            switch uuid {
            case CBUUID(string: RingUUID.uartNotify): self.handleUART(value)
            case CBUUID(string: RingUUID.v2Notify): self.handleV2(value)
            case CBUUID(string: RingUUID.firmwareRev): self.firmware = String(data: value, encoding: .utf8)
            case CBUUID(string: RingUUID.hardwareRev): self.hardware = String(data: value, encoding: .utf8)
            default: break
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let error else { return }
        let msg = error.localizedDescription
        MainActor.assumeIsolated { self.log.note("write error: \(msg)") }
    }
}
