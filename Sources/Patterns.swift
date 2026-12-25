import Foundation

/// What the app learns from your choices: **only counters**, never the names
/// of the files. Two keys for each item, the extension and the site it came from.
final class Patterns {

    /// How many choices a category needs before the app says anything, and
    /// how much they must agree. Below these the app stays silent.
    private static let minimumDecisions = 5
    private static let minimumAgreement = 0.8

    struct Tally: Codable {
        var trashed = 0
        var kept = 0
        var total: Int { trashed + kept }
    }

    static let shared = Patterns(fileURL: defaultFileURL)

    private let fileURL: URL
    private var tallies: [String: Tally]

    init(fileURL: URL) {
        self.fileURL = fileURL
        let data = try? Data(contentsOf: fileURL)
        tallies = data.flatMap { try? JSONDecoder().decode([String: Tally].self, from: $0) } ?? [:]
    }

    private static var defaultFileURL: URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Sweep", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("patterns.json")
    }

    /// How many choices are in the memory. A file with both an extension and a source has two keys and counts once.
    var choicesLearned: Int {
        let sums = ["ext:", "from:"].map { kind in tallies.filter { $0.key.hasPrefix(kind) }.values.reduce(0) { $0 + $1.total } }
        return sums.max() ?? 0
    }

    // MARK: Record

    func record(_ entry: FileEntry, _ decision: Decision) {
        guard decision != .postpone else { return }
        for key in Self.keys(for: entry) {
            var tally = tallies[key] ?? Tally()
            if decision == .trash { tally.trashed += 1 } else { tally.kept += 1 }
            tallies[key] = tally
        }
        save()
    }

    /// Taking a choice back also removes what it taught, otherwise the
    /// memory would keep decisions you have withdrawn.
    func forget(_ entry: FileEntry, _ decision: Decision) {
        guard decision != .postpone else { return }
        for key in Self.keys(for: entry) {
            guard var tally = tallies[key] else { continue }
            if decision == .trash { tally.trashed = max(0, tally.trashed - 1) }
            else { tally.kept = max(0, tally.kept - 1) }
            if tally.total == 0 { tallies[key] = nil } else { tallies[key] = tally }
        }
        save()
    }

    func reset() {
        tallies = [:]
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: Advise

    func hint(for entry: FileEntry) -> Advice? {
        // The source is more precise than the extension: when it qualifies, it wins.
        for key in Self.keys(for: entry) {
            guard let tally = tallies[key], tally.total >= Self.minimumDecisions else { continue }

            let winner = max(tally.trashed, tally.kept)
            guard Double(winner) / Double(tally.total) >= Self.minimumAgreement else { continue }

            let noun = tally.total == 1 ? "file" : "file"
            let what = key.hasPrefix("ext:")
                ? "\(noun) .\(key.dropFirst(4))"
                : "\(noun) da \(key.dropFirst(5))"

            return tally.trashed > tally.kept
                ? Advice(leaning: .discard,
                         text: "Hai cestinato \(tally.trashed) \(what) su \(tally.total)")
                : Advice(leaning: .keep,
                         text: "Hai tenuto \(tally.kept) \(what) su \(tally.total)")
        }
        return nil
    }

    // MARK: Keys

    /// Source first, then extension: the order is the priority.
    static func keys(for entry: FileEntry) -> [String] {
        var keys: [String] = []
        if let source = entry.sourceLabel, source.contains(".") {
            keys.append("from:\(source.lowercased())")
        }
        let extension_ = entry.url.pathExtension.lowercased()
        if !entry.isDirectory, !extension_.isEmpty {
            keys.append("ext:\(extension_)")
        }
        return keys
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(tallies) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
