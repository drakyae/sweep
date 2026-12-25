import Foundation
import UniformTypeIdentifiers

enum FolderScanner {
    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey,
        .fileSizeKey, .totalFileAllocatedSizeKey,
        .contentModificationDateKey, .addedToDirectoryDateKey,
        .contentTypeKey, .localizedNameKey,
    ]

    /// Lists the first level of the folder. Subfolders stay single
    /// items: they are weighed later, in parallel.
    static func scan(_ folder: URL, includeHidden: Bool = false) -> [FileEntry] {
        let contents = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: Array(keys),
            options: includeHidden ? [] : [.skipsHiddenFiles]
        )
        return (contents ?? []).compactMap(entry(for:))
    }

    static func entry(for url: URL) -> FileEntry? {
        guard let v = try? url.resourceValues(forKeys: keys) else { return nil }

        let rawDirectory = v.isDirectory ?? false
        let isPackage = v.isPackage ?? false

        return FileEntry(
            url: url,
            name: v.localizedName ?? url.lastPathComponent,
            isDirectory: rawDirectory && !isPackage,
            dateAdded: v.addedToDirectoryDate,
            dateModified: v.contentModificationDate ?? .distantPast,
            whereFrom: whereFrom(url),
            contentType: v.contentType,
            // Folders and packages are weighed recursively: size stays nil.
            size: rawDirectory ? nil : Int64(v.totalFileAllocatedSize ?? v.fileSize ?? 0),
            childCount: nil
        )
    }

    /// macOS keeps the origin of every download in an extended attribute.
    /// It is a binary plist with [file url, page url].
    static func whereFrom(_ url: URL) -> String? {
        let attribute = "com.apple.metadata:kMDItemWhereFroms"

        return url.withUnsafeFileSystemRepresentation { pointer -> String? in
            guard let pointer else { return nil }
            let length = getxattr(pointer, attribute, nil, 0, 0, 0)
            guard length > 0 else { return nil }

            var data = Data(count: length)
            let read = data.withUnsafeMutableBytes { buffer in
                getxattr(pointer, attribute, buffer.baseAddress, length, 0, 0)
            }
            guard read > 0 else { return nil }

            guard let plist = try? PropertyListSerialization.propertyList(
                from: data, options: [], format: nil
            ) else { return nil }

            let values = (plist as? [Any])?.compactMap { $0 as? String } ?? []
            return values.first { !$0.isEmpty }
        }
    }
}

enum Trash {
    /// Moves to the Trash and returns where the file ended up, so it can be brought back.
    static func move(_ url: URL) throws -> URL? {
        var destination: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &destination)
        return destination as URL?
    }

    static func restore(from trashed: URL, to original: URL) throws {
        try FileManager.default.moveItem(at: trashed, to: original)
    }
}
