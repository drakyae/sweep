import SwiftUI

/// Draws the icon of the app: the whole tile is a glass folder, with the files coming out of it.
/// Every size is drawn again, never scaled down, and the small ones say less so they stay clear.
@main struct MakeIcon {
    @MainActor static func main() {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let side = points * scale, name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
                guard let data = png(side) else { print("not drawn: \(name)"); exit(1) }
                do { try data.write(to: out.appendingPathComponent(name)) } catch { print(error); exit(1) }
            }
        }
        print("iconset in \(out.path)")
    }

    @MainActor private static func png(_ side: Int) -> Data? {
        let detail: Detail = side >= 128 ? .full : side >= 32 ? .plain : .least
        let renderer = ImageRenderer(content: Icon(detail: detail))
        renderer.scale = Double(side) / 1024
        guard let image = renderer.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
}

/// `full` has three files with something on them, `plain` only their colours, `least` one white sheet.
enum Detail { case full, plain, least }

/// On a page of 1024, with the margin macOS wants around the tile.
struct Icon: View {
    let detail: Detail
    private let tile = RoundedRectangle(cornerRadius: 186, style: .continuous)

    var body: some View {
        let front = Front(step: detail == .full ? 84 : 104).path(in: CGRect(x: 0, y: detail == .full ? 384 : 372, width: 824, height: 456))
        // Where the front begins, on the height of the tile.
        let edge = UnitPoint(x: 0.5, y: 0.46)
        ZStack {
            back
            files
            // What is behind the front is seen through frosted glass.
            ZStack { back; files.blur(radius: 46) }.frame(width: 824, height: 824).compositingGroup().mask { front }
            front.fill(LinearGradient(stops: [.init(color: hex(0x8dbaff, 0.34), location: 0), .init(color: hex(0x70a8ff, 0.72), location: 0.4),
                                              .init(color: hex(0x5a98fb, 0.97), location: 1)], startPoint: edge, endPoint: .bottom))
            // The upper edge of the glass, only inside it and in a pale blue: light on the glass, not an outline.
            front.stroke(LinearGradient(colors: [hex(0xd3e5ff, 0.58), hex(0xd3e5ff, 0)], startPoint: edge, endPoint: UnitPoint(x: 0.5, y: 0.8)),
                         lineWidth: detail == .full ? 11 : 26)
                .mask { front }
        }
        .frame(width: 824, height: 824).clipShape(tile)
        .overlay {
            tile.strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 4)
                .opacity(detail == .full ? 1 : 0)
        }
        .background { tile.fill(hex(0x2a62cf)).shadow(color: .black.opacity(0.26), radius: 14, y: 11) }
        .frame(width: 1024, height: 1024)
    }

    private var back: some View { fade(0x4585f2, 0x1a4db8, .top, .bottom) }

    private var files: some View {
        let photo = LinearGradient(colors: [hex(0xffb765), hex(0xf4669a), hex(0xa267ee)], startPoint: .topLeading, endPoint: .bottomTrailing), film = fade(0xc6f07c, 0x33bc9e, .topLeading, .bottomTrailing)
        return ZStack {
            switch detail {
            case .full:
                sheet(-13, -172, -44) { photo }
                sheet(12, 174, -36) { film }
                sheet(-2, 0, -100) { lines }
            case .plain:
                sheet(-13, -186, -50, border: 0) { photo }
                sheet(12, 188, -42, border: 0) { film }
                sheet(0, 0, -106, border: 0) { Color.white }
            case .least:
                sheet(0, 0, -84, border: 0, width: 440) { Color.white }
            }
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 30) {
            ForEach([1.0, 0.72, 0.9, 0.5], id: \.self) { part in Capsule().fill(hex(0xc6cad4)).frame(width: 214 * part, height: 24) }
        }
        .padding(42).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(.white)
    }

    private func sheet(_ turn: Double, _ x: Double, _ y: Double, border: Double = 16, width: Double = 330, @ViewBuilder _ face: () -> some View) -> some View {
        face().frame(width: width - border * 2, height: 400 - border * 2).clipShape(.rect(cornerRadius: 42 - border, style: .continuous))
            .padding(border).background(.white, in: .rect(cornerRadius: 42, style: .continuous)).compositingGroup()
            .shadow(color: hex(0x0b2a6b, detail == .full ? 0.3 : 0.4), radius: 18, y: 10).rotationEffect(.degrees(turn)).offset(x: x, y: y)
    }
}

/// The front of the folder: a tab on the left, then one soft step down.
private struct Front: Shape {
    let step: Double
    func path(in box: CGRect) -> Path {
        let x = box.minX + box.width * 0.44, top = box.minY, low = top + step
        return Path { p in
            p.move(to: .init(x: box.minX - 10, y: top))
            p.addLine(to: .init(x: x - step * 0.9, y: top))
            p.addCurve(to: .init(x: x + step * 0.9, y: low), control1: .init(x: x - step * 0.05, y: top), control2: .init(x: x + step * 0.05, y: low))
            p.addLine(to: .init(x: box.maxX + 10, y: low))
            p.addLine(to: .init(x: box.maxX + 10, y: box.maxY)); p.addLine(to: .init(x: box.minX - 10, y: box.maxY))
            p.closeSubpath()
        }
    }
}

private func hex(_ value: UInt32, _ alpha: Double = 1) -> Color {
    Color(.sRGB, red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255, opacity: alpha)
}
private func fade(_ from: UInt32, _ to: UInt32, _ start: UnitPoint, _ end: UnitPoint) -> LinearGradient {
    LinearGradient(colors: [hex(from), hex(to)], startPoint: start, endPoint: end)
}
