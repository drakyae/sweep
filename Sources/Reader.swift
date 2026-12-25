import Foundation
import Compression

/// Reads a folder and weighs everything in it before anything is shown, so the order never changes under your fingers.
enum Reader {

    enum Failure: Error { case locked }

    static func read(_ folder: URL, hidden: Bool, ids: [String: UUID] = [:], known only: Bool = false,
                     progress: @escaping @Sendable (Int, Int) -> Void) async throws -> [Item] {
        // `FolderScanner.scan` turns a refusal into an empty list: here the two are different screens.
        do { _ = try FileManager.default.contentsOfDirectory(atPath: folder.path) } catch { throw Failure.locked }

        let entries = FolderScanner.scan(folder, includeHidden: hidden).filter { !only || ids[$0.url.path] != nil }
        let total = entries.count
        var items: [Item] = []
        items.reserveCapacity(total)
        progress(0, total)

        await withTaskGroup(of: Item.self) { group in
            for entry in entries { group.addTask { await stoppable(entry, id: ids[entry.url.path]) } }
            for await item in group {
                items.append(item)
                if items.count % 8 == 0 || items.count == total { progress(items.count, total) }
            }
        }
        return hints(for: items)
    }

    /// Many threads weigh together, and they do not know when the wait is over: this tells them.
    final class Stop: @unchecked Sendable {
        private let lock = NSLock()
        private var on = false
        var asked: Bool { lock.withLock { on } }
        func ask() { lock.withLock { on = true } }
    }
    static func stoppable(_ entry: FileEntry, id: UUID?) async -> Item {
        let stop = Stop()
        return await withTaskCancellationHandler { item(for: entry, id: id, stop: stop) } onCancel: { stop.ask() }
    }

    static func item(for source: FileEntry, id: UUID? = nil, stop: Stop = Stop()) -> Item {
        var entry = source
        let kind: FileKind = entry.isDirectory ? .dir
            : FileKind.of(ext: entry.url.pathExtension, type: entry.contentType)
        var mix: [Item.Share] = [], inside: [URL] = []

        if entry.size == nil {
            let look = weigh(entry.url, stop)
            entry.size = look.bytes
            entry.childCount = look.children
            if kind == .dir { mix = look.mix; inside = look.samples }
        }
        return Item(id: id ?? entry.id, entry: entry, kind: kind, bytes: entry.size ?? 0, mix: mix, inside: inside,
                    personal: Advisor.isPersonal(entry), hint: nil)
    }

    /// What a walk through a folder gives: the weight, what it is made of and what to show through the glass.
    private struct Load: Sendable {
        var total: Int64 = 0, byKind: [FileKind: Int64] = [:], best: [FileKind: [URL]] = [:]

