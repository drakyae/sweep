import SwiftUI

/// Search and order. The same row over every tab.
struct Tools: View {
    @ObservedObject var desk: Desk
    @State private var text = ""
    @FocusState private var writing: Bool

    /// From a folder inside, the search still covers the one you chose.
    private var wide: String {
        guard desk.parentName != nil else { return "Anche le sottocartelle" }
        let name = desk.rootName
        return name == "Tutto il Mac" ? name : "Tutto " + (name.count > 18 ? name.prefix(17) + "…" : name)
    }

    var body: some View {
        let bin = desk.inBin
        HStack(spacing: 8) {
            if bin {
                Button { desk.leaveBin() } label: { Text("Torna ai file").fontWeight(.medium).padding(.horizontal, 16).frame(height: 42) }
                    .buttonStyle(Press(fill: Ink.window)).transition(.opacity)
            }
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 14.5)).foregroundStyle(Ink.soft).opacity(desk.seeking && !bin ? 0 : 1)
                    .overlay { if desk.seeking, !bin { ProgressView().controlSize(.small).transition(.opacity) } }
                // The system placeholder keeps the old words while you are writing: this one follows.
                TextField("", text: $text)
                    .textFieldStyle(.plain).font(.system(size: 14.5)).focused($writing)
                    .overlay(alignment: .leading) {
                        if text.isEmpty {
                            Text(bin ? "Cerca fra \(Say.elements(desk.bin.count)) nel Cestino" : desk.everywhere ? desk.deepSearch : "Cerca fra \(Say.elements(desk.inTab(desk.tab).count))")
                                .font(.system(size: 14.5)).foregroundStyle(Ink.soft).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .accessibilityLabel(bin ? "Cerca nel Cestino" : desk.everywhere ? desk.deepSearch : "Cerca per nome")
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .medium)).frame(width: 28, height: 28) }
                        .buttonStyle(Press(radius: 9)).accessibilityLabel("Cancella la ricerca").transition(.opacity)
                }
            }
            .padding(.leading, 14).padding(.trailing, 7).frame(height: 42)
            .background(writing ? Color(hex: 0xededea) : Ink.field, in: .rect(cornerRadius: 13, style: .continuous))
            .contentShape(.rect).onTapGesture { writing = true }
            .animation(.tint, value: writing)
            // Where to look comes up when you start looking.
            if !bin, writing || !text.isEmpty || desk.everywhere {
                Switch(options: [false, true], now: desk.everywhere, name: { $0 ? wide : "Questa cartella" }) { desk.look(everywhere: $0); writing = true }
                    .transition(.opacity)
            }
            if bin {
                Switch(options: Desk.BinSort.allCases, now: desk.binSort, name: \.name) { desk.order($0) }.transition(.opacity)
            } else {
                Switch(options: Desk.Sort.allCases, now: desk.sort, name: \.name) { desk.order($0) }.transition(.opacity)
                if !desk.everywhere { Switch(options: Desk.Mode.allCases, now: desk.mode, dark: true, name: { $0 == .list ? "Lista" : "Swipe" },
                       symbol: { $0 == .list ? "list.bullet" : "rectangle.stack" }) { desk.view($0) }.transition(.opacity) }
            }
        }
        .animation(.slide, value: writing).animation(.slide, value: text.isEmpty)
        .onChange(of: text) { _, new in desk.search(new) }
        .onChange(of: desk.query) { _, new in if new != text { text = new } }
        .onChange(of: desk.wantsSearch) { writing = true }
        .onAppear { text = desk.query; DispatchQueue.main.async { writing = false } }
    }
}

