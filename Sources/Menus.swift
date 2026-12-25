import SwiftUI

/// The last folders you opened.
struct PlaceMenu: View {
    @ObservedObject var desk: Desk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Ultime cartelle").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color(hex: 0x66686c))
                .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)
            line(desk.folderName, desk.stage == .ready ? Say.weight(desk.openItems.reduce(0) { $0 + $1.bytes }) : "Aperta ora", now: true) { desk.show(nil) }
            ForEach(desk.recents) { recent in line(recent.name, Say.since(recent.date), now: false) { desk.open(recent.url) } }
            Button { desk.refresh() } label: { Text("Aggiorna").fontWeight(.medium).frame(maxWidth: .infinity).frame(height: 40) }
                .buttonStyle(Press(fill: Ink.window, over: Ink.hover, radius: 12)).padding(.top, 6)
            Button { desk.pickFolder() } label: { Text("Scegli un'altra cartella").fontWeight(.medium).frame(maxWidth: .infinity).frame(height: 40) }
                .buttonStyle(Press(fill: Ink.text, over: Color(hex: 0x303236), text: .white, radius: 12)).padding(.top, 6)
        }
        .padding(8).frame(width: 286)
        .floating(.white, radius: 18, blur: 24, drop: 18)
    }

    private func line(_ name: String, _ detail: String, now: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: "folder").font(.system(size: 14.5)).frame(width: 34, height: 34)
                    .background(Ink.window, in: .rect(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Text(detail).font(.system(size: 12.5)).foregroundStyle(Color(hex: 0x66686c)).monospacedDigit()
                }
                Spacer(minLength: 0)
                if now { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(hex: 0x0b6b57)) }
            }.padding(.horizontal, 10).padding(.vertical, 8)
        }.buttonStyle(Press(over: Color(hex: 0xf1f1ee), radius: 12))
    }
}

/// The last five files binned from here. All the others are one click away.
struct BinMenu: View {
    @ObservedObject var desk: Desk

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(Say.elements(desk.bin.count)) nel Cestino").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .padding(.horizontal, 10).frame(height: 30)
            VStack(spacing: 0) { ForEach(desk.bin.suffix(5).reversed()) { Line(desk: desk, item: $0).transition(.opacity) } }
            if desk.bin.count > 5 {
                Button { desk.enterBin() } label: { Text("Vedi tutti").fontWeight(.medium).frame(maxWidth: .infinity).frame(height: 38) }
                    .buttonStyle(Press(fill: Ink.window, over: Ink.hover, radius: 12))
            }
        }
        .padding(8).frame(width: 372)
        .floating(.white, radius: 18, blur: 24, drop: 18)
    }

    private struct Line: View {
        let desk: Desk
        let item: Item
        @State private var hover = false

        var body: some View {
            HStack(spacing: 12) {
                Face42(item: item, badge: false, open: hover)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Text(Say.weight(item.bytes)).font(.system(size: 12.5)).foregroundStyle(Ink.soft)
                }
                Spacer(minLength: 0)
                Button { desk.recover([item]) } label: {
                    Text("Recupera").font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 30)
                }.buttonStyle(.small).accessibilityLabel("Recupera \(item.name)")
            }
            .padding(.horizontal, 10).frame(height: 52)
            .background(hover ? Ink.pane : .clear, in: .rect(cornerRadius: 12))
            .onHover { hover = $0 }.animation(.tint, value: hover)
        }
    }
}

/// Three switches, then the keys to know.
struct SettingsMenu: View {
    @ObservedObject var desk: Desk
    @ObservedObject private var settings = Settings.shared

    private static let keys: [(String, String, String)] = [
        ("Cestina", "←", "in Swipe"), ("Tieni", "→", "in Swipe"), ("Dopo", "D", "in Swipe"), ("Cestina", "⌫", "in Lista"),
        ("Ingrandisci", "spazio", ""), ("Cerca", "⌘F", ""), ("Cerca nelle sottocartelle", "⇧⌘F", ""), ("Seleziona tutti", "⌘A", "in Lista"), ("Chiudi", "esc", "")]

