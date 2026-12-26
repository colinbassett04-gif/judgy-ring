import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var ring: RingManager
    @AppStorage(Keys.spice) private var spice: Spice = .spicy
    @AppStorage(Keys.reroll) private var reroll = 0
    @AppStorage(Keys.stepGoal) private var stepGoal = 8000
    @AppStorage(Keys.sleepGoalMinutes) private var sleepGoal = 480
    @State private var wiggle = false
    @State private var showScan = false

    var body: some View {
        let _ = store.revision
        let now = Date()
        let cal = Calendar.current
        let s = store.stats(for: now)
        let base = store.baselines(before: now)
        let roaster = AppSettings.roaster
        let liveSteps = max(s.steps, ring.liveActivity?.steps ?? 0)
        let score = Insights.score(s, baseline: base, stepGoal: stepGoal, sleepGoalMinutes: sleepGoal, isToday: true, now: now, calendar: cal)
        let verdict = roaster.verdict(score: score.total, hasData: s.hasAnyData)
        let expected = Insights.expectedStepsSoFar(goal: stepGoal, now: now, calendar: cal)

        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("THE VERDICT")
                                .font(.judgy(13, .black)).tracking(2).foregroundStyle(Theme.subtle)
                            Text(now.formatted(.dateTime.weekday(.wide).month().day()))
                                .font(.judgy(26, .black)).foregroundStyle(Theme.ink)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Spacer(minLength: 8)
                        ConnectionBadge().layoutPriority(1)
                    }

                    if ring.phase == .syncing, let status = ring.syncStatus {
                        SyncBanner(status: status, progress: ring.syncProgress)
                    } else if let err = ring.lastError {
                        Text(err).font(.judgy(14, .semibold)).foregroundStyle(Theme.heart)
                    }

                    if ring.savedRingID == nil {
                        StickerCard(tint: Theme.score.opacity(0.35)) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("No ring, no roast.").font(.judgy(20, .black)).foregroundStyle(Theme.ink)
                                Text("Pair your ring and I'll start judging. No QRing needed. If you already set it up there, unpair it in QRing first.")
                                    .font(.judgy(15, .medium)).foregroundStyle(Theme.ink)
                                Button("Find my ring") { showScan = true }
                                    .buttonStyle(ChunkyButtonStyle())
                            }
                        }
                    }

                    // Mascot + verdict
                    HStack(alignment: .center, spacing: 8) {
                        Mascot(mood: verdict.mood, size: 120)
                            .rotationEffect(.degrees(wiggle ? -8 : 0))
                            .onTapGesture { rerollQuips() }
                        SpeechBubble(text: verdict.text)
                            .onTapGesture { rerollQuips() }
                    }

                    if s.hasAnyData {
                        ScoreCard(score: score)
                    }

                    TodayCards(s: s, base: base, roaster: roaster, liveSteps: liveSteps,
                               expected: expected, stepGoal: stepGoal, sleepGoal: sleepGoal)

                    if let b = roaster.battery(ring.battery) {
                        Text("🔋 \(b)").font(.judgy(15, .bold)).foregroundStyle(Theme.ink)
                    }

                    VStack(spacing: 4) {
                        if let last = ring.lastSync {
                            Text("Last synced \(last.formatted(.relative(presentation: .named)))")
                        }
                        Text("Tap Judgy for a new insult. Pull down to sync.")
                        Text("Not a medical device. Judgy is rude, not a doctor.")
                    }
                    .font(.judgy(12, .semibold))
                    .foregroundStyle(Theme.subtle)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .refreshable { await ring.sync() }
            .judgyBackground()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showScan) { ScanView() }
        }
    }

    private func rerollQuips() {
        reroll += 1
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.3)) { wiggle = true }
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            withAnimation(.spring) { wiggle = false }
        }
    }
}

struct SyncBanner: View {
    var status: String
    var progress: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(status).font(.judgy(15, .bold)).foregroundStyle(Theme.ink)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card)
                    Capsule().fill(Theme.score).frame(width: max(14, geo.size.width * progress))
                    Capsule().strokeBorder(Theme.ink, lineWidth: 2)
                }
            }
            .frame(height: 14)
            .animation(.easeInOut, value: progress)
        }
    }
}

