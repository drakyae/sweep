import SwiftUI

/// A sheet of paper that shows through the glass.
struct Paper: Identifiable, Hashable { let url: URL; let kind: FileKind; var id: URL { url } }

extension Item {
    /// What stands for this item inside a glass folder: a folder shows what it holds.
    var papers: [Paper] {
        kind == .dir ? liveInside.map { Paper(url: $0, kind: .of(ext: $0.pathExtension, type: nil)) } : [Paper(url: live, kind: kind)]
    }
}

/// The glass folder, 172 x 156 at scale 1. Everything is drawn at the size it is shown, so it stays sharp.
struct Folder: View {
    let glass: Glass
    var papers: [Paper] = []
    var scale: CGFloat = 1
    /// The front leans forward when you are on it.
    var open = false
    var symbol: String?
    var symbolColor = Color(hex: 0x5c3f00)
    var shadow = true

    private static let turn: [Double] = [-9, 7, -2]
    private static let place: [CGSize] = [.init(width: -26, height: 2), .init(width: 27, height: 4), .init(width: 0, height: -6)]

    var body: some View {
        let k = scale, front = Front(lean: open ? 26 : 13)
        ZStack(alignment: .topLeading) {
            back
            sheets
            // What is behind the front is seen through frosted glass.
            if k > 0.3, !papers.isEmpty {
                ZStack(alignment: .topLeading) { back; sheets.blur(radius: 5 * k) }.mask { front }
            }
            front.fill(LinearGradient(stops: [
                .init(color: glass.light.opacity(0.62), location: 0.34),
                .init(color: glass.light.opacity(0.9), location: 0.76),
                .init(color: glass.light, location: 1)], startPoint: .top, endPoint: .bottom))
            front.fill(LinearGradient(colors: [.white.opacity(0.26), .clear], startPoint: .init(x: 0.5, y: 0.34), endPoint: .init(x: 0.5, y: 0.76)))
            front.stroke(.white.opacity(0.5), lineWidth: max(0.5, k))
            if let symbol {
                Image(systemName: symbol).font(.system(size: 46 * k, weight: .regular)).foregroundStyle(symbolColor)
                    .frame(width: 172 * k, height: 90 * k).offset(y: 62 * k)
            }
        }
        .frame(width: 172 * k, height: 156 * k, alignment: .topLeading)
        .compositingGroup()
        // One thing: when the folder travels, the sheets that come and go inside it travel too.
        .geometryGroup()
        .shadow(color: shadow ? glass.deep.opacity(0.26) : .clear, radius: 12 * k, y: 12 * k)
        .animation(.glide, value: open)
        .accessibilityHidden(true)
    }

    private var back: some View {
        RoundedRectangle(cornerRadius: 14 * scale, style: .continuous)
            .fill(LinearGradient(colors: [glass.light, glass.deep], startPoint: .top, endPoint: .bottom))
            .frame(width: 156 * scale, height: 138 * scale).offset(x: 8 * scale, y: 12 * scale)
            .frame(width: 172 * scale, height: 156 * scale, alignment: .topLeading)
    }

    private var sheets: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(papers.prefix(3).enumerated()), id: \.element.id) { i, paper in
                Thumb(url: paper.url, kind: paper.kind)
                    .frame(width: 80 * scale, height: 88 * scale)
                    .clipShape(.rect(cornerRadius: 4.5 * scale))
                    .padding(3 * scale)
                    .background(.white, in: .rect(cornerRadius: 7 * scale))
                    .shadow(color: .black.opacity(0.17), radius: 3.5 * scale, y: 2 * scale)
                    .rotationEffect(.degrees(Self.turn[i]))
                    .offset(x: (43 + Self.place[i].width) * scale, y: (14 + Self.place[i].height) * scale)
            }
        }
        .frame(width: 172 * scale, height: 156 * scale, alignment: .topLeading)
    }

    /// The front of the folder leaning towards you: a flat shape with its points in perspective.
    struct Front: Shape {
        var lean: Double
        var animatableData: Double { get { lean } set { lean = newValue } }

        func path(in rect: CGRect) -> Path {
            let k = rect.width / 172, a = lean * .pi / 180
            func at(_ x: Double, _ y: Double) -> CGPoint {
                let up = 106 - y, near = 420 / (420 - up * sin(a))
                return CGPoint(x: (86 + (x - 86) * near) * k, y: (156 - up * cos(a) * near) * k)
            }
            return Path { p in
                p.move(to: at(0, 14))
                p.addQuadCurve(to: at(14, 0), control: at(0, 0))
                p.addLine(to: at(58, 0))
                p.addQuadCurve(to: at(71, 6), control: at(66, 0))
                p.addLine(to: at(76, 12))
                p.addQuadCurve(to: at(88, 17), control: at(80, 17))
                p.addLine(to: at(158, 17))
                p.addQuadCurve(to: at(172, 31), control: at(172, 17))
                p.addLine(to: at(172, 90))
                p.addQuadCurve(to: at(156, 106), control: at(172, 106))
                p.addLine(to: at(16, 106))
                p.addQuadCurve(to: at(0, 90), control: at(0, 106))
                p.closeSubpath()
            }
        }
    }
}
