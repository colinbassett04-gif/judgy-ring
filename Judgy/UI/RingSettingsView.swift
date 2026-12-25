import SwiftUI

struct RingSettingsView: View {
    @EnvironmentObject var ring: RingManager
    @EnvironmentObject var store: DataStore

    @AppStorage(Keys.spice) private var spice: Spice = .spicy
    @AppStorage(Keys.stepGoal) private var stepGoal = 8000
    @AppStorage(Keys.sleepGoalMinutes) private var sleepGoal = 480
    @AppStorage(Keys.hrInterval) private var hrInterval = 5
    @AppStorage(Keys.spo2AllDay) private var spo2AllDay = true
    @AppStorage(Keys.stressAllDay) private var stressAllDay = true
    @AppStorage(Keys.hrvAllDay) private var hrvAllDay = true
    @AppStorage(Keys.tempAllDay) private var tempAllDay = true
    @AppStorage(Keys.metric) private var metric = true
    @AppStorage(Keys.sex) private var sex: BiologicalSex = .other
    @AppStorage(Keys.age) private var age = 30
    @AppStorage(Keys.heightCm) private var heightCm = 170
    @AppStorage(Keys.weightKg) private var weightKg = 70
    @AppStorage(Keys.profileSet) private var profileSet = false

    @State private var showScan = false
    @State private var share: ShareItem?
    @State private var confirmErase = false
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Mascot(mood: ring.isReady ? .smug : .concerned, size: 56)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ring.ringName ?? "No ring paired").font(.judgy(18, .black))
                            ConnectionBadge()
                            if let fw = ring.firmware {
                                Text("Firmware \(fw)\(ring.hardware.map { " · HW \($0)" } ?? "")")
                                    .font(.judgy(12, .semibold)).foregroundStyle(Theme.subtle)
                            }
                        }
                    }
                    if ring.savedRingID == nil {
                        Button("Find my ring") { showScan = true }
                    } else {
                        Button("Sync now") { Task { await ring.sync() } }
                            .disabled(!ring.isReady || ring.phase == .syncing)
                        Button("Full re-sync (last 7 days)") { Task { await ring.sync(full: true) } }
                            .disabled(!ring.isReady || ring.phase == .syncing)
                        Button("Make it buzz/blink (find ring)") { ring.findRing() }
                            .disabled(!ring.isReady)
                        if ring.isReady {
                            Button("Disconnect") { ring.disconnect() }
                        } else {
                            Button("Reconnect") { ring.reconnectSaved() }
                        }
                        Button("Forget this ring", role: .destructive) { confirmForget = true }
                    }
                } header: { Text("Ring") }

                Section {
                    Picker("Heart rate every", selection: $hrInterval) {
                        Text("5 min (most accurate)").tag(5)
                        Text("10 min").tag(10)
                        Text("15 min").tag(15)
                        Text("30 min").tag(30)
                        Text("60 min (battery saver)").tag(60)
                    }
                    Toggle("All-day blood oxygen", isOn: $spo2AllDay)
                    Toggle("All-day stress", isOn: $stressAllDay)
                    Toggle("All-day HRV", isOn: $hrvAllDay)
                    Toggle("All-day skin temperature", isOn: $tempAllDay)
                    if let iv = ring.prefs.hrInterval {
                        Text("Ring reports: HR every \(iv) min\(ring.prefs.hrEnabled == false ? " (off)" : ""), SpO2 \(onOff(ring.prefs.spo2)), stress \(onOff(ring.prefs.stress)), HRV \(onOff(ring.prefs.hrv)), temp \(onOff(ring.prefs.temp))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Tracking")
                } footer: {
                    Text("More frequent readings give better data but drain the ring faster. With everything at max, expect roughly 3–4 days per charge. Settings are sent to the ring when you change them and every time it connects.")
                }
                .onChange(of: hrInterval) { ring.applyTrackingSettings() }
                .onChange(of: spo2AllDay) { ring.applyTrackingSettings() }
                .onChange(of: stressAllDay) { ring.applyTrackingSettings() }
                .onChange(of: hrvAllDay) { ring.applyTrackingSettings() }
                .onChange(of: tempAllDay) { ring.applyTrackingSettings() }

                Section {
                    Picker("Spice level", selection: $spice) {
                        ForEach(Spice.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper("Step goal: \(stepGoal.formatted())", value: $stepGoal, in: 1000...30000, step: 500)
                    Stepper("Sleep goal: \(Insights.formatMinutes(sleepGoal))", value: $sleepGoal, in: 300...600, step: 15)
                } header: { Text("Roast settings") } footer: {
                    Text("Judgy drops the jokes when a reading looks genuinely concerning.")
                }

                Section {
                    Toggle("Use my body profile", isOn: $profileSet)
                    if profileSet {
                        Picker("Units", selection: $metric) {
                            Text("Metric").tag(true)
                            Text("Imperial").tag(false)
                        }
                        Picker("Sex (for calorie estimates)", selection: $sex) {
                            Text("Male").tag(BiologicalSex.male)
                            Text("Female").tag(BiologicalSex.female)
                            Text("Prefer not to say").tag(BiologicalSex.other)
                        }
                        Stepper("Age: \(age)", value: $age, in: 10...100)
                        Stepper("Height: \(heightCm) cm\(metric ? "" : " (\(feetInches(heightCm)))")", value: $heightCm, in: 100...230)
                        Stepper("Weight: \(weightKg) kg\(metric ? "" : " (\(Int(Double(weightKg) * 2.2046)) lb)")", value: $weightKg, in: 30...250)
                    }
                } header: { Text("Body profile") } footer: {
                    Text("Sent only to the ring, so it can estimate stride length (distance) and calories more accurately. Never leaves your phone otherwise.")
                }
                .onChange(of: profileSet) { ring.applyTrackingSettings() }
                .onChange(of: heightCm) { ring.applyTrackingSettings() }
                .onChange(of: weightKg) { ring.applyTrackingSettings() }
                .onChange(of: age) { ring.applyTrackingSettings() }
                .onChange(of: sex) { ring.applyTrackingSettings() }
                .onChange(of: metric) { ring.applyTrackingSettings() }

                Section {
                    Button("Export everything (CSV)") { if let u = store.exportCSV() { share = ShareItem(url: u) } }
                    Button("Export everything (JSON)") { if let u = store.exportJSON() { share = ShareItem(url: u) } }
                    NavigationLink("Packet log (for debugging)") { PacketLogView() }
                    Button("Delete all data", role: .destructive) { confirmErase = true }
                } header: { Text("Your data") } footer: {
                    Text("Everything is stored only on this iPhone. No accounts, no cloud, no analytics. Export regularly if you care about it, since deleting the app deletes the data.")
                }

                Section {
                    Text("Judgy is not a medical device. Smart-ring sensors are approximations and can be wrong, especially when the ring is loose. Don't make health decisions based on an app that calls you a houseplant.")
                        .font(.footnote)
                } header: { Text("Fine print") }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Ring stuff")
            .sheet(isPresented: $showScan) { ScanView() }
            .sheet(item: $share) { item in ShareSheet(items: [item.url]) }
            .confirmationDialog("Delete all data?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) { store.eraseEverything() }
            } message: {
                Text("This wipes every reading stored in Judgy. The ring keeps about a week of history, which comes back on the next sync.")
            }
            .confirmationDialog("Forget this ring?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Forget ring", role: .destructive) { ring.forgetRing() }
            } message: {
                Text("Your data stays. You'll need to pair again.")
            }
        }
    }

    private func onOff(_ b: Bool?) -> String {
        guard let b else { return "?" }
        return b ? "on" : "off"
    }

    private func feetInches(_ cm: Int) -> String {
        let inches = Int((Double(cm) / 2.54).rounded())
        return "\(inches / 12)'\(inches % 12)\""
    }
}

