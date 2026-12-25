import SwiftUI

/// The whole window. Its size decides how much the tabs and the preview can take.
struct Page: View {
    @ObservedObject var desk: Desk
    @State private var dropping = false

    var body: some View {
        GeometryReader { space in
            ZStack {
                Ink.window
                switch desk.stage {
                case .welcome: Welcome(desk: desk).transition(.lift)
                case .weighing: Weighing(desk: desk).transition(.lift)
                default: Sheet(desk: desk, size: space.size).transition(.lift)
                }
                ForEach(desk.flights) { FlightView(flight: $0) }.zIndex(2)
                if let item = desk.comparing { Compare(desk: desk, item: item).transition(.opacity).zIndex(3) }
                if desk.asking { AskEmpty(desk: desk).transition(.opacity).zIndex(3) }
                if let item = desk.zoomed, item.kind == .dir { Inside(desk: desk, item: item).transition(.opacity).zIndex(3) }
                Zoomed(desk: desk, page: space.size).zIndex(3)
                if dropping { DropVeil().transition(.opacity).zIndex(4) }
                if let toast = desk.toast {
                    Text(toast.text).font(.system(size: 14)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .background(Ink.text, in: .rect(cornerRadius: 13, style: .continuous))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, desk.selection.isEmpty ? 32 : 112)
                        .transition(.lift).id(toast.id).zIndex(5).allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: Frames.space)
        }
        .ignoresSafeArea()
        .frame(minWidth: 920, idealWidth: 1180, maxWidth: 1600, minHeight: 620, idealHeight: 780, maxHeight: 1040)
        .font(.system(size: 14)).foregroundStyle(Ink.text)
        .background(Lights())
        .preferredColorScheme(.light)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in desk.wake() }
        .dropDestination(for: URL.self) { urls, _ in
            guard let folder = urls.first(where: Self.isFolder) else { return false }
            desk.open(folder)
            return true
        } isTargeted: { over in withAnimation(.slide) { dropping = over } }
    }

    private static func isFolder(_ url: URL) -> Bool {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return v?.isDirectory == true && v?.isPackage != true
    }
}

/// Bar, tabs and the white sheet they open on.
private struct Sheet: View {
    @ObservedObject var desk: Desk
    let size: CGSize
    @AppStorage("sweep.paneWidth") private var wanted = 292.0
    @State private var dragged: Double?

    private var paneWidth: Double { min(max(264, dragged ?? wanted), min(500, size.width - 544)) }