        mutating func add(_ file: URL, _ v: URLResourceValues) {
            let size = Int64(v.totalFileAllocatedSize ?? v.fileSize ?? 0), kind = FileKind.of(ext: file.pathExtension, type: v.contentType)
            total += size
            byKind[kind, default: 0] += size
            if !file.lastPathComponent.hasPrefix("."), (best[kind]?.count ?? 0) < 3 { best[kind, default: []].append(file) }
        }
        mutating func add(_ other: Load) {
            total += other.total
            byKind.merge(other.byKind, uniquingKeysWith: +)
            best.merge(other.best) { Array(($0 + $1).prefix(3)) }
        }
    }
    private static let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey, .contentTypeKey]

    private static func weigh(_ url: URL, _ stop: Stop) -> (bytes: Int64, children: Int, mix: [Item.Share], samples: [URL]) {
        let fm = FileManager.default
        let children = (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]).count) ?? 0
        let load = walk(url, split: 2, stop)
        let mix = load.byKind.filter { $0.value > 0 }.map { Item.Share(kind: $0.key, bytes: $0.value) }.sorted { $0.bytes > $1.bytes }
        // Pictures say more than anything else through the glass, then videos and pages.
        let samples = Array([FileKind.foto, .video, .doc, .audio, .zip, .app, .altro].flatMap { load.best[$0] ?? [] }.prefix(3))
        return (load.total, children, mix, samples)
    }

    /// The first levels are shared out between the cores: "Documenti" alone may hold most of what is on the Mac.
    private static func walk(_ url: URL, split: Int, _ stop: Stop) -> Load {
        guard !stop.asked else { return Load() }
        var load = Load()
        if split > 0 {
            var dirs: [URL] = []
            for one in (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys) + [.isDirectoryKey])) ?? [] {
                guard let v = try? one.resourceValues(forKeys: keys.union([.isDirectoryKey])) else { continue }
                if v.isDirectory == true { dirs.append(one) } else if v.isRegularFile == true { load.add(one, v) }
            }
            guard !dirs.isEmpty else { return load }
            let list = dirs, lock = NSLock()
            nonisolated(unsafe) var parts = [Load?](repeating: nil, count: list.count)
            DispatchQueue.concurrentPerform(iterations: list.count) { i in
                let part = walk(list[i], split: split - 1, stop)
                lock.withLock { parts[i] = part }
            }
            for part in parts { if let part { load.add(part) } }
            return load
        }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else { return load }
        for case let file as URL in walker {
            if stop.asked { break }
            guard let v = try? file.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            load.add(file, v)
        }
        return load
    }

    // MARK: Suggestions

    /// Below this a suggestion costs more attention than it gives back.
    static let floor: Int64 = 1_000_000

    static func hints(for source: [Item]) -> [Item] {
        var items = source
        let copies = identicalCopies(in: items)
        let folders = Dictionary(items.filter { $0.kind == .dir }.map { ($0.name.lowercased(), $0.id) },
                                 uniquingKeysWith: { first, _ in first })

        for i in items.indices {
            let item = items[i]
            guard !item.personal, item.kind != .dir, item.bytes >= floor else { continue }
            if let original = copies[item.id] {
                items[i].hint = .copy(of: original)
            } else if item.kind == .app, item.ext != "APP", let app = Installed.app(for: item.name) {
                items[i].hint = .installed(app: app)
            } else if item.kind == .zip, let id = folders[archiveStem(item.name).lowercased()],
                      let folder = items.first(where: { $0.id == id }) {
                // A folder that no longer matches its archive has been worked on: the archive may be the only original.
                switch item.ext == "ZIP" ? Archive.matches(item.url, folder.url) : nil {
                case .some(true): items[i].hint = .extracted(folder: id, checked: true)
                case .some(false): break
                case .none: items[i].hint = .extracted(folder: id, checked: false)
                }
            }
        }
        return items
    }

    /// What you usually do with this kind of file. Read when the folder opens, not at every choice.
    static func habits(in source: [Item]) -> [Item] {
        var items = withoutHabits(source)
        for i in items.indices {
            guard items[i].hint == nil, !items[i].personal, items[i].kind != .dir, items[i].bytes >= floor,
                  let advice = Patterns.shared.hint(for: items[i].entry), advice.leaning == .discard else { continue }
            items[i].hint = .habit(advice.text)
        }
        return items
    }

    static func withoutHabits(_ source: [Item]) -> [Item] {
        source.map { item in
            guard case .habit = item.hint else { return item }
            var item = item
            item.hint = nil
            return item
        }
    }

    /// "Same content" is said only after reading both files to the end. Same weight and extension come first,
    /// so almost nothing gets that far.
    private static func identicalCopies(in items: [Item]) -> [UUID: UUID] {
        let clusters = Dictionary(grouping: items.filter { $0.kind != .dir && $0.bytes >= floor && !isPackage($0) }) {
            "\($0.entry.url.pathExtension.lowercased())#\($0.bytes)"
        }
        var result: [UUID: UUID] = [:]
        for cluster in clusters.values where cluster.count > 1 {
            // The one without "(1)" or "copia" is the original; if none stands out, the oldest.
            let ordered = cluster.sorted {
                let a = isMarkedCopy($0.name), b = isMarkedCopy($1.name)
                return a == b ? $0.entry.referenceDate < $1.entry.referenceDate : !a
            }
            var originals: [Item] = []
            for item in ordered {
                if let twin = originals.first(where: { FileManager.default.contentsEqual(atPath: $0.url.path, andPath: item.url.path) }) {
                    result[item.id] = twin.id
                } else { originals.append(item) }
            }
        }
        return result
    }

    private static func isPackage(_ item: Item) -> Bool { item.entry.childCount != nil }

    private static func isMarkedCopy(_ name: String) -> Bool {
        // Never a plain number at the end: IMG_1234 is not a copy of IMG_1235.
        (name as NSString).deletingPathExtension
            .range(of: #"(\s*\(\d+\)|\s+cop(ia|y)(\s+\d+)?)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// "progetto.tar.gz" and "progetto.zip" both open into "progetto".
    private static func archiveStem(_ name: String) -> String {
        let stem = (name as NSString).deletingPathExtension
        return stem.lowercased().hasSuffix(".tar") ? (stem as NSString).deletingPathExtension : stem
    }
}

/// The programs already on the Mac.
enum Installed {
    private static let apps: [(name: String, url: URL)] = {
        ["/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"].flatMap { path in
            ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "app" }.map { (plain($0.deletingPathExtension().lastPathComponent), $0) }
        }
    }()

    /// Only a name that is the same: "Google-Earth" is not "Google Chrome", and a missed hint costs nothing.
    static func app(for installer: String) -> URL? {
        let name = plain((installer as NSString).deletingPathExtension)
        return name.count >= 4 ? apps.first { $0.name == name }?.url : nil
    }

    static func version(_ app: URL) -> String? { Bundle(url: app)?.infoDictionary?["CFBundleShortVersionString"] as? String }

    private static let noise: Set<String> = ["v", "x", "mac", "macos", "osx", "arm", "aarch", "intel", "silicon", "apple", "universal",
                                             "installer", "install", "setup", "latest", "release", "stable", "dmg"]

    /// The name without version and system: "02_RapidRAW_v1.5.9_macos-14_aarch64" is "rapidraw".
    static func plain(_ text: String) -> String {
        var name = ""
        for piece in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            if piece.first!.isNumber, !name.isEmpty { break }
            let word = String(piece.drop { $0.isNumber }.prefix { $0.isLetter })
            if !noise.contains(word) { name += word }
            if piece.last!.isNumber, !name.isEmpty { break }
        }
        return name
    }
}