struct ScanView: View {
    @EnvironmentObject var ring: RingManager
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Before you scan:").font(.judgy(15, .black))
                        Text("1. If you set the ring up in QRing, unpair it there and delete the QRing app (or at least force-quit it).")
                        Text("2. In iPhone Settings → Bluetooth, tap ⓘ next to the ring → Forget This Device (if it's listed).")
                        Text("3. Pop the ring on its charger for a few seconds to wake it up.")
                    }
                    .font(.judgy(14, .medium))
                }

                Section {
                    let list = ring.discovered.filter { showAll || $0.likelyRing }
                    if list.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(ring.phase == .scanning ? "Looking for rings…" : "Nothing found. Scan again?")
                        }
                    }
                    ForEach(list) { d in
                        Button {
                            ring.connect(d.id)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: d.likelyRing ? "circle.circle.fill" : "dot.radiowaves.left.and.right")
                                    .foregroundStyle(d.likelyRing ? Theme.score : .secondary)
                                VStack(alignment: .leading) {
                                    Text(d.name).font(.judgy(16, .bold))
                                    Text(d.likelyRing ? "Looks like a ring" : "Something else").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(d.rssi) dBm").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Toggle("Show all Bluetooth devices", isOn: $showAll)
                } header: {
                    Text("Nearby")
                } footer: {
                    Text("Colmi rings usually show up as something like \"R09_XXXX\". If yours has a different name, turn on \"Show all\".")
                }
            }
            .navigationTitle("Find your ring")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { ring.stopScan(); dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Rescan") { ring.startScan() }.disabled(ring.phase == .scanning)
                }
            }
            .onAppear { ring.startScan() }
            .onDisappear { ring.stopScan() }
        }
    }
}

struct PacketLogView: View {
    @EnvironmentObject var ring: RingManager
    @State private var lines: [String] = []
    @State private var share: ShareItem?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(l).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                }
            }
            .padding()
        }
        .navigationTitle("Packet log")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { lines = ring.log.lines.reversed() } label: { Image(systemName: "arrow.clockwise") }
                Button { if let u = ring.log.exportFile() { share = ShareItem(url: u) } } label: { Image(systemName: "square.and.arrow.up") }
            }
        }
        .onAppear { lines = ring.log.lines.reversed() }
        .sheet(item: $share) { item in ShareSheet(items: [item.url]) }
    }
}