    var body: some View {
        let learned = Patterns.shared.choicesLearned
        VStack(alignment: .leading, spacing: 0) {
            Text("Impostazioni").font(.system(size: 15, weight: .semibold)).padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 8)
            option("Riapri l'ultima cartella", "All'avvio, senza richiedertela", settings.reopenLast) { settings.reopenLast = $0 }
            option("Mostra i file nascosti", "Di norma sono roba di sistema", settings.showHidden) { desk.setHidden($0) }
            ZStack(alignment: .trailing) {
                option("Impara dalle mie scelte",
                       learned == 0 ? "Non salva mai i nomi dei file" : "Ha imparato da \(learned == 1 ? "1 scelta" : "\(learned) scelte")",
                       settings.useLearning) { desk.setLearning($0) }
                if learned > 0 {
                    Button { desk.forgetLearned() } label: { Text("Azzera").font(.system(size: 13, weight: .medium)).padding(.horizontal, 11).frame(height: 30) }
                        .buttonStyle(Press(fill: Ink.window, over: Ink.box, radius: 9)).padding(.trailing, 60)
                        .accessibilityLabel("Azzera quello che ha imparato")
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Scorciatoie da tastiera").font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.soft).padding(.bottom, 4)
                ForEach(Self.keys.indices, id: \.self) { i in
                    let (name, key, place) = Self.keys[i]
                    HStack(spacing: 6) {
                        Text(name)
                        Text(place).foregroundStyle(Ink.soft)
                        Spacer(minLength: 0)
                        Key(name: key)
                    }.frame(height: 28)
                }
            }
            .padding(.leading, 12).padding(.trailing, 10).padding(.top, 8).padding(.bottom, 9)
            .background(Ink.pane, in: .rect(cornerRadius: 14, style: .continuous)).padding(.top, 8)
        }
        .padding(8).frame(width: 348)
        .floating(.white, radius: 18, blur: 24, drop: 18)
    }

    private func option(_ name: String, _ detail: String, _ on: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Button { withAnimation(.glide) { set(!on) } } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).fontWeight(.medium)
                    Text(detail).font(.system(size: 12.5)).foregroundStyle(Color(hex: 0x66686c)).monospacedDigit()
                }
                Spacer(minLength: 0)
                Capsule().fill(on ? Ink.text : Color(hex: 0xd3d3cf)).frame(width: 38, height: 23)
                    .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).frame(width: 17, height: 17).padding(3) }
            }.padding(.horizontal, 10).padding(.vertical, 9)
        }
        .buttonStyle(Press(over: Color(hex: 0xf1f1ee), radius: 12))
        .accessibilityElement(children: .combine).accessibilityValue(on ? "Attivo" : "Spento").accessibilityAddTraits(.isToggle)
    }
}

