import SwiftUI
import UniformTypeIdentifiers

/// The eight families of files, each with its own glass folder.
enum FileKind: String, CaseIterable, Hashable, Sendable {
    case video, dir, foto, app, audio, doc, zip, altro

    var name: String {
        switch self {
        case .video: return "Video"
        case .dir:   return "Cartelle"
        case .foto:  return "Foto"
        case .app:   return "Installer"
        case .audio: return "Audio"
        case .doc:   return "Documenti"
        case .zip:   return "Archivi"
        case .altro: return "Altro"
        }
    }

    /// Light and deep tone of the glass.
    var glass: Glass {
        switch self {
        case .video: return Glass(0x5b98fa, 0x2c68d8)
        case .dir:   return Glass(0x7583c9, 0x3c4a90)
        case .foto:  return Glass(0xee8fc4, 0xc65a98)
        case .app:   return Glass(0xa29db8, 0x625c7c)
        case .audio: return Glass(0xb39bf5, 0x7d5fd8)
        case .doc:   return Glass(0xd3ad86, 0xa27748)
        case .zip:   return Glass(0x6fcbe4, 0x2b8fae)
        case .altro: return Glass(0xbdbeb9, 0x8e8f8a)
        }
    }

    var color: Color { glass.light }

    private static let installers: Set<String> = ["dmg", "pkg", "mpkg", "iso", "app", "xip", "msi", "exe"]
    private static let archives: Set<String> = ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "sit"]
    private static let raw: Set<String> = ["json", "xml", "csv", "html", "htm", "plist", "log", "yml", "yaml", "ics", "vcf",
                                            // For macOS "ts" is a video format of TV recorders. In a folder it is code.
                                            "ts", "css"]

    /// The extension decides first: a disk image counts as an archive for macOS, but for you it installs something.
    static func of(ext: String, type: UTType?) -> FileKind {
        let ext = ext.lowercased()
        if installers.contains(ext) { return .app }
        if archives.contains(ext) { return .zip }
        if raw.contains(ext) { return .altro }
        guard let type = type ?? UTType(filenameExtension: ext) else { return .altro }
        if type.conforms(to: .image) { return .foto }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .audiovisualContent) { return .video }
        if type.conforms(to: .sourceCode) || type.conforms(to: .font) { return .altro }
        if type.conforms(to: .archive) { return .zip }
        let documents: [UTType] = [.pdf, .text, .presentation, .spreadsheet, .compositeContent, .epub]
        return documents.contains { type.conforms(to: $0) } ? .doc : .altro
    }
}

struct Glass: Hashable, Sendable {
    let light: Color
    let deep: Color
    init(_ light: UInt32, _ deep: UInt32) { self.light = Color(hex: light); self.deep = Color(hex: deep) }

    static let all = Glass(0x8d9096, 0x4a4d52)
    static let tips = Glass(0xf3c64a, 0xd29a17)
    static let trash = Glass(0xf47a62, 0xc93a22)
}

/// One element of the folder, with everything the page says about it.
struct Item: Identifiable, Sendable {
    /// Stays the same when the folder is read again.
    let id: UUID
    let entry: FileEntry
    let kind: FileKind
    let bytes: Int64
    /// Folders only: how much each kind of file weighs in there, heaviest first.
    let mix: [Share]
    /// Folders only: a few files to show through the glass.
    let inside: [URL]
    let personal: Bool
    var hint: Hint?
    /// Where it is in the Trash, once binned.
    var place: URL?

    struct Share: Identifiable, Sendable { let kind: FileKind; let bytes: Int64; var id: FileKind { kind } }

    var name: String { entry.name }
    var url: URL { entry.url }
    /// Where the file is now.
    var live: URL { place ?? entry.url }
    /// The samples follow their folder into the Trash.
    var liveInside: [URL] {
        guard let place else { return inside }
        return inside.map { $0.path.hasPrefix(url.path + "/") ? place.appendingPathComponent(String($0.path.dropFirst(url.path.count + 1))) : $0 }
    }
    var home: String { Everywhere.name(entry.url.deletingLastPathComponent()) }
    var ext: String { kind == .dir ? "" : entry.url.pathExtension.uppercased() }
    var days: Int { Int(entry.ageInDays) }

    var source: String? {
        guard let label = entry.sourceLabel else { return nil }
        return label.hasPrefix("www.") ? String(label.dropFirst(4)) : label
    }

    var kindLine: String {
        kind == .dir ? "Cartella" : ext.isEmpty ? kind.name : "\(kind.name), \(ext)"
    }
}

/// Why the app thinks you may not need a file. Always something you can check.
enum Hint: Sendable, Equatable {
    case copy(of: UUID)
    case installed(app: URL)
    /// `checked`: every file in the archive was found in the folder, same name and same weight.
    case extracted(folder: UUID, checked: Bool)
    case habit(String)

    enum Family: Int, CaseIterable, Identifiable {
        case copy, installed, extracted, habit
        var id: Int { rawValue }

        var title: String {
            ["Doppioni", "App già installate", "Archivi già aperti", "Di solito li cestini"][rawValue]
        }
        var why: String {
            ["Stesso contenuto di un altro file", "Il programma è già sul Mac",
             "La cartella estratta è qui accanto", "Finora li hai quasi sempre cestinati"][rawValue]
        }
        var short: String {
            ["Copia identica", "App già installata", "Archivio già aperto", "Di solito li cestini"][rawValue]
        }
        var symbol: String {
            ["square.on.square", "arrow.down.to.line", "archivebox", "clock.arrow.circlepath"][rawValue]
        }
    }

    var family: Family {
        switch self {
        case .copy: return .copy
        case .installed: return .installed
        case .extracted: return .extracted
        case .habit: return .habit
        }
    }
}

/// Words and numbers, always written the same way.
enum Say {
    static func weight(_ bytes: Int64) -> String {
        let mb = Double(bytes) / 1_000_000
        if bytes == 0 { return "0 GB" }
        if mb >= 1000 { return String(format: "%.2f GB", mb / 1000).replacingOccurrences(of: ".", with: ",") }
        if mb < 1 { return "\(max(1, Int((mb * 1000).rounded()))) KB" }
        return "\(Int(mb.rounded())) MB"
    }

    static func age(_ days: Int) -> String {
        if days < 1 { return "Oggi" }
        if days == 1 { return "1 giorno" }
        if days < 14 { return "\(days) giorni" }
        if days < 45 { return "\(Int((Double(days) / 7).rounded())) settimane" }
        let months = Int((Double(days) / 30).rounded())
        if months < 12 { return "\(months) mesi" }
        let years = days / 365, rest = Int((Double(days % 365) / 30).rounded())
        if years < 1 { return "1 anno" }
        let base = years == 1 ? "1 anno" : "\(years) anni"
        if rest == 0 || rest == 12 { return base }
        return base + (rest == 1 ? " e 1 mese" : " e \(rest) mesi")
    }

    static func since(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date), to: Date()).day ?? 0
        if days < 1 { return "Aperta oggi" }
        return days == 1 ? "Aperta ieri" : "Aperta \(age(days)) fa"
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "it_IT")))
    }

    static func files(_ n: Int) -> String { n == 1 ? "1 file" : "\(n) file" }
    static func elements(_ n: Int) -> String { n == 1 ? "1 elemento" : "\(n) elementi" }
    /// Folders are not files: one is enough to say "elementi".
    static func count(_ items: [Item]) -> String {
        items.contains { $0.kind == .dir } ? elements(items.count) : files(items.count)
    }
}
