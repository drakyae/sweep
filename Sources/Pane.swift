import SwiftUI

/// The file you are on: its face, what it is, and the choice.
struct FilePane: View {
    @ObservedObject var desk: Desk
    let item: Item
    let short: Bool
    let width: Double
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if swipe { place } else if item.kind == .dir { folder } else { file }
            facts
            chip
            if swipe { next } else { Spacer(minLength: 10) }
            foot
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Ink.pane, in: .rect(cornerRadius: 16, style: .continuous))
        .clipShape(.rect(cornerRadius: 16, style: .continuous))
    }

    private var swipe: Bool { desk.mode == .swipe && !desk.inBin }

    /// How far you are in this round.
    private var place: some View {
        let pool = desk.pool, at = pool.firstIndex { $0.id == item.id } ?? 0
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(at + 1) di \(pool.count)").font(.system(size: 15.5, weight: .semibold)).monospacedDigit()
            Text(desk.longTitle).font(.system(size: 13.5)).foregroundStyle(Ink.soft)
            if item.kind == .dir, !item.mix.isEmpty { mix.padding(.horizontal, -6) }
        }.padding(.horizontal, 6).padding(.top, 6)
    }

    /// The files that come after this one.
    private var next: some View {
        let pool = desk.pool, at = pool.firstIndex { $0.id == item.id } ?? 0
        let after = (pool.dropFirst(at + 1) + pool.prefix(at)).filter { desk.choices[$0.id] == nil }.prefix(item.kind == .dir ? 3 : 6)
        return VStack(alignment: .leading, spacing: 0) {
            if !after.isEmpty {
                Text("Poi").font(.system(size: 13.5, weight: .medium)).foregroundStyle(Ink.soft).padding(.horizontal, 6).padding(.bottom, 4)
                ForEach(Array(after)) { Coming(desk: desk, item: $0).transition(.opacity) }
            }
        }
        .padding(.top, 16).padding(.bottom, 8)
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
    }

    private struct Coming: View {
        let desk: Desk
        let item: Item
        @State private var hover = false
        var body: some View {
            Button { withAnimation(.slide) { desk.look(at: item) } } label: {
                HStack(spacing: 10) {
                    if item.kind == .dir { Folder(glass: FileKind.dir.glass, papers: item.papers, scale: 0.2, open: hover, shadow: false).frame(width: 34, height: 34) }
                    else { Thumb(url: item.live, kind: item.kind).frame(width: 34, height: 34).clipShape(.rect(cornerRadius: 8, style: .continuous)) }
                    Text(item.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(Say.weight(item.bytes)).foregroundStyle(Ink.soft).monospacedDigit().fixedSize()
                }.font(.system(size: 13.5)).padding(.horizontal, 6).padding(.vertical, 5)
            }.buttonStyle(Press(over: Color(hex: 0xebebe8), radius: 11)).onHover { hover = $0 }
        }
    }

    private var file: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { desk.zoom(item) } label: {
                Thumb(url: item.live, kind: item.kind, side: 560)
                    .frame(height: min((width - 20) * 176 / 272, short ? 150 : 270))
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain).opacity(desk.lifted == item.id ? 0 : 1).tracked("face \(item.id)")
            // How tall a page is, known before you open it.
            .task {
                try? await Task.sleep(for: .seconds(0.3))
                let (url, kind) = (item.live, item.kind)
                guard !Task.isCancelled, await Task.detached(operation: { Look.of(url, kind).isSheet }).value else { return }
                _ = await Thumbs.shared.make(url, kind, 1400)
            }
            .id(item.id).transition(.opacity).padding(.bottom, 12)
            title
            Text(item.kindLine).font(.system(size: 13.5)).foregroundStyle(Ink.soft).padding(.horizontal, 6)
        }
    }

    private var folder: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { desk.zoom(item) } label: {
                GeometryReader { box in
                    Folder(glass: FileKind.dir.glass, papers: item.papers, scale: max(0.3, min(1.04, (box.size.height - 16) / 156)), open: hover)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(minHeight: 80, maxHeight: 188).contentShape(.rect)
            }
            .buttonStyle(.plain).onHover { hover = $0 }.padding(.bottom, 10)
            .accessibilityLabel("Entra in \(item.name)")
            title
            HStack(alignment: .firstTextBaseline) {
                Text(Say.elements(item.entry.childCount ?? 0)).font(.system(size: 13.5)).foregroundStyle(Ink.soft)
                Spacer()
                Text(Say.weight(item.bytes)).font(.system(size: 15.5, weight: .semibold))
            }.monospacedDigit().padding(.horizontal, 6)
            if !item.mix.isEmpty { mix }
        }
    }

    private var title: some View {
        Text(item.name).font(.system(size: 15.5, weight: .semibold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6).padding(.bottom, 2)
    }

    private var mix: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { box in
                let gaps = Double(item.mix.count - 1) * 2, room = box.size.width - gaps - Double(item.mix.count) * 5
                HStack(spacing: 2) {
                    ForEach(item.mix) { share in
                        RoundedRectangle(cornerRadius: 3).fill(share.kind.color)
                            .frame(width: 5 + max(0, room) * Double(share.bytes) / Double(max(1, item.bytes)))
                    }
                }
            }
            .frame(height: 10)
            if !short {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 8) {
                    ForEach(item.mix) { share in
                        HStack(alignment: .top, spacing: 8) {
                            Dot().fill(share.kind.color).frame(width: 12, height: 12).padding(.top, 3)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(share.kind.name).font(.system(size: 13.5))
                                Text(Say.weight(share.bytes)).font(.system(size: 13)).foregroundStyle(Ink.soft).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 6).padding(.top, 12)
    }

    private var facts: some View {
        VStack(spacing: 0) {
            if item.kind != .dir, !swipe { fact("Peso", Say.weight(item.bytes)) }
            if desk.everywhere, !desk.inBin { fact("Sta in", item.home) }
            fact(desk.everywhere && !desk.inBin ? "È lì da" : "È qui da", Say.age(item.days))
            if let source = item.source { fact("Viene da", source) }
        }
        .padding(.horizontal, 6).padding(.top, 10)
    }

    private func fact(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(Ink.soft)
            Spacer(minLength: 12)
            Text(value).fontWeight(.medium).monospacedDigit().lineLimit(1).truncationMode(.middle)
        }.font(.system(size: 13.5)).frame(height: 27)
    }

    @ViewBuilder private var chip: some View {
        let personal: (String, UInt32, UInt32)? = item.personal ? ("Documento personale", 0xfcefcf, 0x7a5200) : nil
        let label: (String, UInt32, UInt32)? = if desk.inBin { personal }
            else if let reason = desk.refused[item.id] { (reason, 0xfde6e0, 0xa82a13) }
            else if desk.isLast(item) { ("Unica rimasta", 0xd8eee5, 0x0c5945) }
            else if case .habit(let why) = desk.hint(item) { (why, 0xe6e6e3, 0x36383b) }
            else if let hint = desk.hint(item) { (hint.family.short, 0xfde6e0, 0xa82a13) }
            else { personal }
        if let label {
            let face = HStack(spacing: 8) {
                Text(label.0)
                if proven { Text("Confronta").underline() }
            }
            .font(.system(size: 13, weight: .medium)).foregroundStyle(Color(hex: label.2))
            .padding(.horizontal, 11).padding(.vertical, 5).background(Color(hex: label.1), in: .rect(cornerRadius: 9))
            Group {
                if proven { Button { desk.compare(item) } label: { face }.buttonStyle(.plain) } else { face }
            }.padding(.horizontal, 6).padding(.top, 12)
        }
    }

    /// There is something to put side by side.
    private var proven: Bool {
        guard !desk.inBin, desk.refused[item.id] == nil, !desk.settled(item), let hint = desk.hint(item) else { return false }
        return hint.family != .habit
    }

    private var foot: some View {
        VStack(spacing: 6) {
            if !swipe, !desk.inBin, !desk.settled(item), desk.selection.isEmpty {
                HStack(spacing: 6) {
                    // Documents, Desktop and the others are emptied, never binned.
                    if !Everywhere.needed(item.url) { Button { desk.decide(.trash) } label: {
                        HStack(spacing: 9) { Text("Cestina"); Key(name: "⌫") }.font(.system(size: 14.5, weight: .medium)).frame(maxWidth: .infinity).frame(height: 44)
                    }.buttonStyle(.bin) }
                    Button { desk.decide(.keep) } label: {
                        Text("Tieni").font(.system(size: 14.5, weight: .medium)).frame(maxWidth: .infinity).frame(height: 44)
                    }.buttonStyle(.keep)
                }.transition(.opacity)
            }
            if !desk.gone.contains(item.id) {
                HStack(spacing: 6) {
                    Button { desk.zoom(item) } label: {
                        HStack(spacing: 10) { Text(item.kind == .dir ? "Entra" : "Ingrandisci"); Key(name: "spazio") }
                            .font(.system(size: 14.5, weight: .medium)).frame(maxWidth: .infinity).frame(height: 40)
                    }.buttonStyle(Press(fill: Ink.button, over: Ink.buttonHover, radius: 12))
                    FinderButton { desk.reveal(item) }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FinderButton: View {
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) { Image(systemName: "finder").font(.system(size: 16.5)).frame(width: 44, height: 40) }
            .buttonStyle(Press(fill: Ink.button, over: Ink.buttonHover, radius: 12))
            .accessibilityLabel("Mostra nel Finder")
            .onHover { hover = $0 }
            .overlay(alignment: .topTrailing) {
                Text("Mostra nel Finder").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Ink.text, in: .rect(cornerRadius: 8))
                    .fixedSize().offset(y: hover ? -34 : -30).opacity(hover ? 1 : 0).allowsHitTesting(false)
                    .animation(.tint, value: hover)
            }
    }
}

/// A look inside a folder of the Trash, where there is nothing to decide.
struct Inside: View {
    @ObservedObject var desk: Desk
    let item: Item

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).overlay(Ink.window.opacity(0.6)).onTapGesture { desk.zoom(nil) }
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).font(.system(size: 24, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text("\(Say.elements(item.entry.childCount ?? 0)), \(Say.weight(item.bytes))").font(.system(size: 15)).foregroundStyle(Ink.soft)
                }
                ScrollView { Contents(folder: item.live).padding(22) }
                    .scrollIndicators(.never).frame(height: (item.entry.childCount ?? 0) > 4 ? 380 : 190)
                    .background(Color(hex: 0xdfe3f2), in: .rect(cornerRadius: 18, style: .continuous))
                    .clipShape(.rect(cornerRadius: 18, style: .continuous))
                Button { desk.zoom(nil) } label: { Text("Torna indietro").bigLabel() }.buttonStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(26).frame(width: 780)
            .floating(.white, radius: 28, blur: 35, drop: 24)
        }
    }
}
