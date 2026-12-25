import SwiftUI
import AVKit
import PDFKit
import Quartz

/// A file seen big. Its face leaves the place where it is, grows to its full shape and goes back there.
/// What it will look like is known before it leaves, so nothing changes on the way. Once it has landed
/// the real thing takes over: videos and sounds play, pages turn.
struct Zoomed: View {
    @ObservedObject var desk: Desk
    let page: CGSize
    @State private var shown: Item?
    @State private var part = 0.0
    @State private var landed = false
    @State private var from: CGRect?
    @State private var look = Look.drawn
    /// The picture of the small face, and the sharp one that covers it.
    @State private var small: NSImage?
    @State private var big: NSImage?
    @State private var sharp = false
    @State private var player: AVPlayer?
    @State private var trip = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let item = shown {
                let end = target
                Color(hex: 0x0f1012, 0.93).opacity(part).onTapGesture { desk.zoom(nil) }.allowsHitTesting(desk.zoomed != nil)
                Flying(part: part, from: from, to: end, radius: desk.mode == .swipe && !desk.inBin ? 14 : 12, item: item,
                       small: small, big: big, sharp: sharp ? 1 : 0, sheet: look.isSheet)
                    .allowsHitTesting(false)
                if landed { live(item).clipShape(.rect(cornerRadius: 18)).frame(width: end.width, height: end.height).position(x: end.midX, y: end.midY)
                    .allowsHitTesting(item.kind != .foto).transition(.asymmetric(insertion: .opacity, removal: .identity)) }
                if landed, item.kind == .audio, let player {
                    Player(player: player, bar: true).frame(width: 480, height: 44).clipShape(.rect(cornerRadius: 12))
                        .position(x: end.midX, y: end.maxY + 36).transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                Button { desk.zoom(nil) } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 42, height: 42) }
                    .buttonStyle(Press(fill: Color(hex: 0x38393b), over: Color(hex: 0x515255), text: .white))
                    .help("Chiudi").accessibilityLabel("Chiudi")
                    .padding(.top, 12).padding(.trailing, 20).opacity(part)
            }
        }
        .frame(width: page.width, height: page.height, alignment: .topTrailing)
        .onChange(of: desk.zoomed?.id) {
            if let item = desk.zoomed, item.kind != .dir { open(item) } else if shown != nil { close() }
        }
        .task(id: shown?.id) { await prepare() }
    }

    // MARK: There and back

    private func open(_ item: Item) {
        trip += 1
        var still = Transaction(); still.disablesAnimations = true
        if shown?.id != item.id {
            withTransaction(still) {
                look = Look.of(item.live, item.kind)
                small = drawn(item) ? nil : Thumbs.shared.ready(item.live, 560) ?? Thumbs.shared.ready(item.live, 128)
                // A sheet is drawn again for its width, so it changes on the way. A photo is the same: it gets sharp on arrival.
                big = look.isSheet ? Thumbs.shared.ready(item.live, 1400) : nil
                sharp = big != nil
                part = 0; landed = false; player = nil
                from = Frames.all["face \(item.id)"]
                shown = item
                desk.lifted = from == nil ? nil : item.id
            }
        }
        let mine = trip
        // The first frame is the small face itself, in its place.
        DispatchQueue.main.async {
            guard mine == trip else { return }
            withAnimation(.flight) { part = 1 } completion: {
                if mine == trip { withAnimation(.tint) { landed = true } }
            }
        }
    }

    private func close() {
        trip += 1
        let mine = trip
        player?.pause()
        var still = Transaction(); still.disablesAnimations = true
        withTransaction(still) { 
            landed = false
            if let item = shown {
                from = Frames.all["face \(item.id)"]
                // Opened before its small picture was there: now it goes back to that one.
                if small != nil, let ready = Thumbs.shared.ready(item.live, 560) { small = ready }
            }
        }
        withAnimation(.flight) { part = 0 } completion: {
            guard mine == trip else { return }
            withTransaction(still) { shown = nil; desk.lifted = nil; small = nil; big = nil; sharp = false; player = nil }
        }
    }

    private func prepare() async {
        guard let item = shown else { return }
        if item.kind == .video || item.kind == .audio {
            let asset = AVURLAsset(url: item.live)
            // What the Mac cannot play stays a picture.
            if (try? await asset.load(.isPlayable)) == true, !Task.isCancelled { player = AVPlayer(playerItem: AVPlayerItem(asset: asset)) }
        }
        guard !drawn(item), big == nil else { return }
        let made = await Thumbs.shared.make(item.live, item.kind, 1400)
        // Never in the middle of the way.
        while part < 1 || !landed { try? await Task.sleep(for: .seconds(0.05)); if Task.isCancelled { return } }
        guard let made, !Task.isCancelled else { return }
        withAnimation(.glide) { if small == nil { small = made }; big = made }
        withAnimation(.tint) { sharp = true }
    }

    // MARK: Where it lands

    /// Under the bar with the X, never behind it.
    private var target: CGRect {
        let room = CGRect(x: 34, y: 66, width: page.width - 68, height: page.height - 100)
        func middle(_ w: Double, _ h: Double) -> CGRect { CGRect(x: room.midX - w / 2, y: room.midY - h / 2, width: w, height: h) }
        let sheet = min(Paperwork.width, room.width)
        switch look {
        case .web: return room
        case .office: return middle(sheet, room.height)
        case .words, .book, .letter, .font: return middle(sheet, min(room.height, big.map { sheet * $0.size.height / $0.size.width } ?? room.height))
        default:
            guard let size = small?.size, size.width > 0, size.height > 0 else {
                // No picture of its own, only our drawing. A sound has its controls below.
                return shown?.kind == .audio ? middle(480, 360).offsetBy(dx: 0, dy: -29) : middle(480, 360)
            }
            let k = min(room.width / size.width, room.height / size.height)
            return middle(size.width * k, size.height * k)
        }
    }

    private func drawn(_ item: Item) -> Bool { [.audio, .zip, .app].contains(item.kind) }

    @ViewBuilder private func live(_ item: Item) -> some View {
        switch look {
        case .video: if let player { Player(player: player, bar: false) }
        case .pdf: Pages(url: item.live)
        case .office: Quick(url: item.live)
        case .words, .book, .letter, .font, .web, .film: Paperwork(url: item.live, look: look)
        case .picture, .drawn: EmptyView()
        }
    }

    /// The face on its way: the frame opens while the picture grows inside it, from the cut you see in the small one to the whole.
    private struct Flying: View, Animatable {
        var part: Double
        let from: CGRect?
        var to: CGRect
        let radius: Double
        let item: Item
        let small: NSImage?
        let big: NSImage?
        var sharp: Double
        let sheet: Bool

        nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, CGRect.AnimatableData> {
            get { .init(.init(part, sharp), to.animatableData) }
            set { part = newValue.first.first; sharp = newValue.first.second; to.animatableData = newValue.second }
        }

        var body: some View {
            // With no face to leave from it just comes up where it is.
            let start = from ?? to.insetBy(dx: to.width * 0.03, dy: to.height * 0.03)
            let now = CGRect(x: mix(start.minX, to.minX), y: mix(start.minY, to.minY), width: mix(start.width, to.width), height: mix(start.height, to.height))
            let edge: Alignment = [.doc, .altro].contains(item.kind) ? .top : .center
            ZStack(alignment: edge) {
                Color.white
                if let small { picture(small, start).opacity(sheet && big != nil ? 1 - over * sharp : 1) } else {
                    // Drawn once at its full size, then only made bigger.
                    Thumb(url: item.live, kind: item.kind, side: 560).frame(width: to.width, height: to.height)
                        .scaleEffect(max(now.width / max(1, to.width), now.height / max(1, to.height)))
                        .frame(width: now.width, height: now.height)
                }
                if let big { picture(big, start).opacity(sheet ? over * sharp : sharp) }
            }
            .frame(width: max(1, now.width), height: max(1, now.height), alignment: edge)
            .clipShape(.rect(cornerRadius: mix(radius, 18), style: .continuous))
            .position(x: now.midX, y: now.midY)
            .opacity(from == nil ? part : 1)
        }

        private var over: Double { max(0, min(1, (part - 0.15) / 0.5)) }
        private func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }

        private func picture(_ image: NSImage, _ start: CGRect) -> some View {
            let tall = image.size.height / max(1, image.size.width)
            // It covers the small frame, and is as wide as the big one.
            let width = mix(max(start.width, start.height / max(0.01, tall)), to.width)
            return Image(nsImage: image).resizable().interpolation(.high).frame(width: width, height: width * tall)
        }
    }

    private struct Player: NSViewRepresentable {
        let player: AVPlayer
        let bar: Bool
        func makeNSView(context: Context) -> AVPlayerView {
            let view = AVPlayerView()
            view.controlsStyle = bar ? .inline : .floating
            view.player = player
            // Black until it has a picture: the still stays in front until then.
            if !bar {
                view.alphaValue = 0
                context.coordinator.wait = view.observe(\.isReadyForDisplay, options: [.initial, .new]) { view, _ in
                    MainActor.assumeIsolated { if view.isReadyForDisplay { NSAnimationContext.runAnimationGroup { $0.duration = 0.2; view.animator().alphaValue = 1 } } }
                }
            }
            return view
        }
        final class Waiter { var wait: NSKeyValueObservation? }
        func makeCoordinator() -> Waiter { Waiter() }
        func updateNSView(_ view: AVPlayerView, context: Context) {}
        static func dismantleNSView(_ view: AVPlayerView, coordinator: Waiter) { coordinator.wait = nil; view.player = nil }
    }

    private struct Pages: NSViewRepresentable {
        let url: URL
        func makeNSView(context: Context) -> PDFView {
            let view = PDFView()
            view.displayMode = .singlePageContinuous
            view.displaysPageBreaks = false
            view.backgroundColor = .white
            view.document = PDFDocument(url: url)
            view.autoScales = true
            return view
        }
        func updateNSView(_ view: PDFView, context: Context) {}
    }

    private struct Quick: NSViewRepresentable {
        let url: URL
        func makeNSView(context: Context) -> QLPreviewView {
            let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
            view.shouldCloseWithWindow = false
            view.previewItem = url as NSURL
            return view
        }
        func updateNSView(_ view: QLPreviewView, context: Context) {}
        static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) { view.close() }
    }
}
