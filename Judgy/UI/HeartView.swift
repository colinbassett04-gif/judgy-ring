import SwiftUI
import Charts

struct HeartView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var ring: RingManager
    @AppStorage(Keys.spice) private var spice: Spice = .spicy
    @State private var day = Date()
    @State private var live: RealtimeKind?

    var body: some View {
        let _ = store.revision
        let s = store.stats(for: day)
        let base = store.baselines(before: day)
        let roaster = AppSettings.roaster
        let range = Insights.dayInterval(day, calendar: Calendar.current)

        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    DayPager(day: $day)

                    HStack(spacing: 12) {
                        Button { live = .heartRate } label: { Label("Poke my pulse", systemImage: "heart.fill") }
                            .buttonStyle(ChunkyButtonStyle(color: Theme.heart))
                        Button { live = .spo2 } label: { Label("Oxygen", systemImage: "lungs.fill") }
                            .buttonStyle(ChunkyButtonStyle(color: Theme.oxygen))
                    }
                    .disabled(!ring.isReady || ring.phase == .syncing)
                    .opacity(ring.isReady ? 1 : 0.5)

                    heartCard(s, base, roaster, range)
                    hrvCard(s, base, roaster, range)
                    stressCard(s, base, roaster, range)
                    spo2Card(s, base, roaster, range)
                    tempCard(s, base, roaster, range)
                    manualCard(s, base, roaster, range)
                }
                .padding(16)
            }
            .refreshable { await ring.sync() }
            .judgyBackground()
            .navigationTitle("Ticker")
            .sheet(item: $live) { kind in
                LiveMeasureView(kind: kind)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    @ViewBuilder
    private func heartCard(_ s: DayStats, _ base: Baselines, _ roaster: Roaster, _ range: DateInterval) -> some View {
        StickerCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Heart rate", systemImage: "heart.fill").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                if s.hr.isEmpty {
                    EmptyHint(text: "No heart readings for this day.")
                } else {
                    Chart {
                        if let sl = s.sleep, let lo = s.hrMin, let hi = s.hrMax {
                            RectangleMark(xStart: .value("Sleep start", max(sl.start, range.start)),
                                          xEnd: .value("Sleep end", min(sl.end, range.end)),
                                          yStart: .value("BPM", lo - 5),
                                          yEnd: .value("BPM", hi + 5))
                                .foregroundStyle(Theme.sleep.opacity(0.12))
                        }
                        ForEach(s.hr, id: \.time) { p in
                            LineMark(x: .value("Time", p.time), y: .value("BPM", p.bpm))
                                .interpolationMethod(.monotone)
                                .foregroundStyle(Theme.heart)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        }
                        if let r = s.restingHR {
                            RuleMark(y: .value("Resting", r))
                                .foregroundStyle(Theme.ink.opacity(0.5))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .annotation(position: .top, alignment: .leading) {
                                    Text("resting \(r)").font(.judgy(10, .bold)).foregroundStyle(Theme.subtle)
                                }
                        }
                    }
                    .chartXScale(domain: range.start...range.end)
                    .chartXAxis { hourAxis }
                    .frame(height: 190)
                    HStack(spacing: 8) {
                        StatPill(label: "Low", value: s.hrMin.map { "\($0)" } ?? "–", color: Theme.heart)
                        StatPill(label: "Avg", value: s.hrAvg.map { "\($0)" } ?? "–", color: Theme.heart)
                        StatPill(label: "High", value: s.hrMax.map { "\($0)" } ?? "–", color: Theme.heart)
                        StatPill(label: "Rest", value: s.restingHR.map { "\($0)" } ?? "–", color: Theme.heart)
                    }
                }
                quipText(roaster.heart(resting: s.restingHR, latest: s.latestHR?.bpm, baseline: base.restingHR))
            }
        }
    }

    @ViewBuilder
    private func hrvCard(_ s: DayStats, _ base: Baselines, _ roaster: Roaster, _ range: DateInterval) -> some View {
        StickerCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("HRV", systemImage: "waveform.path.ecg").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                if s.hrv.isEmpty {
                    EmptyHint(text: "No HRV readings. Turn on all-day HRV in the Ring tab.")
                } else {
                    Chart(s.hrv, id: \.time) { p in
                        PointMark(x: .value("Time", p.time), y: .value("ms", p.value))
                            .foregroundStyle(Theme.hrv)
                            .symbolSize(60)
                        LineMark(x: .value("Time", p.time), y: .value("ms", p.value))
                            .foregroundStyle(Theme.hrv.opacity(0.5))
                    }
                    .chartXScale(domain: range.start...range.end)
                    .chartXAxis { hourAxis }
                    .frame(height: 140)
                }
                quipText(roaster.hrv(avg: s.sleepHRVAvg ?? s.hrvAvg, baseline: base.hrv))
            }
        }
    }

    @ViewBuilder
    private func stressCard(_ s: DayStats, _ base: Baselines, _ roaster: Roaster, _ range: DateInterval) -> some View {
        StickerCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Stress", systemImage: "flame.fill").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                if s.stress.isEmpty {
                    EmptyHint(text: Calendar.current.isDateInToday(day)
                              ? "No stress readings yet. Turn on stress tracking in the Ring tab."
                              : "The ring only hands over today's stress, so past days fill in only if you synced that day.")
                } else {
                    Chart(s.stress, id: \.time) { p in
                        BarMark(x: .value("Time", p.time, unit: .minute), y: .value("Stress", p.value), width: .fixed(6))
                            .foregroundStyle(Theme.stressColor(p.value))
                            .cornerRadius(3)
                    }
                    .chartXScale(domain: range.start...range.end)
                    .chartYScale(domain: 0...100)
                    .chartXAxis { hourAxis }
                    .frame(height: 140)
                }
                quipText(roaster.stress(avg: s.stressAvg))
            }
        }
    }

    @ViewBuilder
    private func spo2Card(_ s: DayStats, _ base: Baselines, _ roaster: Roaster, _ range: DateInterval) -> some View {
        StickerCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Blood oxygen", systemImage: "lungs.fill").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                if s.spo2.isEmpty {
                    EmptyHint(text: "No SpO2 readings. Turn on all-day SpO2 in the Ring tab.")
                } else {
                    Chart(s.spo2, id: \.time) { p in
                        BarMark(x: .value("Hour", p.time, unit: .hour),
                                yStart: .value("Min", p.min),
                                yEnd: .value("Max", max(p.max, p.min + 1)),
                                width: .fixed(8))
                            .foregroundStyle(Theme.oxygen)
                            .cornerRadius(3)
                    }
                    .chartXScale(domain: range.start...range.end)
                    .chartYScale(domain: 80...100)
                    .chartXAxis { hourAxis }
                    .frame(height: 140)
                }
                quipText(roaster.spo2(avg: s.sleepSpo2Avg ?? s.spo2Avg, low: s.spo2Low))
            }
        }
    }

    @ViewBuilder
    private func tempCard(_ s: DayStats, _ base: Baselines, _ roaster: Roaster, _ range: DateInterval) -> some View {
        StickerCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Skin temperature", systemImage: "thermometer.medium").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                if s.temp.isEmpty {
                    EmptyHint(text: "No temperature readings. Turn on all-day skin temperature in the Ring tab.")
                } else {
                    let lo = (s.temp.map(\.celsius).min() ?? 30) - 0.5
                    let hi = (s.temp.map(\.celsius).max() ?? 37) + 0.5
                    Chart(s.temp, id: \.time) { p in
                        LineMark(x: .value("Time", p.time), y: .value("°C", p.celsius))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Theme.stress)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        PointMark(x: .value("Time", p.time), y: .value("°C", p.celsius))
                            .foregroundStyle(Theme.stress)
                            .symbolSize(20)
                    }
                    .chartXScale(domain: range.start...range.end)
                    .chartYScale(domain: lo...hi)
                    .chartXAxis { hourAxis }
                    .frame(height: 140)
                }
                quipText(roaster.temperature(s.nightTemp, baseline: base.temp))
                Text("Skin temperature runs a few degrees below core temperature. What matters is the change from your own normal.")
                    .font(.judgy(12, .medium)).foregroundStyle(Theme.subtle)
            }
        }
    }

    @ViewBuilder
    private func manualCard(_ s: DayStats, _ base: Baselines, _ roaster: Roaster, _ range: DateInterval) -> some View {
        let manual = store.data.manual.filter { range.contains($0.time) }.sorted { $0.time > $1.time }
        if !manual.isEmpty {
            StickerCard {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Spot checks", systemImage: "hand.tap.fill").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                    ForEach(manual) { m in
                        HStack {
                            Text(m.time.formatted(date: .omitted, time: .shortened))
                            Spacer()
                            Text("\(m.value) \(m.kind.unit)").font(.judgy(16, .black))
                            Text(m.kind.label).foregroundStyle(Theme.subtle)
                        }
                        .font(.judgy(14, .semibold))
                        .foregroundStyle(Theme.ink)
                    }
                }
            }
        }
    }

    private var hourAxis: some AxisContent {
        AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
            AxisGridLine()
            AxisValueLabel(format: .dateTime.hour())
        }
    }

    private func quipText(_ q: Quip) -> some View {
        Text(q.text)
            .font(.judgy(15, q.sincere ? .medium : .semibold))
            .foregroundStyle(q.sincere ? Theme.calm : Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension RealtimeKind: Identifiable {
    var id: UInt8 { rawValue }
}