/// A few choices in a row. The piece under the one you picked slides.
struct Switch<Option: Hashable>: View {
    let options: [Option]
    let now: Option
    var dark = false
    let name: (Option) -> String
    var symbol: ((Option) -> String)?
    let pick: (Option) -> Void
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let on = option == now
                Button { pick(option) } label: {
                    HStack(spacing: 8) {
                        if let symbol { Image(systemName: symbol(option)).font(.system(size: 13)) }
                        Text(name(option)).fontWeight(.medium)
                    }
                    .foregroundStyle(on ? dark ? Color.white : Ink.text : Color(hex: 0x46484c))
                    .padding(.horizontal, 13).frame(height: 36)
                    .background {
                        if on { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(dark ? Ink.text : .white).matchedGeometryEffect(id: "thumb", in: space) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .lineLimit(1).fixedSize()
        .padding(3).background(Ink.window, in: .rect(cornerRadius: 13, style: .continuous))
    }
}

struct FileList: View {
    @ObservedObject var desk: Desk
    static let row = 58.0, head = 38.0, gap = 10.0

    var body: some View {
        let page = desk.page, old = desk.sort == .age && !desk.inBin
        let top = Double(max(1, page.rows.map { old ? Int64($0.days) : $0.bytes }.max() ?? 1))
        ZStack {
            list(page, old, top)
                .id(desk.inBin ? "bin \(desk.binSort.name)" : desk.everywhere ? "mac \(desk.sort.name)" : "\(desk.folder?.path ?? "") \(desk.title(desk.tab)) \(desk.sort.name)")
                .transition(.asymmetric(insertion: .offset(x: desk.heading * 26, y: desk.heading == 0 ? 12 : 0).combined(with: .opacity), removal: .opacity))
        }
        .clipShape(.rect(cornerRadius: 14))
    }

    private func list(_ page: Desk.Page, _ old: Bool, _ top: Double) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                ZStack(alignment: .top) {
                    // The blue is one piece behind the rows and slides to the one you are on.
                    if let y = place(in: page), let item = desk.focused {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(desk.selection.contains(item.id) ? Ink.activeChecked : Ink.active)
                            .frame(height: Self.row).offset(y: y)
                    }
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(page.sections) { section in
                            SwiftUI.Section {
                                ForEach(section.rows) { item in
                                    Row(desk: desk, item: item, here: desk.focus == item.id, share: old ? 0 : Double(item.bytes) / top, old: old).id(item.id)
                                }
                                if section.id != page.sections.last?.id { Color.clear.frame(height: Self.gap) }
                            } header: {
                                if let family = section.family { head(family) }
                            }
                        }
                        if page.rows.isEmpty && page.small.isEmpty {
                            nothing
                        }
                        if !page.small.isEmpty { small(page.small) }
                        if desk.everywhere, desk.more, !page.rows.isEmpty {
                            Text("Ce ne sono altri. Scrivi di più per trovarli.").foregroundStyle(Ink.soft)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 18)
                        }
                        if !desk.selection.isEmpty { Color.clear.frame(height: 78) }
                    }
                }
            }
            .scrollIndicators(.never)
            .onChange(of: desk.focus) { _, id in
                guard let id else { return }
                withAnimation(.glide) { reader.scrollTo(id) }
            }
        }
    }

    private var nothing: some View {
        let here = !desk.everywhere && !desk.inBin
        return VStack(alignment: .leading, spacing: 14) {
            Text(desk.everywhere && !desk.inBin && !desk.canSeek ? "Scrivi il nome di un file o di una cartella."
                 : desk.everywhere && desk.seeking ? "Cerco nelle sottocartelle"
                 : desk.query.isEmpty ? "Qui non c'è niente." : "Nessun file con questo nome.").foregroundStyle(Ink.soft)
            if here, desk.canSeek {
                Button { desk.look(everywhere: true) } label: { Text(desk.parentName == nil ? "Cerca anche nelle sottocartelle" : desk.deepSearch).font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 30) }
                    .buttonStyle(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 26)
    }

    private func place(in page: Desk.Page) -> Double? {
        var y = 0.0
        for section in page.sections {
            if section.family != nil { y += Self.head }
            if let i = section.rows.firstIndex(where: { $0.id == desk.focus }) { return y + Double(i) * Self.row }
            y += Double(section.rows.count) * Self.row + Self.gap
        }
        return nil
    }

    private func head(_ family: Hint.Family) -> some View {
        HStack(spacing: 9) {
            Image(systemName: family.symbol).font(.system(size: 13.5)).foregroundStyle(Color(hex: 0x36383b)).frame(width: 18)
            Text(family.title).fontWeight(.semibold)
            Text(family.why).foregroundStyle(Ink.soft)
            Spacer(minLength: 0)
        }
        .lineLimit(1).padding(.horizontal, 12).frame(height: Self.head).background(.white)
    }

    private func small(_ items: [Item]) -> some View {
        HStack(spacing: 14) {
            Button { desk.toggleSmall() } label: { Tick(on: items.allSatisfy { desk.selection.contains($0.id) }) }
                .buttonStyle(.plain).accessibilityLabel("Seleziona tutti i file sotto 1 MB")
            HStack(spacing: 5) {
                Text("\(Say.count(items)) sotto 1 MB")
                Text(Say.weight(items.reduce(0) { $0 + $1.bytes })).foregroundStyle(Ink.soft)
            }.monospacedDigit()
            Spacer(minLength: 0)
            Button { desk.unfoldSmall() } label: { Text("Mostra").font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 30) }
                .buttonStyle(.small)
        }
        .padding(.horizontal, 12).frame(height: 48)
        .background(Ink.pane, in: .rect(cornerRadius: 14, style: .continuous)).padding(.top, 4)
    }
}

