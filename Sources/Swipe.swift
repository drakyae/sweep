import SwiftUI

/// One file at a time, in the place of the list.
struct Stage: View {
    @ObservedObject var desk: Desk
    let item: Item
    let height: Double

    var body: some View {
        GeometryReader { box in
            let width = min(box.size.width - 32, height * 0.754)
            VStack(spacing: 12) {
                ZStack {
                    if desk.deck.count > 1 {
                        RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white)
                            .scaleEffect(0.955, anchor: .top).offset(y: -9).opacity(0.6)
                            .allowsHitTesting(false).zIndex(-.infinity)
                    }
                    // The card that leaves flies above the one that was waiting for it.
                    Card(desk: desk, item: item).id(item.id)
                        .transition(.asymmetric(
                            insertion: .modifier(active: Waiting(on: true), identity: Waiting(on: false)),
                            removal: .modifier(active: Thrown(part: 1, desk: desk, id: item.id, room: box.size),
                                               identity: Thrown(part: 0, desk: desk, id: item.id, room: box.size))
                                .animation(.timingCurve(0.45, 0, 0.7, 0.4, duration: 0.3))))
                        .zIndex(Double(-desk.round))
                }
                HStack(spacing: 8) {
                    act("Cestina", "←", .trash)
                    act("Dopo", "D", .postpone)
                    act("Tieni", "→", .keep)
                }
            }
            .frame(width: width).padding(.top, 24).padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            ZStack {
                Color(hex: 0xebebe9)
                Thumb(url: item.live, kind: item.kind).padding(-150).blur(radius: 64).saturation(0.8).opacity(0.2)
                    .id(item.id).transition(.opacity)
            }
            .clipShape(.rect(cornerRadius: 16, style: .continuous)).allowsHitTesting(false)
        }
    }

    private func act(_ name: String, _ key: String, _ choice: Decision) -> some View {
        Button { desk.decide(choice) } label: {
            HStack(spacing: 10) { Text(name); Key(name: key) }.font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity).frame(height: 46)
        }
        .buttonStyle(Act(choice: choice, hot: desk.leaning == choice))
    }

    private struct Act: ButtonStyle {
        let choice: Decision
        let hot: Bool
        func makeBody(configuration: Configuration) -> some View {
            let base: Press = choice == .trash ? .bin : choice == .keep ? .keep : Press(fill: .white, over: Ink.pane)
            let lit = Press(fill: hot ? base.over : base.fill, over: base.over, text: hot ? base.textOver ?? base.text : base.text,
                            textOver: base.textOver, radius: 14)
            lit.makeBody(configuration: configuration).scaleEffect(hot ? 1.03 : 1).animation(.tint, value: hot)
        }
    }
}

private struct Stamp: View {
    let choice: Decision
    var body: some View {
        let (name, color): (String, Color) = switch choice {
        case .trash: ("Cestina", Ink.red)
        case .keep: ("Tieni", Ink.green)
        case .postpone: ("Dopo", Color(hex: 0x8a5f00))
        }
        Text(name).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 9).background(color, in: .rect(cornerRadius: 12, style: .continuous))
            .padding(26).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Self.side(choice))
    }
    static func side(_ choice: Decision) -> Alignment { choice == .trash ? .topTrailing : choice == .keep ? .topLeading : .top }
}

/// The next card, as it looks under the one you are on.
private struct Waiting: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.scaleEffect(on ? 0.955 : 1, anchor: .top).offset(y: on ? -9 : 0).opacity(on ? 0.6 : 1)
    }
}

/// Each card leaves on the side of its choice, with the choice written on it.
private struct Thrown: ViewModifier, Animatable {
    var part: Double
    let desk: Desk
    let id: UUID
    let room: CGSize
    nonisolated var animatableData: Double { get { part } set { part = newValue } }

    func body(content: Content) -> some View {
        let choice = part > 0 ? desk.thrown[id] : nil
        let x: Double = choice == .trash ? -1 : choice == .keep ? 1 : 0
        content
            .overlay { if let choice { Stamp(choice: choice).opacity(min(1, part * 5)) } }
            .rotationEffect(.degrees(9 * x * part))
            .offset(x: x * part * (room.width + 260), y: choice == .postpone ? -part * (room.height + 160) : 30 * part * abs(x))
            // Not a choice, just another tab or order: it only fades.
            .opacity(choice == nil && part > 0 ? 1 - part : 1)
    }
}

