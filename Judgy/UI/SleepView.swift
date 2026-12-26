import SwiftUI
import Charts

struct SleepView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var ring: RingManager
    @AppStorage(Keys.spice) private var spice: Spice = .spicy
    @AppStorage(Keys.sleepGoalMinutes) private var sleepGoal = 480
    @State private var day = Date()

    private struct NightBar: Identifiable {
        let id = UUID()
        let day: Date
        let stage: String
        let minutes: Int
    }

    var body: some View {
        let _ = store.revision
        let s = store.stats(for: day)
        let roaster = AppSettings.roaster
        let cal = Calendar.current

        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    DayPager(day: $day, label: nightLabel)

                    if let sl = s.sleep {
                        StickerCard(tint: Theme.sleep.opacity(0.18), tilt: -0.5) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(Insights.formatMinutes(sl.asleepMinutes)).font(.judgy(44, .black)).foregroundStyle(Theme.ink)
                                    Text("asleep").font(.judgy(16, .bold)).foregroundStyle(Theme.subtle)
                                    Spacer()
                                    Mascot(mood: roaster.sleep(sl, goalMinutes: sleepGoal).mood, size: 54)
                                }
                                Text("\(sl.start.formatted(date: .omitted, time: .shortened)) → \(sl.end.formatted(date: .omitted, time: .shortened)) · \(Int((sl.efficiency * 100).rounded()))% efficient")
                                    .font(.judgy(14, .semibold)).foregroundStyle(Theme.subtle)
                                Text(roaster.sleep(sl, goalMinutes: sleepGoal).text)
                                    .font(.judgy(16, .semibold)).foregroundStyle(Theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        StickerCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Label("The night, in stages", systemImage: "bed.double.fill").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                                Chart(sl.segments, id: \.start) { seg in
                                    RectangleMark(xStart: .value("Start", seg.start),
                                                  xEnd: .value("End", seg.end),
                                                  y: .value("Stage", seg.stage.label),
                                                  height: .ratio(0.75))
                                        .foregroundStyle(Theme.stage(seg.stage))
                                        .cornerRadius(4)
                                }
                                .chartYScale(domain: ["Awake", "REM", "Light", "Deep"])
                                .chartXAxis {
                                    AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                                        AxisGridLine()
                                        AxisValueLabel(format: .dateTime.hour())
                                    }
                                }
                                .frame(height: 170)

                                ForEach([SleepStage.deep, .light, .rem, .awake], id: \.self) { stage in
                                    stageRow(stage, minutes: sl.minutes(stage), total: max(1, sl.inBedMinutes))
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            StatPill(label: "Low HR", value: s.sleepHR.map(\.bpm).min().map { "\($0)" } ?? "–", color: Theme.heart)
                            StatPill(label: "SpO2", value: s.sleepSpo2Avg.map { "\(Int($0.rounded()))%" } ?? "–", color: Theme.oxygen)
                            StatPill(label: "HRV", value: s.sleepHRVAvg.map { "\($0)" } ?? "–", color: Theme.hrv)
                        }
                    } else {
                        StickerCard(tint: Theme.sleep.opacity(0.15)) {
                            HStack(spacing: 12) {
                                Mascot(mood: .sleepy, size: 70)
                                Text(roaster.sleep(nil, goalMinutes: sleepGoal).text)
                                    .font(.judgy(16, .semibold)).foregroundStyle(Theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    // Last 7 nights
                    let bars = weekBars(cal: cal)
                    StickerCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Last 7 nights", systemImage: "calendar").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                            if bars.isEmpty {
                                EmptyHint(text: "Nothing yet. Sleep with the ring on.")
                            } else {
                                Chart(bars) { b in
                                    BarMark(x: .value("Night", b.day, unit: .day), y: .value("Hours", Double(b.minutes) / 60))
                                        .foregroundStyle(by: .value("Stage", b.stage))
                                        .cornerRadius(3)
                                    RuleMark(y: .value("Goal", Double(sleepGoal) / 60))
                                        .foregroundStyle(Theme.ink.opacity(0.4))
                                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                }
                                .chartForegroundStyleScale([
                                    "Deep": Theme.stage(.deep),
                                    "Light": Theme.stage(.light),
                                    "REM": Theme.stage(.rem),
                                    "Awake": Theme.stage(.awake)
                                ])
                                .chartXAxis {
                                    AxisMarks(values: .stride(by: .day)) { _ in
                                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                                    }
                                }
                                .frame(height: 170)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .refreshable { await ring.sync() }
            .judgyBackground()
            .navigationTitle("Sleep")
        }
    }

    private var nightLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Last night" }
        if cal.isDateInYesterday(day) { return "Night before last" }
        let prev = cal.date(byAdding: .day, value: -1, to: day) ?? day
        return "Night of \(prev.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
    }

    private func stageRow(_ stage: SleepStage, minutes: Int, total: Int) -> some View {
        HStack(spacing: 10) {
            Circle().fill(Theme.stage(stage)).frame(width: 14, height: 14)
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
            Text(stage.label).font(.judgy(15, .bold)).foregroundStyle(Theme.ink).frame(width: 56, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.bg)
                    Capsule().fill(Theme.stage(stage)).frame(width: geo.size.width * CGFloat(minutes) / CGFloat(total))
                    Capsule().strokeBorder(Theme.ink, lineWidth: 1.5)
                }
            }
            .frame(height: 12)
            Text(Insights.formatMinutes(minutes)).font(.judgy(13, .heavy)).foregroundStyle(Theme.ink).frame(width: 64, alignment: .trailing)
        }
    }

    private func weekBars(cal: Calendar) -> [NightBar] {
        var out: [NightBar] = []
        for i in (0..<7).reversed() {
            guard let d = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: Date())),
                  let sl = store.data.sleepSession(wakeDay: d, calendar: cal) else { continue }
            for stage in [SleepStage.deep, .light, .rem] {
                out.append(NightBar(day: d, stage: stage.label, minutes: sl.minutes(stage)))
            }
        }
        return out
    }
}
