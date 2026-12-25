import Foundation

/// Looks for a name in the folder you chose, down to the last folder inside it.
/// The names are read once, then every word you type is looked up in memory.
enum Everywhere {
    struct Entry: Sendable { let url: URL; let name: String; let folder: Bool; let bytes: Int64; let depth: Int }
    struct Found: Sendable { var urls: [URL]; var more: Bool }
    static let most = 300, folders = 16

    static func list(_ root: URL, hidden: Bool) -> [Entry] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey]
        // What is inside a program, or a photo library, is not yours to clean.
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                                          options: hidden ? [.skipsPackageDescendants] : [.skipsPackageDescendants, .skipsHiddenFiles],
                                                          errorHandler: { _, _ in true }) else { return [] }
        let library = home + "/Library"
        var all: [Entry] = []
        for case let url as URL in walker {
            if Task.isCancelled { break }
            let name = url.lastPathComponent
            if name == "node_modules" || url.path == library { walker.skipDescendants(); continue }
            let v = try? url.resourceValues(forKeys: keys), folder = v?.isDirectory == true && v?.isPackage != true
            if folder, name.hasPrefix(".") { walker.skipDescendants() }
            all.append(Entry(url: url, name: name, folder: folder, bytes: Int64(v?.totalFileAllocatedSize ?? 0), depth: walker.level))
        }
        return all
    }

    /// Never the folder you are in, nor the ones around it: binning them would take the ground away.
    static func find(_ words: [String], in all: [Entry], here: String) -> Found {
        let hits = all.filter { entry in
            words.allSatisfy { entry.name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
                && !(entry.folder && (here + "/").hasPrefix(entry.url.path + "/"))
        }
        // A folder has to be weighed: the ones nearest to the top come first.
        let dirs = hits.filter(\.folder).sorted { $0.depth < $1.depth }, files = hits.filter { !$0.folder }.sorted { $0.bytes > $1.bytes }
        return Found(urls: (dirs.prefix(folders) + files.prefix(most - folders)).map(\.url), more: dirs.count > folders || files.count > most - folders)
    }

    static var home: String { FileManager.default.homeDirectoryForCurrentUser.path }
    private static let standard: Set<String> = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public", "Applications", "Library"]

    /// The folders the Mac puts in your home, and the hidden files next to them: programs count on finding them.
    static func needed(_ url: URL, home: String = Everywhere.home) -> Bool {
        let name = url.lastPathComponent
        return url.path == home || url.deletingLastPathComponent().path == home && (standard.contains(name) || name.hasPrefix("."))
    }

    /// Your home is everything you have on this Mac.
    static func name(_ url: URL) -> String { url.path == home ? "Tutto il Mac" : FileManager.default.displayName(atPath: url.path) }

    /// "Clienti / 2026 / foto": where a file is, from the folder you chose down.
    static func place(_ url: URL, from root: URL) -> String {
        var at = url.deletingLastPathComponent(), names: [String] = []
        while at.path != root.path, at.path.count > root.path.count { names.insert(FileManager.default.displayName(atPath: at.path), at: 0); at.deleteLastPathComponent() }
        return names.isEmpty ? name(root) : names.joined(separator: " / ")
    }
}