private struct Card: View {
    @ObservedObject var desk: Desk
    let item: Item
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.34, dampingFraction: 0.62))) private var drag = CGSize.zero
    /// Where it was let go, so it flies from there.
    @State private var left = CGSize.zero

    /// Decided on where you let go, never on where you had been.
    static func verdict(_ move: CGSize) -> Decision? {
        if move.width < -110 { return .trash }
        if move.width > 110 { return .keep }
        return move.height < -110 ? .postpone : nil
    }

    var body: some View {
        let at = left == .zero ? drag : left
        VStack(spacing: 0) {
            face.clipShape(.rect(cornerRadius: 14, style: .continuous)).opacity(desk.lifted == item.id ? 0 : 1).tracked("face \(item.id)")
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.system(size: 17, weight: .semibold)).tracking(-0.2).lineLimit(1).truncationMode(.middle)
                    Text(item.kind == .dir ? "Cartella, \(Say.elements(item.entry.childCount ?? 0))" : item.kindLine)
                        .font(.system(size: 13.5)).foregroundStyle(Ink.soft)
                }
                Spacer(minLength: 0)
                Text(Say.weight(item.bytes)).font(.system(size: 22, weight: .medium)).tracking(-0.4).monospacedDigit().fixedSize()
            }
            .padding(.horizontal, 8).padding(.top, 11).padding(.bottom, 3)
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white).shadow(color: .black.opacity(0.2), radius: 18, y: 14)
        }
        .overlay {
            stamp(.trash, -at.width); stamp(.keep, at.width)
            if abs(at.width) <= 110 { stamp(.postpone, -at.height) }
        }
        .contentShape(.rect(cornerRadius: 22))
        .rotationEffect(.degrees(Double(at.width) / 40))
        .offset(at)
        .keyframeAnimator(initialValue: 0.0, trigger: desk.refusals) { view, x in view.offset(x: x) } keyframes: { _ in
            CubicKeyframe(-16, duration: 0.14); CubicKeyframe(9, duration: 0.12); CubicKeyframe(-3, duration: 0.1); CubicKeyframe(0, duration: 0.1)
        }
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($drag) { move, state, _ in state = move.translation }
            .onEnded { move in
                guard let choice = Self.verdict(move.translation) else { return }
                left = move.translation
                desk.decide(choice)
                // Refused by the Mac: back to its place.
                if desk.focus == item.id { withAnimation(.slide) { left = .zero } }
            })
        .onChange(of: Self.verdict(drag)) { _, now in if now != nil || desk.leaning != nil { desk.leaning = now } }
        .accessibilityElement(children: .combine)
    }

    private func stamp(_ choice: Decision, _ pull: Double) -> some View {
        Stamp(choice: choice).opacity(max(0, min(1, (pull - 30) / 80))).allowsHitTesting(false)
    }

    @ViewBuilder private var face: some View {
        if item.kind == .dir {
            VStack(alignment: .leading, spacing: 16) {
                Text("Dentro ci sono \(Say.elements(item.entry.childCount ?? 0))").font(.system(size: 15)).foregroundStyle(Color(hex: 0x36406f))
                Contents(folder: item.live, most: 12)
            }
            .padding(.horizontal, 34).padding(.top, 30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color(hex: 0xdfe3f2))
        } else { Thumb(url: item.live, kind: item.kind, side: 560) }
    }
}

/// The files inside a folder, four in a row.
struct Contents: View {
    let folder: URL
    var most = Int.max
    @State private var files: [URL] = []

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
            ForEach(files, id: \.self) { file in
                VStack(alignment: .leading, spacing: 5) {
                    tile(file).aspectRatio(4 / 3, contentMode: .fit).clipShape(.rect(cornerRadius: 11, style: .continuous))
                    Text(file.lastPathComponent).font(.system(size: 12.5)).foregroundStyle(Color(hex: 0x36406f)).lineLimit(1).truncationMode(.middle)
                }
            }
        }
        .task(id: folder) {
            files = Array(((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }.prefix(most))
        }
    }

    @ViewBuilder private func tile(_ file: URL) -> some View {
        if file.hasDirectoryPath, file.pathExtension.lowercased() != "app" {
            Color.white.opacity(0.5).overlay { Folder(glass: FileKind.dir.glass, scale: 0.5, shadow: false) }
        } else { Thumb(url: file, kind: .of(ext: file.pathExtension, type: nil), side: 256) }
    }
}