/// Reads the index of a zip, without opening it, and looks for the same files in the folder.
enum Archive {
    static func matches(_ zip: URL, _ folder: URL) -> Bool? {
        guard let files = index(of: zip), !files.isEmpty else { return nil }
        let head = folder.lastPathComponent + "/"
        let base = files.allSatisfy { $0.name.hasPrefix(head) } ? folder.deletingLastPathComponent() : folder
        return files.allSatisfy { file in
            let v = try? base.appendingPathComponent(file.name).resourceValues(forKeys: [.fileSizeKey])
            return v?.fileSize == file.size
        }
    }

    /// The parts asked for, opened in memory. Nothing is written on disk.
    static func open(_ url: URL, most: Int = 40_000_000, _ wanted: (String) -> Bool) -> [String: Data] {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped), let files = index(of: url, data) else { return [:] }
        var out: [String: Data] = [:]
        for file in files where wanted(file.name) && file.size <= most {
            func number(_ at: Int) -> Int { Int(data[at]) | Int(data[at + 1]) << 8 }
            guard file.at + 30 <= data.count else { continue }
            let from = file.at + 30 + number(file.at + 26) + number(file.at + 28)
            guard from + file.packed <= data.count else { continue }
            let packed = data.subdata(in: from..<from + file.packed)
            if number(file.at + 8) == 0 { out[file.name] = packed; continue }
            var part = Data(count: max(1, file.size))
            let got = part.withUnsafeMutableBytes { to in packed.withUnsafeBytes { from in
                compression_decode_buffer(to.bindMemory(to: UInt8.self).baseAddress!, file.size,
                                          from.bindMemory(to: UInt8.self).baseAddress!, packed.count, nil, COMPRESSION_ZLIB)
            } }
            if got == file.size { out[file.name] = part }
        }
        return out
    }

    /// Nil when the index is not one we can read for sure.
    private static func index(of url: URL, _ open: Data? = nil) -> [(name: String, size: Int, packed: Int, at: Int)]? {
        guard let data = open ?? (try? Data(contentsOf: url, options: .alwaysMapped)), data.count > 22 else { return nil }
        func number(_ at: Int, _ bytes: Int) -> Int { (0..<bytes).reduce(0) { $0 | Int(data[at + $1]) << (8 * $1) } }
        var end = data.count - 22
        let stop = max(0, data.count - 65_557)
        while end >= stop, number(end, 4) != 0x0605_4b50 { end -= 1 }
        guard end >= stop else { return nil }
        let count = number(end + 10, 2)
        var at = number(end + 16, 4)
        guard count != 0xffff, at != 0xffff_ffff else { return nil }
        var files: [(String, Int, Int, Int)] = []
        for _ in 0..<count {
            guard at + 46 <= data.count, number(at, 4) == 0x0201_4b50 else { return nil }
            let size = number(at + 24, 4), long = number(at + 28, 2), skip = number(at + 30, 2) + number(at + 32, 2)
            guard at + 46 + long <= data.count, size != 0xffff_ffff,
                  let name = String(data: data[(at + 46)..<(at + 46 + long)], encoding: .utf8) else { return nil }
            if !name.hasSuffix("/"), !name.hasPrefix("__MACOSX/"), !name.hasSuffix(".DS_Store") { files.append((name, size, number(at + 20, 4), number(at + 42, 4))) }
            at += 46 + long + skip
        }
        return files
    }
}
