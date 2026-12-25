import Foundation

/// Remembers what was binned from here, so it can be recovered or emptied the next time too.
/// macOS does not let an app look inside the Trash: these are the only files Sweep can find in there.
struct BinFile {
    let url: URL

    static var standard: BinFile {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Sweep", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return BinFile(url: base.appendingPathComponent("bin.json"))
    }

    private struct Line: Codable {
        let from, to: URL
        let name, kind: String
        let bytes: Int64
        let folder: Bool
        let children: Int?
        let added: Date?
        let source: String?
        let mix: [String: Int64]
        let inside: [String]
    }

    func save(_ bin: [Item]) {
        let lines = bin.compactMap { item -> Line? in
            guard let place = item.place else { return nil }
            return Line(from: item.url, to: place, name: item.name, kind: item.kind.rawValue, bytes: item.bytes,
                        folder: item.entry.isDirectory, children: item.entry.childCount, added: item.entry.referenceDate,
                        source: item.entry.whereFrom, mix: Dictionary(uniqueKeysWithValues: item.mix.map { ($0.kind.rawValue, $0.bytes) }),
                        inside: item.inside.map { $0.path.replacingOccurrences(of: item.url.path + "/", with: "") })
        }
        try? JSONEncoder().encode(lines).write(to: url, options: .atomic)
    }

    /// What is no longer in the Trash is forgotten.
    func load() -> [Item] {
        guard let data = try? Data(contentsOf: url), let lines = try? JSONDecoder().decode([Line].self, from: data) else { return [] }
        return lines.compactMap { line in
            guard FileManager.default.fileExists(atPath: line.to.path), let kind = FileKind(rawValue: line.kind) else { return nil }
            let entry = FileEntry(url: line.from, name: line.name, isDirectory: line.folder, dateAdded: line.added,
                                  dateModified: line.added ?? .now, whereFrom: line.source, contentType: nil,
                                  size: line.bytes, childCount: line.children)
            let mix = line.mix.compactMap { key, bytes in FileKind(rawValue: key).map { Item.Share(kind: $0, bytes: bytes) } }.sorted { $0.bytes > $1.bytes }
            return Item(id: entry.id, entry: entry, kind: kind, bytes: line.bytes, mix: mix,
                        inside: line.inside.map { line.to.appendingPathComponent($0) }, personal: Advisor.isPersonal(entry), hint: nil, place: line.to)
        }
    }
}
