import Foundation
import UniformTypeIdentifiers

/// What you decided to do with an item.
enum Decision { case trash, keep, postpone }

/// An item of the folder you are in: a file, a package (.app) or a folder.
struct FileEntry: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    /// True only for folders you can open. Packages (.app, .rtfd) count as files.
    let isDirectory: Bool
    let dateAdded: Date?
    let dateModified: Date
    let whereFrom: String?
    let contentType: UTType?
    /// nil until the recursive scan has weighed the folder.
    var size: Int64?
    var childCount: Int?

    /// Finder calls it "Date Added": for a download it says more than
    /// the modification date of the original file.
    var referenceDate: Date { dateAdded ?? dateModified }

    var ageInDays: Double {
        max(0, Date().timeIntervalSince(referenceDate) / 86_400)
    }

    /// The domain the file was downloaded from: often enough to decide.
    var sourceLabel: String? {
        guard let whereFrom, !whereFrom.isEmpty else { return nil }
        if let host = URL(string: whereFrom)?.host { return host }
        return whereFrom.count > 50 ? String(whereFrom.prefix(50)) + "…" : whereFrom
    }

    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }
}
