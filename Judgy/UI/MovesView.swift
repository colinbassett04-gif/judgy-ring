import SwiftUI
import Charts

struct MovesView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var ring: RingManager
    @AppStorage(Keys.spice) private var spice: Spice = .spicy
    @AppStorage(Keys.stepGoal) private var stepGoal = 8000
    @AppStorage(Keys.metric) private var metric = true
    @State private var day = Date()

    private struct HourBar: Identifiable {
        var id: Date { hour }
        let hour: Date
        let steps: Int
    }

    private struct DayBar: Identifiable {
        var id: Date { day }
        let day: Date
        let steps: Int
    }

    var body: some View {
        let _ = store.revision
        let cal = Calendar.current
        let s = store.stats(for: day)
        let isToday = cal.isDateInToday(day)
        let steps = isToday ? max(s.steps, ring.liveActivity?.steps ?? 0) : s.steps
        let meters = isToday ? max(s.meters, ring.liveActivity?.meters ?? 0) : s.meters
        let roaster = AppSettings.roaster
        let quip = roaster.steps(steps, goal: stepGoal,
                                 expectedSoFar: Insights.expectedStepsSoFar(goal: stepGoal, now: Date(), calendar: cal),
                                 isToday: isToday)
        let range = Insights.dayInterval(day, calendar: cal)

        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    DayPager(day: $day)

                    StickerCard(tint: Theme.moves.opacity(0.2), tilt: 0.6) {
                        HStack(spacing: 18) {
                            ProgressRing(progress: Double(steps) / Double(max(1, stepGoal)), color: Theme.moves)
                                .frame(width: 110, height: 110)
                                .overlay(
                                    VStack(spacing: 0) {
                                        Text(steps.formatted()).font(.judgy(22, .black)).foregroundStyle(Theme.ink)
                                            .minimumScaleFactor(0.5).lineLimit(1)
                                        Text("of \(stepGoal.formatted())").font(.judgy(11, .bold)).foregroundStyle(Theme.subtle)
                                    }
                                    .padding(14)
                                )
                            VStack(alignment: .leading, spacing: 8) {
                                Text(quip.text).font(.judgy(16, .semibold)).foregroundStyle(Theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 12) {
                                    Label(distance(meters), systemImage: "map.fill")
                                    Label("\(Int(s.kcal.rounded())) kcal", systemImage: "flame.fill")
                                }
                                .font(.judgy(13, .heavy))
                                .foregroundStyle(Theme.subtle)
                            }
                        }
                    }

                    StickerCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Steps by hour", systemImage: "chart.bar.fill").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                            let hours = hourBars(s.activity, cal: cal)
                            if hours.isEmpty {
                                EmptyHint(text: "No steps logged for this day.")
                            } else {
                                Chart(hours) { h in
                                    BarMark(x: .value("Hour", h.hour, unit: .hour), y: .value("Steps", h.steps))
                                        .foregroundStyle(Theme.moves)
                                        .cornerRadius(4)
                                }
                                .chartXScale(domain: range.start...range.end)
                                .chartXAxis {
                                    AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                                        AxisGridLine()
                                        AxisValueLabel(format: .dateTime.hour())
                                    }
                                }
                                .frame(height: 170)
                                if let best = hours.max(by: { $0.steps < $1.steps }) {
                                    Text("Most active: \(best.hour.formatted(.dateTime.hour())) with \(best.steps.formatted()) steps.")
                                        .font(.judgy(14, .semibold)).foregroundStyle(Theme.subtle)
                                }
                            }
                        }
                    }

                    let week = weekBars(cal: cal)
                    StickerCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Last 7 days", systemImage: "calendar").font(.judgy(18, .black)).foregroundStyle(Theme.ink)
                            Chart {
                                ForEach(week) { b in
                                    BarMark(x: .value("Day", b.day, unit: .day), y: .value("Steps", b.steps))
                                        .foregroundStyle(b.steps >= stepGoal ? Theme.moves : Theme.moves.opacity(0.45))
                                        .cornerRadius(4)
                                }
                                RuleMark(y: .value("Goal", stepGoal))
                                    .foregroundStyle(Theme.ink.opacity(0.5))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            }
                            .chartXAxis {
                                AxisMarks(values: .stride(by: .day)) { _ in
                                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                                }
                            }
                            .frame(height: 160)
                            let hit = week.filter { $0.steps >= stepGoal }.count
                            Text("Goal hit \(hit) of 7 days. \(hit >= 5 ? "Fine. You're consistent." : hit >= 3 ? "Inconsistent, but trying." : "The goal is not decorative.")")
                                .font(.judgy(14, .semibold)).foregroundStyle(Theme.subtle)
                        }
                    }
                }
                .padding(16)
            }
            .refreshable { await ring.sync() }
            .judgyBackground()
            .navigationTitle("Activity")
        }
    }

    private func distance(_ m: Int) -> String {
        if metric { return String(format: "%.2f km", Double(m) / 1000) }
        return String(format: "%.2f mi", Double(m) / 1609.344)
    }

    private func hourBars(_ slots: [ActivitySlot], cal: Calendar) -> [HourBar] {
        var byHour: [Date: Int] = [:]
        for s in slots {
            let h = cal.dateInterval(of: .hour, for: s.time)?.start ?? s.time
            byHour[h, default: 0] += s.steps
        }
        return byHour.filter { $0.value > 0 }.map { HourBar(hour: $0.key, steps: $0.value) }.sorted { $0.hour < $1.hour }
    }

    private func weekBars(cal: Calendar) -> [DayBar] {
        (0..<7).reversed().compactMap { i in
            guard let d = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: Date())) else { return nil }
            let st = store.stats(for: d)
            let steps = cal.isDateInToday(d) ? max(st.steps, ring.liveActivity?.steps ?? 0) : st.steps
            return DayBar(day: d, steps: steps)
        }
    }
}

struct ProgressRing: View {
    var progress: Double
    var color: Color

    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink, lineWidth: 18)
            Circle().stroke(Theme.card, lineWidth: 13)
            Circle()
                .trim(from: 0, to: min(1, progress))
                .stroke(color, style: StrokeStyle(lineWidth: 13, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(1, progress - 1))
                    .stroke(Theme.score, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.spring, value: progress)
    }
}