/// "Svuotare il Cestino?" The red folder comes from where it was.
struct AskEmpty: View {
    @ObservedObject var desk: Desk

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).overlay(Ink.window.opacity(0.97)).onTapGesture { desk.ask(false) }
            VStack(spacing: 0) {
                Folder(glass: .trash, papers: desk.bin.suffix(3).flatMap { $0.papers.prefix(1) })
                    .arriving(from: Frames.all["end"] ?? Frames.all["bin"]).padding(.bottom, 26)
                Text("Svuotare il Cestino?").font(.system(size: 38)).tracking(-1.4).rising(0.06)
                Text("Spariscono tutti e non si possono più recuperare.").font(.system(size: 15)).foregroundStyle(Ink.soft)
                    .padding(.top, 6).padding(.bottom, 24).rising(0.1)
                HStack(spacing: 10) {
                    box(Say.weight(desk.binBytes), "Cestinati con Sweep", Say.count(desk.bin))
                    box("Resta lì", "Quello che c'era già", "Sweep non lo tocca")
                }.rising(0.14)
                HStack(spacing: 10) {
                    Button { desk.ask(false) } label: { word("Non ancora") }.buttonStyle(.secondary)
                    Button { Task { await desk.emptyBin() } } label: { word("Elimina \(Say.count(desk.bin))") }
                        .buttonStyle(Press(fill: Ink.red, over: Ink.redDeep, text: .white, radius: 14)).disabled(desk.emptying)
                }.padding(.top, 22).rising(0.18)
            }
            .monospacedDigit().frame(width: 460)
        }
    }

    private func word(_ text: String) -> some View { Text(text).font(.system(size: 14.5, weight: .medium)).frame(maxWidth: .infinity).frame(height: 48) }
    private func box(_ big: String, _ a: String, _ b: String) -> some View {
        VStack(spacing: 2) {
            Text(big).font(.system(size: 22, weight: .medium)).tracking(-0.4)
            Text("\(a)\n\(b)").font(.system(size: 13.5)).foregroundStyle(Ink.soft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.top, 15).padding(.bottom, 14)
        .background(.white, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

/// The proof behind a suggestion: the two things, side by side.
struct Compare: View {
    @ObservedObject var desk: Desk
    let item: Item

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).overlay(Ink.window.opacity(0.6)).onTapGesture { desk.compare(nil) }
            VStack(alignment: .leading, spacing: 0) {
                Text(desk.hint(item)?.family.short ?? "").font(.system(size: 24, weight: .semibold)).tracking(-0.5)
                Text(line).font(.system(size: 15)).foregroundStyle(Ink.soft).padding(.top, 4).padding(.bottom, 18)
                HStack(alignment: .top, spacing: 14) {
                    other.rising(0.05)
                    box(copy ? "Questa copia" : "Questo file", item.name, since(item)) { Thumb(url: item.live, kind: item.kind, side: 560) }.rising(0.11)
                }
                HStack(spacing: 9) { Image(systemName: sure ? "checkmark" : "questionmark").font(.system(size: 12, weight: .semibold)); Text(proof) }
                    .font(.system(size: 14.5, weight: .medium)).foregroundStyle(Color(hex: sure ? 0x0c5945 : 0x7a5200))
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: sure ? 0xd8eee5 : 0xfcefcf), in: .rect(cornerRadius: 14, style: .continuous))
                    .padding(.top, 14).padding(.bottom, 18).rising(0.17)
                HStack(spacing: 10) {
                    Spacer()
                    Button { desk.compare(nil) } label: { Text("Chiudi").bigLabel() }.buttonStyle(.secondary)
                    Button { desk.decideCompared(.keep) } label: { Text(copy ? "Tieni tutti e due" : "Tieni il file").bigLabel() }.buttonStyle(.secondary)
                    Button { desk.decideCompared(.trash) } label: { Text(copy ? "Cestina la copia" : "Cestina il file").bigLabel() }
                        .buttonStyle(Press(fill: Ink.red, over: Ink.redDeep, text: .white, radius: 14))
                }
            }
            .padding(26).frame(width: 780)
            .floating(.white, radius: 28, blur: 35, drop: 24)
        }
    }

    private var copy: Bool { if case .copy = item.hint { true } else { false } }
    /// Only an archive we could not look into leaves a doubt.
    private var sure: Bool { if case .extracted(_, false) = item.hint { false } else { true } }

    private var line: String {
        switch item.hint {
        case .copy: "Ecco i due file, uno accanto all'altro."
        case .installed: "Il programma è già installato, questo file serviva solo per metterlo."
        default: sure ? "Il contenuto è già nella cartella accanto." : "Qui accanto c'è una cartella con lo stesso nome."
        }
    }
    private var proof: String {
        switch item.hint {
        case .copy: "Contenuto confrontato: è identico"
        case .installed: "Trovata in Applicazioni"
        default: sure ? "I file dentro sono gli stessi" : "Non posso guardare dentro questo archivio, controlla tu"
        }
    }

    @ViewBuilder private var other: some View {
        switch item.hint {
        case .copy(let id):
            if let first = desk.item(id) { box("Originale", first.name, since(first)) { Thumb(url: first.live, kind: first.kind, side: 560) } }
        case .installed(let app):
            box("App installata", app.deletingPathExtension().lastPathComponent,
                Installed.version(app).map { "In Applicazioni, versione \($0)" } ?? "In Applicazioni") {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().aspectRatio(contentMode: .fit).padding(30)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0xe3ebfb))
            }
        case .extracted(let id, _):
            if let folder = desk.item(id) {
                box("Cartella già aperta", folder.name, "In \(folder.home), \(Say.elements(folder.entry.childCount ?? 0))") {
                    Folder(glass: FileKind.dir.glass, papers: folder.papers, scale: 0.92)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0xe6e9f6))
                }
            }
        default: EmptyView()
        }
    }

    private func since(_ item: Item) -> String { "In \(item.home) dal \(Say.day(item.entry.referenceDate)), \(Say.weight(item.bytes))" }

    private func box(_ label: String, _ name: String, _ detail: String, @ViewBuilder face: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            face().frame(height: 196).frame(maxWidth: .infinity).clipShape(.rect(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.system(size: 13)).foregroundStyle(Ink.soft)
                Text(name).font(.system(size: 15.5, weight: .semibold)).truncationMode(.middle)
                Text(detail).font(.system(size: 13.5)).foregroundStyle(Ink.soft)
            }.lineLimit(1).padding(.horizontal, 6).padding(.top, 12)
        }
        .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 14)
        .frame(maxWidth: .infinity).background(Color(hex: 0xf4f4f2), in: .rect(cornerRadius: 18, style: .continuous))
    }
}
