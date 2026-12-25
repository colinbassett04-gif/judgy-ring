import SwiftUI

/// Spot check: asks the ring for a live heart-rate or SpO2 reading.
struct LiveMeasureView: View {
    let kind: RealtimeKind
    @EnvironmentObject var ring: RingManager
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss

    @State private var readings: [Int] = []
    @State private var status = ""
    @State private var finished: Int?
    @State private var pulse = false
    @State private var started = Date()
    @State private var timer: Task<Void, Never>?

    private let wanted = 8
    private let maxSeconds: Double = 45

    var color: Color { kind == .heartRate ? Theme.heart : Theme.oxygen }

    var body: some View {
        VStack(spacing: 18) {
            Text(kind.label.uppercased()).font(.judgy(14, .black)).tracking(2).foregroundStyle(Theme.subtle)
                .padding(.top, 24)

            ZStack {
                Circle().fill(color.opacity(0.25)).frame(width: 170, height: 170)
                    .scaleEffect(pulse ? 1.12 : 0.92)
                Circle().fill(color).frame(width: 130, height: 130)
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 3))
                VStack(spacing: 0) {
                    Text(display).font(.judgy(46, .black)).foregroundStyle(Color(hex: 0x1B1820))
                        .contentTransition(.numericText())
                    Text(kind.unit).font(.judgy(15, .heavy)).foregroundStyle(Color(hex: 0x1B1820).opacity(0.7))
                }
            }
            .animation(.easeInOut(duration: kind == .heartRate ? 0.45 : 1.2).repeatForever(autoreverses: true), value: pulse)

            Text(status).font(.judgy(16, .semibold)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center).padding(.horizontal)

            if finished != nil {
                HStack(spacing: 12) {
                    Button("Save it") { save() }.buttonStyle(ChunkyButtonStyle(color: Theme.moves))
                    Button("Again") { start() }.buttonStyle(ChunkyButtonStyle(color: Theme.score))
                }
            } else {
                Button("Stop") { stop(); dismiss() }.buttonStyle(ChunkyButtonStyle(color: Theme.card))
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .onAppear { start() }
        .onDisappear { stop() }
    }

    private var display: String {
        if let f = finished { return "\(f)" }
        return readings.last.map { "\($0)" } ?? "…"
    }

    private func start() {
        readings = []
        finished = nil
        started = Date()
        pulse = true
        status = AppSettings.roaster.liveLine(kind)
        ring.startRealtime(kind) { event in
            handle(event)
        }
        timer?.cancel()
        timer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if finished == nil, Date().timeIntervalSince(started) > maxSeconds { finish() }
            }
        }
    }

    private func handle(_ e: RealtimeEvent) {
        guard finished == nil else { return }
        switch e {
        case .value(_, let v):
            let valid = kind == .heartRate ? (30...220).contains(v) : (70...100).contains(v)
            guard valid else { return }
            withAnimation { readings.append(v) }
            if readings.count >= wanted { finish() }
        case .measuring:
            break
        case .notWorn:
            status = AppSettings.roaster.notWornLine()
        case .error(_, let code):
            status = code == -1 ? "Ring isn't connected (or it's busy syncing)." : "The ring threw error \(code). Try again?"
        }
    }

    /// Discard the first couple of warm-up readings, then take the median.
    private func finish() {
        stop()
        pulse = false
        let usable = readings.count > 4 ? Array(readings.dropFirst(2)) : readings
        guard !usable.isEmpty else {
            status = "Got nothing. Sit still, snug the ring, try again."
            finished = nil
            return
        }
        let sorted = usable.sorted()
        let median = sorted[sorted.count / 2]
        finished = median
        status = verdictLine(median)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func verdictLine(_ v: Int) -> String {
        let spice = AppSettings.spice
        if kind == .heartRate {
            switch v {
            case ..<50: return spice == .mild ? "Very chill heart." : "\(v) bpm. Are you a sloth or an athlete? Either way, smug."
            case ..<75: return spice == .mild ? "Nice and steady." : "\(v) bpm. Calm. Collected. Boring. Good."
            case ..<100: return spice == .mild ? "A little elevated." : "\(v) bpm. Did you just climb stairs or read your bank statement?"
            default: return "\(v) bpm. If you're sitting still, take a few slow breaths and measure again in a few minutes."
            }
        } else {
            switch v {
            case 95...: return spice == .mild ? "Breathing great." : "\(v)%. Lungs: employee of the month."
            case 92..<95: return "\(v)%. A bit low. Warm your hands, snug the ring and try again."
            default: return "\(v)%. That's low. These sensors misread a lot, so re-check sitting still. If it stays low or you feel unwell, talk to a doctor."
            }
        }
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        ring.stopRealtime()
    }

    private func save() {
        guard let v = finished else { return }
        store.update { $0.add(manual: ManualReading(time: Date(), kind: kind, value: v)) }
        dismiss()
    }
}