/// The little face of a file in the lists: its picture, or a glass folder.
struct Face42: View {
    let item: Item
    var badge = true
    var open = false

    var body: some View {
        if item.kind == .dir {
            Folder(glass: FileKind.dir.glass, papers: item.papers, scale: 0.26, open: open, shadow: false).frame(width: 44, height: 44)
        } else {
            Thumb(url: item.live, kind: item.kind).frame(width: 42, height: 44)
                .clipShape(UnevenRoundedRectangle(cornerRadii: .init(topLeading: 6, bottomLeading: 6, bottomTrailing: 6, topTrailing: 12)))
                .overlay(alignment: .bottomTrailing) {
                    if badge, !item.ext.isEmpty, item.ext.count < 6 {
                        Text(item.ext).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 4).frame(height: 16).background(Ink.text, in: .rect(cornerRadius: 4))
                            .fixedSize().offset(x: 6, y: -3)
                    }
                }
                .frame(width: 44, alignment: .leading)
        }
    }
}

private struct Row: View {
    @ObservedObject var desk: Desk
    let item: Item
    let here: Bool
    let share: Double
    let old: Bool
    @State private var hover = false
    @State private var clicked = Date.distantPast

    var body: some View {
        let bin = desk.inBin, off = !bin && desk.settled(item), on = desk.selection.contains(item.id)
        HStack(spacing: 13) {
            Button { desk.toggle(item) } label: { Tick(on: on, fill: here ? .white : Ink.box).padding(6).contentShape(.rect) }
                .buttonStyle(.plain).padding(-6).opacity(off ? 0 : 1).disabled(off)
                .accessibilityLabel("Seleziona \(item.name)")
            Face42(item: item, open: hover).tracked(item.id.uuidString).opacity(off ? 0.4 : 1).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.system(size: 14.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(line(off)).font(.system(size: 13)).monospacedDigit().lineLimit(1).truncationMode(desk.everywhere ? .head : .tail)
                    .foregroundStyle(desk.refused[item.id] != nil && !off && !bin ? Color(hex: 0xa82a13) : Ink.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)
            HStack(spacing: 10) {
                if bin {
                    Button { desk.recover([item]) } label: { Text("Recupera").font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 30) }
                        .buttonStyle(.small).accessibilityLabel("Recupera \(item.name)")
                } else if desk.choices[item.id] == .keep {
                    Button { desk.rethink(item) } label: { Text("Ripensaci").font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 30) }
                        .buttonStyle(.small)
                } else if !off, share >= 0.035 {
                    RoundedRectangle(cornerRadius: 4).fill(item.kind.color).frame(width: max(4, share * 86), height: 8)
                }
                if !bin { Text(old ? Say.age(item.days) : Say.weight(item.bytes)).fontWeight(.medium).monospacedDigit().fixedSize() }
            }
        }
        .foregroundStyle(off ? Color(hex: 0x66686c) : Ink.text)
        .padding(.horizontal, 12).frame(height: FileList.row)
        .background {
            // The whole row is one button, under the smaller ones.
            Button {
                desk.look(at: item)
                // Two clicks open a folder, as in the Finder.
                let now = Date()
                if item.kind == .dir, now.timeIntervalSince(clicked) < NSEvent.doubleClickInterval { desk.zoom(item) }
                clicked = now
            } label: {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: 0x141400, here ? 0 : on ? 0.07 : hover ? 0.04 : 0)).contentShape(.rect)
            }.buttonStyle(.plain).accessibilityLabel(item.name)
        }
        .onHover { hover = $0 }
        .animation(.easeOut(duration: hover ? 0.12 : 0.34), value: hover)
        .accessibilityElement(children: .contain)
    }

    private func line(_ off: Bool) -> String {
        if desk.inBin { return Say.weight(item.bytes) }
        if off { return desk.choices[item.id] == .keep ? "Tenuto" : desk.gone.contains(item.id) ? "Eliminato" : "Nel Cestino" }
        if let reason = desk.refused[item.id] { return reason }
        if desk.choices[item.id] == .postpone { return "Rimandato" }
        if desk.isLast(item) { return "Unica rimasta" }
        if let hint = desk.hint(item) {
            if desk.tab != .tips { return hint.family.short }
            if case .habit(let why) = hint { return why }
        }
        if desk.arrived.contains(item.id) { return "Appena arrivato" }
        if desk.everywhere { return desk.root.map { Everywhere.place(item.url, from: $0) } ?? item.home }
        if item.personal { return "Documento personale" }
        guard old else { return Say.age(item.days) }
        return "\(Say.weight(item.bytes)), dal \(Say.day(item.entry.referenceDate))"
    }
}

