import SwiftUI
import UIKit

struct MetricCard: View {
    var icon: String
    var title: String
    var value: String
    var unit: String = ""
    var color: Color
    var quip: Quip?
    var tilt: Double = 0

    var body: some View {
        StickerCard(tint: quip?.sincere == true ? Theme.calm.opacity(0.18) : Theme.card, tilt: quip?.sincere == true ? 0 : tilt) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.judgy(18))
                        .foregroundStyle(Color(hex: 0x1B1820))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(color))
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                    Text(title.uppercased())
                        .font(.judgy(13, .black))
                        .tracking(1.2)
                        .foregroundStyle(Theme.subtle)
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(value).font(.judgy(30, .black)).foregroundStyle(Theme.ink)
                        if !unit.isEmpty {
                            Text(unit).font(.judgy(14, .bold)).foregroundStyle(Theme.subtle)
                        }
                    }
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                }
                if let q = quip {
                    HStack(alignment: .top, spacing: 6) {
                        if q.sincere {
                            Image(systemName: "info.circle.fill").foregroundStyle(Theme.calm)
                        }
                        Text(q.text)
                            .font(.judgy(15, q.sincere ? .medium : .semibold))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

struct SectionTitle: View {
    var text: String
    var emoji: String = ""
    var body: some View {
        HStack {
            Text("\(emoji) \(text)".trimmingCharacters(in: .whitespaces))
                .font(.judgy(22, .black))
                .foregroundStyle(Theme.ink)
            Spacer()
        }
        .padding(.top, 6)
    }
}

struct StatPill: View {
    var label: String
    var value: String
    var color: Color
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.judgy(20, .black)).foregroundStyle(Theme.ink)
            Text(label.uppercased()).font(.judgy(11, .heavy)).tracking(1).foregroundStyle(Theme.subtle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2))
    }
}

struct DayPager: View {
    @Binding var day: Date
    var label: String? = nil

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
            Spacer()
            Text(label ?? title)
                .font(.judgy(17, .heavy))
                .foregroundStyle(Theme.ink)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .disabled(isToday)
                .opacity(isToday ? 0.3 : 1)
        }
        .font(.judgy(18, .black))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2.5))
    }

    private var title: String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func shift(_ n: Int) {
        if let d = Calendar.current.date(byAdding: .day, value: n, to: day) {
            withAnimation(.snappy) { day = min(d, Date()) }
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}

struct EmptyHint: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.judgy(15, .semibold))
            .foregroundStyle(Theme.subtle)
            .frame(maxWidth: .infinity, minHeight: 80)
            .multilineTextAlignment(.center)
    }
}

struct ConnectionBadge: View {
    @EnvironmentObject var ring: RingManager

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(dotColor).frame(width: 9, height: 9)
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.2))
            Text(text).font(.judgy(13, .heavy)).foregroundStyle(Theme.ink)
            if let b = ring.battery {
                Image(systemName: b.charging ? "battery.100.bolt" : batteryIcon(b.level))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(b.level <= 15 && !b.charging ? Theme.heart : Theme.ink)
                Text("\(b.level)%").font(.judgy(13, .heavy)).foregroundStyle(Theme.ink)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
    }

    private var text: String {
        switch ring.phase {
        case .bluetoothOff: return "Bluetooth off"
        case .unauthorized: return "No BT permission"
        case .idle: return ring.savedRingID == nil ? "No ring" : "Looking for ring…"
        case .scanning: return "Scanning…"
        case .connecting: return "Looking for ring…"
        case .connected: return "Connected"
        case .syncing: return "Syncing"
        }
    }

    private var dotColor: Color {
        switch ring.phase {
        case .connected: return Theme.moves
        case .syncing: return Theme.score
        case .connecting, .scanning: return Theme.stress
        default: return Theme.heart
        }
    }

    private func batteryIcon(_ l: Int) -> String {
        switch l {
        case ..<13: return "battery.0"
        case ..<38: return "battery.25"
        case ..<63: return "battery.50"
        case ..<88: return "battery.75"
        default: return "battery.100"
        }
    }
}

/// Small wrapper around the system share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

extension View {
    func judgyBackground() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
    }
}