struct ScoreCard: View {
    var score: Insights.Score

    var body: some View {
        StickerCard(tint: Theme.score.opacity(0.3), tilt: 0.8) {
            HStack(alignment: .center, spacing: 16) {
                VStack(spacing: 0) {
                    Text("\(score.total)")
                        .font(.judgy(64, .black))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    Text("JUDGMENT").font(.judgy(11, .black)).tracking(1.5).foregroundStyle(Theme.subtle)
                }
                .frame(minWidth: 96)
                VStack(spacing: 7) {
                    bar("Sleep", score.sleep, 35, Theme.sleep)
                    bar("Moves", score.moves, 30, Theme.moves)
                    bar("Heart", score.heart, 15, Theme.heart)
                    bar("Chill", score.chill, 20, Theme.stress)
                }
            }
        }
    }

    private func bar(_ label: String, _ v: Int, _ max: Int, _ c: Color) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.judgy(12, .heavy)).foregroundStyle(Theme.ink).frame(width: 46, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card)
                    Capsule().fill(c).frame(width: geo.size.width * CGFloat(v) / CGFloat(max))
                    Capsule().strokeBorder(Theme.ink, lineWidth: 1.5)
                }
            }
            .frame(height: 12)
            Text("\(v)/\(max)").font(.judgy(11, .bold)).foregroundStyle(Theme.subtle).frame(width: 36, alignment: .trailing)
        }
    }
}


struct TodayCards: View {
    let s: DayStats
    let base: Baselines
    let roaster: Roaster
    let liveSteps: Int
    let expected: Int
    let stepGoal: Int
    let sleepGoal: Int

    var body: some View {
        VStack(spacing: 18) {
            let stepsQuip = roaster.steps(liveSteps, goal: stepGoal, expectedSoFar: expected, isToday: true)
            MetricCard(icon: "figure.walk", title: "Steps", value: liveSteps.formatted(), color: Theme.moves, quip: stepsQuip, tilt: -0.6)

            MetricCard(icon: "moon.zzz.fill", title: "Last night",
                       value: s.sleep.map { Insights.formatMinutes($0.asleepMinutes) } ?? "–",
                       color: Theme.sleep, quip: roaster.sleep(s.sleep, goalMinutes: sleepGoal), tilt: 0.5)

            MetricCard(icon: "heart.fill", title: "Resting HR",
                       value: (s.restingHR ?? s.latestHR?.bpm).map { "\($0)" } ?? "–", unit: "bpm",
                       color: Theme.heart, quip: roaster.heart(resting: s.restingHR, latest: s.latestHR?.bpm, baseline: base.restingHR), tilt: -0.4)

            MetricCard(icon: "lungs.fill", title: "Blood oxygen",
                       value: (s.sleepSpo2Avg ?? s.spo2Avg).map { String(Int($0.rounded())) } ?? "–", unit: "%",
                       color: Theme.oxygen, quip: roaster.spo2(avg: s.sleepSpo2Avg ?? s.spo2Avg, low: s.spo2Low), tilt: 0.4)

            MetricCard(icon: "flame.fill", title: "Stress",
                       value: s.stressAvg.map { "\($0)" } ?? "–",
                       unit: s.stressAvg.map { Insights.stressLabel($0) } ?? "",
                       color: Theme.stress, quip: roaster.stress(avg: s.stressAvg), tilt: -0.5)

            MetricCard(icon: "waveform.path.ecg", title: "HRV",
                       value: (s.sleepHRVAvg ?? s.hrvAvg).map { "\($0)" } ?? "–", unit: "ms",
                       color: Theme.hrv, quip: roaster.hrv(avg: s.sleepHRVAvg ?? s.hrvAvg, baseline: base.hrv), tilt: 0.3)

            MetricCard(icon: "thermometer.medium", title: "Skin temp",
                       value: tempLabel(s.nightTemp, base.temp),
                       color: Theme.score, quip: roaster.temperature(s.nightTemp, baseline: base.temp), tilt: -0.3)
        }
    }

    private func tempLabel(_ t: Double?, _ baseline: Double?) -> String {
        guard let t else { return "–" }
        if let b = baseline { return String(format: "%+.1f°", t - b) }
        return String(format: "%.1f°", t)
    }
}