    var body: some View {
        let ready = desk.stage == .ready
        // Inside the Trash, and among the results, the sheet takes the place of the tabs.
        let away = desk.inBin || desk.everywhere
        let joined = ready && !away && !desk.finished, low = size.height < 700
        let first = joined && desk.tab == desk.tabs.first, last = joined && desk.tab == desk.tabs.last
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                Bar(desk: desk)
                if ready {
                    Tabs(desk: desk, low: low, slim: size.width < 1060).padding(.horizontal, 20)
                        .frame(height: away ? 0 : low ? 58 : 112, alignment: .top).opacity(away ? 0 : 1)
                        .allowsHitTesting(!away).accessibilityHidden(away).zIndex(1)
                }
                content
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        UnevenRoundedRectangle(cornerRadii: .init(topLeading: first ? 0 : 20, bottomLeading: 20, bottomTrailing: 20,
                                                                  topTrailing: last ? 0 : 20), style: .continuous)
                            .fill(Ink.sheet)
                            // The corner goes flat only once the white tab has landed on it.
                            .animation(.easeOut(duration: 0.16).delay(first || last ? 0.24 : 0), value: desk.tab)
                    }
                    .padding([.horizontal, .bottom], 20)
            }
            if desk.menu != nil { Color.black.opacity(0.0001).onTapGesture { desk.show(nil) } }
            switch desk.menu {
            case .bin: BinMenu(desk: desk).padding(.top, 60).padding(.trailing, 72).transition(.menu)
            case .settings: SettingsMenu(desk: desk).padding(.top, 60).padding(.trailing, 20).transition(.menu)
            case .place:
                PlaceMenu(desk: desk).padding(.top, 60).padding(.leading, 88).frame(maxWidth: .infinity, alignment: .leading).transition(.menu)
            case nil: EmptyView()
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch desk.stage {
        case .empty:
            Nothing(glass: FileKind.dir.glass, title: "\(desk.folderName) è vuota", text: "Non c'è niente da decidere.") {
                if let up = desk.parentName { Button { desk.leave() } label: { Text("Torna a \(up)").bigLabel() }.buttonStyle(.primary) }
                else { Button { desk.pickFolder() } label: { Text("Scegli un'altra cartella").bigLabel() }.buttonStyle(.primary) }
            }
        case .locked:
            Nothing(glass: .all, symbol: "lock", title: "Sweep non può leggere \(desk.folderName)",
                    text: "Serve il tuo permesso. Attivalo nelle Impostazioni di Sistema, poi torna qui.") {
                Button { if desk.parentName == nil { desk.pickFolder() } else { desk.leave() } } label: {
                    Text(desk.parentName.map { "Torna a \($0)" } ?? "Scegli un'altra cartella").bigLabel()
                }
                    .buttonStyle(Press(fill: .white, over: Ink.buttonHover, radius: 14))
                Button {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)
                } label: { Text("Apri Impostazioni di Sistema").bigLabel() }.buttonStyle(.primary)
            }
        default:
            VStack(spacing: 8) {
                if !desk.ended || desk.searching { Tools(desk: desk).transition(.opacity) }
                HStack(spacing: 0) {
                    ZStack(alignment: .bottom) {
                        main
                        if !desk.selection.isEmpty {
                            SelectionBar(desk: desk).frame(maxWidth: 620).padding(.horizontal, 12).padding(.bottom, 12)
                                .transition(.offset(y: 130)).zIndex(1)
                        }
                    }
                    // A card thrown to the right passes over the column.
                    .zIndex(desk.mode == .swipe ? 1 : 0)
                    if let item = desk.focused {
                        Grip(width: paneWidth, dragged: $dragged) { wanted = $0 }
                        FilePane(desk: desk, item: item, short: size.height < 700, width: paneWidth).frame(width: paneWidth)
                            .transition(.offset(x: 16).combined(with: .opacity))
                    }
                }
            }
        }
    }

    @ViewBuilder private var main: some View {
        if desk.ended { End(desk: desk).transition(.opacity) }
        else if desk.mode == .swipe, !desk.inBin, let item = desk.focused {
            Stage(desk: desk, item: item, height: size.height).transition(.opacity)
        } else { FileList(desk: desk).tracked("list").transition(.opacity) }
    }
}

extension Text {
    func bigLabel() -> some View { font(.system(size: 14.5, weight: .medium)).padding(.horizontal, 20).frame(height: 44) }
}

/// The gap between list and preview is a handle. Its mark shows only when you are on it.
private struct Grip: View {
    let width: Double
    @Binding var dragged: Double?
    let done: (Double) -> Void
    @State private var hover = false
    @State private var start: Double?

    var body: some View {
        Capsule().fill(start == nil ? Color(hex: 0xa9aaa6) : Ink.text)
            .frame(width: 4, height: 44)
            .scaleEffect(y: start != nil ? 1.25 : hover ? 1 : 0.5)
            .opacity(hover || start != nil ? 1 : 0)
            .frame(maxWidth: 8, maxHeight: .infinity)
            .contentShape(.rect.inset(by: -2))
            .animation(.tint, value: hover)
            .onHover { hover = $0; if $0 { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { move in
                    if start == nil { start = width }
                    dragged = (start ?? width) - move.translation.width
                }
                .onEnded { _ in done(width); start = nil; dragged = nil })
            .onTapGesture(count: 2) { withAnimation(.slide) { done(292) } }
            .accessibilityLabel("Larghezza dell'anteprima")
    }
}

/// Which folder, what is new in it, what is in the Trash.
private struct Bar: View {
    @ObservedObject var desk: Desk