/// The round is over, said in the same frame. In the list and in the swipe it is the same screen.
struct End: View {
    @ObservedObject var desk: Desk
    private static let done = Glass(0x66cdb4, 0x2b9880)

    var body: some View {
        let mine = desk.inTab(desk.tab), rest = desk.items.filter { desk.choices[$0.id] == nil }
        let here = mine.filter { desk.choices[$0.id] == .postpone }
        let later = !here.isEmpty ? here : rest.isEmpty ? desk.chosen(.postpone) : []
        if desk.searching {
            let some = !desk.pool.isEmpty
            screen(nil, [], some ? "Tutti decisi" : "Nessun file",
                   some ? "I file con questo nome sono già a posto." : "Non c'è niente con questo nome.") {
                main("Cancella la ricerca") { desk.search("") }
            }
        } else if !later.isEmpty {
            screen(FileKind.doc.glass, later, later.count == 1 ? "1 rimandato" : "\(later.count) rimandati",
                   rest.isEmpty ? "Tutti gli altri sono decisi." : "In «\(desk.longTitle)» il resto è deciso.") {
                review(mine)
                main(later.count == 1 ? "Riprendilo ora" : "Riprendili ora") { desk.resume() }
            }
        } else if !rest.isEmpty {
            screen(Self.done, [], mine.isEmpty ? "Nessuno" : desk.tab == .tips ? "Qui hai finito" : "\(desk.longTitle), fatto",
                   "Restano \(Say.elements(rest.count)) per \(Say.weight(rest.reduce(0) { $0 + $1.bytes })).") {
                if !mine.isEmpty { review(mine) } else if !desk.bin.isEmpty { side("Svuota il Cestino") { desk.ask(true) } }
                if case .kind = desk.tab, let next = desk.kinds.first(where: { kind in rest.contains { $0.kind == kind } }) {
                    main("Passa a \(next.name)") { desk.go(.kind(next)) }
                } else { main("Continua con gli altri") { desk.go(.all) } }
            }
        } else if let up = desk.parentName {
            let kept = desk.chosen(.keep)
            screen(Self.done, Array(kept.prefix(3)), "\(desk.folderName), fatto",
                   kept.isEmpty ? "Dentro non resta niente." : "Dentro restano \(Say.elements(kept.count)).") {
                review(mine)
                main("Torna a \(up)") { desk.leave() }
            }
        } else if !desk.bin.isEmpty {
            screen(.trash, Array(desk.bin.suffix(3)), "\(Say.weight(desk.binBytes)) nel Cestino", "Lo spazio si libera quando lo svuoti.") {
                side("Rivedi il Cestino") { desk.enterBin() }
                main("Svuota il Cestino") { desk.ask(true) }
            }
        } else {
            let kept = desk.chosen(.keep)
            screen(Self.done, Array(kept.prefix(3)), desk.freed > 0 ? "\(Say.weight(desk.freed)) liberati" : "Hai tenuto tutto",
                   "In \(desk.folderName) restano \(Say.elements(kept.count)).") {
                review(mine)
                main("Scegli un'altra cartella") { desk.pickFolder() }
            }
        }
    }

    private func screen(_ glass: Glass?, _ files: [Item], _ title: String, _ text: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 0) {
            if let glass {
                Folder(glass: glass, papers: files.prefix(3).flatMap { $0.papers.prefix(1) }).tracked("end").padding(.bottom, 26).rising(0.08)
            }
            Text(title).font(.system(size: 38)).tracking(-1.4).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).rising(0.14)
            Text(text).font(.system(size: 15)).foregroundStyle(Ink.soft).padding(.top, 6).padding(.bottom, 20).rising(0.2)
            HStack(spacing: 10) { buttons() }.rising(0.26)
        }
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xebebe9), in: .rect(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder private func review(_ mine: [Item]) -> some View {
        if !mine.isEmpty { side("Rivedi l'elenco") { desk.review() } }
    }
    private func main(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(name).bigLabel() }.buttonStyle(.primary)
    }
    private func side(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(name).bigLabel() }.buttonStyle(Press(fill: .white, over: Ink.buttonHover, radius: 14))
    }
}
