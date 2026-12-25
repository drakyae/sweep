import SwiftUI
import QuickLookThumbnailing

/// Real previews of the files, kept once made: a file in the Trash still shows its face.
@MainActor
final class Thumbs {
    static let shared = Thumbs()
    private let cache: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.countLimit = 1200; c.totalCostLimit = 700_000_000; return c }()
    private var none: Set<String> = []

    private func key(_ url: URL, _ side: CGFloat) -> String { "\(Int(side))\(url.path)" }
    func ready(_ url: URL, _ side: CGFloat) -> NSImage? { cache.object(forKey: key(url, side) as NSString) }

    func make(_ url: URL, _ kind: FileKind, _ side: CGFloat) async -> NSImage? {
        let key = key(url, side)
        if let image = cache.object(forKey: key as NSString) { return image }
        guard !none.contains(key) else { return nil }
        let look = await Task.detached { Look.of(url, kind) }.value
        if case .drawn = look { return nil }
        var made = look.isPage ? await Printer.shared.picture(url, look, side: side) : await Self.quick(url, side)
        // A document we could not read: macOS may know better.
        if made == nil, look.isPage, !Task.isCancelled { made = await Self.quick(url, side) }
        // The Mac trusts the name: a photo called ".raw" that is a JPEG is refused. What is inside says better.
        if made == nil, kind == .foto { made = await Task.detached { Self.photo(url, side) }.value }
        guard let image = made else {
            if !Task.isCancelled { none.insert(key) }
            return nil
        }
        cache.setObject(image, forKey: key as NSString, cost: image.representations.first.map { $0.pixelsWide * $0.pixelsHigh * 4 } ?? 0)
        return image
    }
    private static func quick(_ url: URL, _ side: CGFloat) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: 2, representationTypes: .thumbnail)
        return (try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)).map { NSImage(cgImage: $0.cgImage, size: .zero) }
    }

    nonisolated private static func photo(_ url: URL, _ side: CGFloat) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side * 2] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }

    /// A binned file keeps the face it had.
    func carry(_ from: URL, _ to: URL) {
        for side in [128.0, 560] {
            if let image = cache.object(forKey: key(from, side) as NSString) { cache.setObject(image, forKey: key(to, side) as NSString) }
        }
    }
    /// A folder read again may hold a new file with an old name.
    func forget() { cache.removeAllObjects(); none = [] }
}

/// The face of a file, filling the space it is given.
struct Thumb: View {
    let url: URL
    let kind: FileKind
    var side: CGFloat = 128
    @State private var made: (url: URL, image: NSImage)?

    private var image: NSImage? {
        if let made, made.url == url { return made.image }
        return Thumbs.shared.ready(url, side) ?? (side > 128 ? Thumbs.shared.ready(url, 128) : nil)
    }

    var body: some View {
        Color.clear
            .overlay(alignment: [.doc, .altro].contains(kind) ? .top : .center) {
                if let image {
                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                } else { Face(url: url, kind: kind) }
            }
            .background(.white)
            .clipped()
            .task(id: url) {
                // Real pictures only. For these the Mac has just a generic icon, so we draw our own.
                guard ![.audio, .zip, .app].contains(kind) else { return }
                if let image = await Thumbs.shared.make(url, kind, side) { made = (url, image) }
            }
            .accessibilityHidden(true)
    }
}

/// Files without a picture of their own: sound, disk images, archives and the rest.
private struct Face: View {
    let url: URL
    let kind: FileKind

    var body: some View {
        if url.pathExtension.lowercased() == "app" {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit).padding(4)
        } else {
            Canvas { context, size in draw(&context, size) }
        }
    }

    private func draw(_ c: inout GraphicsContext, _ size: CGSize) {
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ hex: UInt32) {
            c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(Color(hex: hex)))
        }
        let ground: UInt32 = switch kind {
        case .app: 0xe3ebfb
        case .zip: 0xdff1f6
        case .audio: 0xe9e3fb
        case .foto: 0xf6e4ee
        case .video: 0x23344f
        default: 0xe6e6e3
        }
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: ground)))
        // Drawn on 480 x 360 and enlarged to cover, like a photo.
        let k = max(size.width / 480, size.height / 360)
        c.translateBy(x: (size.width - 480 * k) / 2, y: (size.height - 360 * k) / 2)
        c.scaleBy(x: k, y: k)
        switch kind {
        case .app:
            rect(152, 62, 176, 176, 42, 0x3f78ee)
            var arrow = Path()
            arrow.move(to: .init(x: 240, y: 104)); arrow.addLine(to: .init(x: 240, y: 176))
            arrow.move(to: .init(x: 208, y: 146)); arrow.addLine(to: .init(x: 240, y: 178)); arrow.addLine(to: .init(x: 272, y: 146))
            arrow.move(to: .init(x: 196, y: 206)); arrow.addLine(to: .init(x: 284, y: 206))
            c.stroke(arrow, with: .color(.white), style: .init(lineWidth: 14, lineCap: .round, lineJoin: .round))
            rect(152, 268, 176, 28, 14, 0xb9cdf8)
        case .zip:
            rect(140, 58, 200, 244, 24, 0x3b9fbe)
            for i in 0..<7 { rect(i % 2 == 0 ? 222 : 240, 72 + Double(i) * 20, 18, 12, 3, 0xd5eef6) }
            rect(219, 214, 42, 56, 12, 0xffffff); rect(232, 240, 16, 18, 6, 0x3b9fbe)
        case .audio:
            for i in 0..<27 {
                let x = Double(i), h = 30 + abs(sin(x * 0.9) * cos(x * 0.31)) * 190
                rect(64 + x * 13, 180 - h / 2, 7, h, 3.5, i < 10 ? 0x6a4be0 : 0xb9a3f4)
            }
        case .video:
            var play = Path(); play.addLines([.init(x: 214, y: 140), .init(x: 214, y: 220), .init(x: 280, y: 180)]); play.closeSubpath()
            c.fill(play, with: .color(.white))
        case .foto:
            rect(120, 80, 240, 200, 26, 0xffffff)
            c.fill(Path(ellipseIn: CGRect(x: 282, y: 108, width: 42, height: 42)), with: .color(Color(hex: 0xf0b3d4)))
            var hills = Path(); hills.addLines([.init(x: 142, y: 256), .init(x: 206, y: 160), .init(x: 254, y: 224), .init(x: 282, y: 192), .init(x: 338, y: 256)]); hills.closeSubpath()
            c.fill(hills, with: .color(Color(hex: 0xe59ac6)))
        default:
            rect(150, 62, 170, 250, 14, 0xffffff)
            for i in 0..<6 { rect(176, 120 + Double(i) * 26, i % 3 == 2 ? 74 : 118, 9, 3, 0xd3d0c9) }
        }
    }
}