    var body: some View {
        HStack(spacing: 10) {
            // When it gets tight the weight goes first, then the folders further back, last the names are cut.
            ViewThatFits(in: .horizontal) {
                lead(weight: true, steps: .max)
                lead(weight: false, steps: .max)
                lead(weight: false, steps: 1)
            }
            // The names change together, coming from the side you are going to.
            .id(desk.folder)
            .transition(.asymmetric(insertion: .offset(x: desk.heading * 18).combined(with: .opacity), removal: .opacity.animation(.easeOut(duration: 0.12))))
            .frame(maxWidth: .infinity, alignment: .leading)
            pill
            Button { desk.show(desk.menu == .settings ? nil : .settings) } label: {
                Image(systemName: "gearshape").font(.system(size: 16)).frame(width: 42, height: 42)
            }
            .buttonStyle(Press(fill: desk.menu == .settings ? Ink.hover : .clear)).help("Impostazioni").accessibilityLabel("Impostazioni")
        }
        .padding(.leading, 86).padding(.trailing, 20)
        .frame(height: 66)
        .background(Handle())
    }

    private func lead(weight: Bool, steps: Int) -> some View {
        let open = desk.openItems.reduce(0) { $0 + $1.bytes }, back = desk.inBin ? [] : desk.trail
        return HStack(spacing: 10) {
            HStack(spacing: 0) {
                if !back.isEmpty { way(back, steps) }
                Button { desk.show(desk.menu == .place ? nil : .place) } label: {
                    HStack(spacing: 9) {
                        if back.isEmpty { Image(systemName: "folder").font(.system(size: 14.5)) }
                        Text(desk.folderName).font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                        if weight, desk.stage == .ready, !desk.everywhere { Weight(open).foregroundStyle(Ink.soft).lineLimit(1).fixedSize().animation(.slide, value: open) }
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color(hex: 0x66686c))
                    }
                    .padding(.horizontal, back.isEmpty ? 12 : 9).frame(height: 42)
                }
                .buttonStyle(Press(fill: desk.menu == .place ? Ink.hover : .clear))
                .accessibilityLabel("Cambia cartella, ora \(desk.folderName)")
            }
            if desk.waiting > 0 {
                HStack(spacing: 14) {
                    Text(desk.waiting == 1 ? "1 file nuovo" : "\(desk.waiting) file nuovi").fontWeight(.medium).monospacedDigit()
                    Button { desk.refresh() } label: { Text("Aggiorna").font(.system(size: 13.5, weight: .medium)).padding(.horizontal, 13).frame(height: 34) }
                        .buttonStyle(Press(fill: .white, over: Color(hex: 0xf3f6fd), radius: 9))
                }
                .lineLimit(1).fixedSize().padding(.leading, 15).padding(.trailing, 4).frame(height: 42)
                .background(Color(hex: 0xdfe9fc), in: .rect(cornerRadius: 13, style: .continuous)).transition(.menu)
            }
        }
    }