/// Comes up from the bottom only while something is selected.
struct SelectionBar: View {
    @ObservedObject var desk: Desk

    var body: some View {
        let chosen = desk.selected, bytes = chosen.reduce(0) { $0 + $1.bytes }
        HStack(spacing: 8) {
            Button { desk.clearSelection() } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).frame(width: 44, height: 44) }
                .buttonStyle(dark(.clear, Color(hex: 0x2b2d31))).accessibilityLabel("Deseleziona")
            VStack(alignment: .leading, spacing: 1) {
                Text(Say.count(chosen)).font(.system(size: 14.5, weight: .semibold))
                HStack(spacing: 0) {
                    Weight(bytes).animation(.slide, value: bytes)
                    if chosen.contains(where: \.personal) { Text(", c'è un documento personale") }
                }.font(.system(size: 13)).foregroundStyle(Color(hex: 0xb9bbc0))
            }
            .monospacedDigit().lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits {
                HStack(spacing: 8) { all; choices }
                choices
            }.fixedSize()
        }
        .foregroundStyle(.white).padding(8)
        .floating(Ink.text, radius: 18, blur: 16, drop: 12)
    }

    private func dark(_ fill: Color, _ over: Color) -> Press { Press(fill: fill, over: over, text: .white, radius: 11) }
    private func word(_ text: String) -> some View { Text(text).font(.system(size: 14.5, weight: .medium)).padding(.horizontal, 16).frame(height: 44) }

    @ViewBuilder private var all: some View {
        if desk.selection.count < desk.pickable.count {
            Button { desk.selectAll() } label: { word("Seleziona tutti") }.buttonStyle(dark(.clear, Color(hex: 0x2b2d31)))
        }
    }
    private var choices: some View {
        HStack(spacing: 8) {
            if desk.inBin {
                Button { desk.recoverSelection() } label: { word("Recupera") }.buttonStyle(Press(fill: .white, over: Ink.button, radius: 11))
            } else {
            Button { desk.decideSelection(.keep) } label: { word("Tieni") }.buttonStyle(dark(Color(hex: 0x36383d), Color(hex: 0x45484e)))
            Button { desk.decideSelection(.trash) } label: { word("Cestina") }.buttonStyle(dark(Ink.red, Ink.redDeep))
            }
        }
    }
}
