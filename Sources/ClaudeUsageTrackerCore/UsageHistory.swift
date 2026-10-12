import Foundation

/// Appends each change in the synced usage to a TSV, so usage can be looked back on: what a
/// scheduled job cost of the 5-hour and weekly limits, not only what is left right now.
///
/// ~/Library/Application Support/ClaudeUsageTracker/usage-history.tsv
/// time, 5h utilization, 5h reset, 7d utilization, 7d reset. Raw values, not the rounded ones
/// the menu bar shows. A row is written only when a utilization changes.
enum UsageHistory {
    private static var last: (Double?, Double?)?

    static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClaudeUsageTracker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("usage-history.tsv")
    }()

    /// Called from the sync queue only, which is serial.
    static func record(_ data: Data) {
        struct Window: Decodable { let utilization: Double?; let resets_at: String? }
        struct Envelope: Decodable { let five_hour: Window?; let seven_day: Window? }
        guard let env = try? JSONDecoder().decode(Envelope.self, from: data) else { return }
        let now = (env.five_hour?.utilization, env.seven_day?.utilization)
        if let last = last, last == now { return }
        last = now

        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path,
                          contents: Data("time\tfive_hour\tfive_hour_resets\tseven_day\tseven_day_resets\n".utf8))
        }
        let fields = [ISO8601DateFormatter().string(from: Date()),
                      now.0.map { String($0) } ?? "", env.five_hour?.resets_at ?? "",
                      now.1.map { String($0) } ?? "", env.seven_day?.resets_at ?? ""]
        guard let h = try? FileHandle(forWritingTo: url) else { return }
        defer { try? h.close() }
        h.seekToEndOfFile()
        h.write(Data((fields.joined(separator: "\t") + "\n").utf8))
    }
}