    /// The folders you came through, each one a click away.
    private func way(_ back: [URL], _ steps: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(back.enumerated()).suffix(steps), id: \.element) { i, url in
                Button { desk.leave(to: url) } label: {
                    HStack(spacing: 9) {
                        if i == max(0, back.count - steps) { Image(systemName: "folder").font(.system(size: 14.5)) }
                        Text(Everywhere.name(url)).font(.system(size: 15)).lineLimit(1).truncationMode(.middle)
                    }
                    .padding(.leading, i == max(0, back.count - steps) ? 12 : 9).padding(.trailing, 9).frame(height: 42)
                }
                .buttonStyle(Press(text: Ink.soft, textOver: Ink.text))
                .accessibilityLabel("Torna a \(Everywhere.name(url))")
                Text("/").font(.system(size: 15)).foregroundStyle(Color(hex: 0xa9aaa6)).accessibilityHidden(true)
            }
        }
    }

    private var pill: some View {
        let dark = desk.inBin, soft = dark ? Color.white : Ink.soft
        return HStack(spacing: 4) {
            Button { if desk.inBin { desk.leaveBin() } else { desk.show(desk.menu == .bin ? nil : .bin) } } label: {
                HStack(spacing: 10) {
                    Folder(glass: .trash, papers: desk.bin.suffix(3).flatMap { $0.papers.prefix(1) }, scale: 0.17, shadow: false).tracked("bin")
                    HStack(spacing: 4) {
                        if !desk.bin.isEmpty {
                            Weight(desk.binBytes).fontWeight(.semibold).animation(.slide, value: desk.binBytes)
                            Text("nel Cestino").foregroundStyle(soft)
                        } else if desk.freed > 0 {
                            Weight(desk.freed).fontWeight(.semibold); Text("liberati").foregroundStyle(soft)
                        } else { Text("Cestino vuoto").foregroundStyle(soft) }
                    }
                }
                .padding(.leading, 8).padding(.trailing, 10).frame(height: 34)
            }
            .buttonStyle(Press(fill: dark ? Ink.text : desk.menu == .bin ? Ink.window : .clear, over: dark ? Color(hex: 0x303236) : Ink.window,
                               text: dark ? .white : Ink.text, radius: 9))
            .disabled(desk.bin.isEmpty)
            if !desk.bin.isEmpty {
                Button { desk.ask(true) } label: { Text("Svuota").font(.system(size: 13.5, weight: .medium)).padding(.horizontal, 12).frame(height: 34) }
                    .buttonStyle(Press(fill: Color(hex: 0xeeeeeb), over: Color(hex: 0xe2e2df), radius: 9)).transition(.opacity)
            }
        }
        .lineLimit(1).fixedSize()
        .padding(4).background(.white, in: .rect(cornerRadius: 13, style: .continuous))
        .scaleEffect(desk.leaning == .trash ? 1.06 : 1).animation(.tint, value: desk.leaning)
        .keyframeAnimator(initialValue: 1.0, trigger: desk.bumps) { view, size in view.scaleEffect(size) } keyframes: { _ in
            CubicKeyframe(1, duration: 0.3); CubicKeyframe(1.07, duration: 0.16); CubicKeyframe(1, duration: 0.24)
        }
    }
}

/// One row of tabs: which files. The open one is a white piece that travels and joins the sheet.
struct Tabs: View {
    @ObservedObject var desk: Desk
    let low: Bool
    let slim: Bool

    var body: some View {
        let tabs = desk.tabs, at = tabs.firstIndex(of: desk.tab) ?? 0
        ZStack(alignment: .topLeading) {
            Piece(at: Double(at), count: tabs.count, left: at == 0 ? 0 : 1, right: at == tabs.count - 1 ? 0 : 1).fill(Ink.sheet)
                .opacity(desk.finished ? 0 : 1)
            HStack(spacing: 0) {
                ForEach(tabs, id: \.self) { tab in One(desk: desk, tab: tab, now: tab == desk.tab && !desk.finished, low: low, slim: slim) }
            }
            // Another folder has its own order: the tabs change where they are, they do not cross each other.
            .id(tabs).transition(.opacity)
        }
        .frame(height: low ? 58 : 112)
    }

    private struct One: View {
        @ObservedObject var desk: Desk
        let tab: Desk.Tab
        let now: Bool
        let low: Bool
        let slim: Bool
        @State private var hover = false

