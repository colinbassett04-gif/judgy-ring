import Foundation
import Combine

/// Owns the on-device dataset. Nothing ever leaves the phone unless you export it.
@MainActor
final class DataStore: ObservableObject {
    @Published private(set) var data = Dataset()
    @Published private(set) var revision = 0

    private let url: URL
    private var saveTask: Task<Void, Never>?

    init() {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        url = dir.appendingPathComponent("judgy-data.json")
        load()
    }

    private func load() {
        guard let raw = try? Data(contentsOf: url) else { return }
        if let ds = try? JSONDecoder().decode(Dataset.self, from: raw) {
            data = ds
        } else {
            // Keep a copy of anything we failed to read rather than silently losing it.
            let backup = url.deletingLastPathComponent().appendingPathComponent("judgy-data-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: url, to: backup)
        }
    }

    func update(_ change: (inout Dataset) -> Void) {
        change(&data)
        revision += 1
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        do {
            let raw = try JSONEncoder().encode(data)
            try raw.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            print("Judgy: save failed: \(error)")
        }
    }

    func eraseEverything() {
        data = Dataset()
        revision += 1
        saveNow()
    }

    // MARK: - Convenience

    func stats(for day: Date) -> DayStats {
        Insights.stats(for: day, data: data, calendar: RingClock().calendar)
    }

    func baselines(before day: Date) -> Baselines {
        Insights.baselines(before: day, data: data, calendar: RingClock().calendar)
    }

    // MARK: - Export

    func exportJSON() -> URL? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("judgy-export.json")
        guard let raw = try? enc.encode(data), (try? raw.write(to: out)) != nil else { return nil }
        return out
    }

    /// One CSV with every sample: timestamp, metric, value, extra
    func exportCSV() -> URL? {
        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        func t(_ k: Int) -> String { iso.string(from: Date(timeIntervalSince1970: Double(k))) }
        var rows = ["timestamp,metric,value,extra"]
        for (k, v) in data.hr.sorted(by: { $0.key < $1.key }) { rows.append("\(t(k)),heart_rate_bpm,\(v),") }
        for s in data.activity.values.sorted(by: { $0.time < $1.time }) {
            rows.append("\(iso.string(from: s.time)),steps_15min,\(s.steps),kcal=\(String(format: "%.2f", s.kcal));meters=\(s.meters)")
        }
        for s in data.spo2.values.sorted(by: { $0.time < $1.time }) {
            rows.append("\(iso.string(from: s.time)),spo2_hourly_pct,\(String(format: "%.1f", s.avg)),min=\(s.min);max=\(s.max)")
        }
        for (k, v) in data.stress.sorted(by: { $0.key < $1.key }) { rows.append("\(t(k)),stress,\(v),") }
        for (k, v) in data.hrv.sorted(by: { $0.key < $1.key }) { rows.append("\(t(k)),hrv_ms,\(v),") }
        for s in data.sleep.values.sorted(by: { $0.start < $1.start }) {
            rows.append("\(iso.string(from: s.start)),sleep_session_minutes,\(s.asleepMinutes),end=\(iso.string(from: s.end));deep=\(s.minutes(.deep));light=\(s.minutes(.light));rem=\(s.minutes(.rem));awake=\(s.minutes(.awake))")
            for seg in s.segments {
                rows.append("\(iso.string(from: seg.start)),sleep_stage,\(seg.minutes),stage=\(seg.stage.label)")
            }
        }
        for (k, v) in data.temperature.sorted(by: { $0.key < $1.key }) { rows.append("\(t(k)),skin_temp_c,\(String(format: "%.1f", v)),") }
        for m in data.manual.sorted(by: { $0.time < $1.time }) {
            rows.append("\(iso.string(from: m.time)),manual_\(m.kind),\(m.value),")
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("judgy-export.csv")
        guard (try? rows.joined(separator: "\n").write(to: out, atomically: true, encoding: .utf8)) != nil else { return nil }
        return out
    }
}
