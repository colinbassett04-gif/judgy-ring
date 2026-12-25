import Foundation

/// Keeps a rolling log of every packet in and out, so if the R09+ firmware
/// behaves differently you can export the log and see exactly what happened.
@MainActor
final class PacketLog {
    enum Direction: String { case tx = "→", rx = "←", v2tx = "⇒", v2rx = "⇐", note = "•" }

    private(set) var lines: [String] = []
    private let maxLines = 4000
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    func add(_ dir: Direction, _ data: Data) {
        append("\(formatter.string(from: Date())) \(dir.rawValue) \(Packet.hex(data))")
    }

    func note(_ text: String) {
        append("\(formatter.string(from: Date())) \(Direction.note.rawValue) \(text)")
    }

    private func append(_ line: String) {
        lines.append(line)
        if lines.count > maxLines { lines.removeFirst(lines.count - maxLines) }
    }

    func clear() { lines.removeAll() }

    func exportFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("judgy-packet-log.txt")
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