        var body: some View {
            let all = desk.inTab(tab), open = all.filter { !desk.settled($0) }.sorted { $0.bytes > $1.bytes }
            let bytes = open.reduce(0) { $0 + $1.bytes }
            Button { desk.go(tab) } label: {
                VStack(spacing: 0) {
                    if !low {
                        Folder(glass: glass, papers: papers(open), scale: 0.34, open: hover, symbol: tab == .tips ? "lightbulb" : nil)
                            .opacity(open.isEmpty ? 0.4 : 1).padding(.bottom, 8)
                    }
                    Text(desk.title(tab)).font(.system(size: slim ? 12.5 : 14, weight: .medium))
                        .foregroundStyle(now || hover ? Ink.text : Color(hex: 0x36383b))
                        // A heavier weight would move the letters: the name thickens in place instead.
                        .overlay { Text(desk.title(tab)).font(.system(size: slim ? 12.5 : 14, weight: .medium)).fixedSize().offset(x: 0.35).opacity(now ? 1 : 0) }
                        .frame(height: 17.5)
                    Group {
                        if all.isEmpty { Text("Nessuno") } else if open.isEmpty { Text("Fatto") } else { Weight(bytes).animation(.slide, value: bytes) }
                    }
                    .font(.system(size: slim ? 12 : 12.5)).foregroundStyle(Ink.soft).frame(height: 15.5)
                }
                .lineLimit(1).fixedSize()
                .padding(.bottom, 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .background {
                    RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.button).opacity(hover && !now ? 1 : 0)
                        .padding(.vertical, 4).padding(.horizontal, 3)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 }
            .animation(.tint, value: hover)
            .accessibilityAddTraits(now ? .isSelected : [])
        }

        private var glass: Glass {
            switch tab {
            case .all: return .all
            case .tips: return .tips
            case .kind(let kind): return kind.glass
            }
        }

        private func papers(_ open: [Item]) -> [Paper] {
            // "Tutti" shows one of each, so it does not look like the videos twice.
            let picked = tab == .all ? [FileKind.foto, .doc, .video].compactMap { kind in open.first { $0.kind == kind } } : Array(open.prefix(3))
            return Array(Set(picked.flatMap { $0.papers.prefix(1) })).sorted { $0.url.path < $1.url.path }
        }
    }

    private struct Piece: Shape {
        var at: Double
        let count: Int
        var left: Double
        var right: Double
        var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
            get { .init(at, .init(left, right)) }
            set { at = newValue.first; left = newValue.second.first; right = newValue.second.second }
        }

        func path(in r: CGRect) -> Path {
            let w = r.width / Double(count), a = at * w, b = a + w, h = r.height + 1, top = 18.0
            let l = 14 * max(0, min(1, left)), z = 14 * max(0, min(1, right))
            return Path { p in
                p.move(to: .init(x: a - l, y: h))
                p.addQuadCurve(to: .init(x: a, y: h - l), control: .init(x: a, y: h))
                p.addLine(to: .init(x: a, y: top))
                p.addArc(tangent1End: .init(x: a, y: 0), tangent2End: .init(x: a + top, y: 0), radius: top)
                p.addLine(to: .init(x: b - top, y: 0))
                p.addArc(tangent1End: .init(x: b, y: 0), tangent2End: .init(x: b, y: top), radius: top)
                p.addLine(to: .init(x: b, y: h - z))
                p.addQuadCurve(to: .init(x: b + z, y: h), control: .init(x: b, y: h))
                p.closeSubpath()
            }
        }
    }
}

/// The window's own buttons, brought to the middle of the bar.
private struct Lights: NSViewRepresentable {
    func makeNSView(context: Context) -> Holder { Holder() }
    func updateNSView(_ view: Holder, context: Context) { view.place() }

    final class Holder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            window.backgroundColor = NSColor(Ink.window)
            for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                         NSWindow.didExitFullScreenNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(place), name: name, object: window)
            }
            place()
            DispatchQueue.main.async { [weak self] in self?.place() }
        }

        @objc func place() {
            guard let window, !window.styleMask.contains(.fullScreen),
                  let close = window.standardWindowButton(.closeButton), let box = close.superview?.superview else { return }
            let height = 66.0
            box.frame = CGRect(x: box.frame.minX, y: window.frame.height - height, width: box.frame.width, height: height)
            for (i, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
                guard let button = window.standardWindowButton(kind) else { continue }
                button.setFrameOrigin(.init(x: 20 + Double(i) * 20, y: (height - button.frame.height) / 2))
            }
        }
    }
}

/// The empty part of the bar moves the window.
private struct Handle: NSViewRepresentable {
    final class Grab: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
    }
    func makeNSView(context: Context) -> Grab { Grab() }
    func updateNSView(_ view: Grab, context: Context) {}
}
