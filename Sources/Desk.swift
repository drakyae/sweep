import SwiftUI

/// The state of the page. The order of the files is decided by the sort alone: choices mark the files where they are.
@MainActor
final class Desk: ObservableObject {

    enum Stage: Equatable { case welcome, weighing, ready, empty, locked }
    enum Tab: Hashable { case all, tips, kind(FileKind) }
    enum Mode: CaseIterable { case list, swipe }
    enum Sort: CaseIterable { case weight, age
        var name: String { self == .weight ? "Più pesanti" : "Più vecchi" }
    }
    enum BinSort: CaseIterable { case last, weight
        var name: String { self == .last ? "Ultimi cestinati" : "Più pesanti" }
    }
    enum Menu { case place, bin, settings }

    @Published private(set) var stage = Stage.welcome
    @Published private(set) var folder: URL?
    @Published private(set) var weighed = (done: 0, total: 0)
    /// The folder you clicked in the welcome screen, so it can travel to the next one.
    private(set) var picked: (key: String, glass: Glass)?

    @Published private(set) var items: [Item] = [] { didSet { byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) } }
    @Published private(set) var choices: [UUID: Decision] = [:]
    /// What went to the Trash from Sweep, in the order it went.
    @Published private(set) var bin: [Item] = [] { didSet { if ready { store.save(bin) } } }
    /// Binned, and then emptied.
    @Published private(set) var gone: Set<UUID> = []
    @Published private(set) var freed: Int64 = 0
    /// Files the Mac would not bin, and why.
    @Published private(set) var refused: [UUID: String] = [:]
    @Published private(set) var refusals = 0
    /// The kinds, heaviest first. Set when the folder opens: tabs do not move while you work.
    @Published private(set) var kinds = FileKind.allCases

    /// How many files came in since the folder was read, and which were added last.
    @Published private(set) var waiting = 0
    @Published private(set) var arrived: Set<UUID> = []

    @Published private(set) var tab = Tab.all
    /// Which way the list should slide: the side of the tab you are going to.
    @Published private(set) var heading: CGFloat = 0
    @Published private(set) var mode = Mode.list
    @Published private(set) var sort = Sort.weight
    @Published private(set) var query = ""
    @Published private(set) var showsSmall = false
    @Published private(set) var focus: UUID?
    @Published private(set) var selection: Set<UUID> = []
    /// The list stays up even if everything in it is decided: you asked for it.
    @Published private var peek = true

    /// Looking in every folder inside the one you started from. The results take the place of the files, which wait in `levels`.
    @Published private(set) var everywhere = false
    @Published private(set) var seeking = false
    @Published private(set) var more = false
    private var looking: Task<Void, Never>?
    /// Folders weighed for the results: typing on, they are not weighed again.
    private var heavy: [String: Item] = [:]
    /// Every name in there, read once.
    private var index: Task<[Everywhere.Entry], Never>?

    /// Inside the Trash. It takes the place of the list, and remembers where you were.
    @Published private(set) var inBin = false
    @Published private(set) var binSort = BinSort.last
    private var before: (focus: UUID?, query: String, small: Bool)?

    @Published private(set) var menu: Menu?
    @Published private(set) var zoomed: Item?
    /// The file whose face is up there, big or on its way: its small one is not in its place.
    @Published var lifted: UUID?
    @Published private(set) var comparing: Item?
    @Published private(set) var asking = false
    @Published private(set) var emptying = false
    @Published var wantsSearch = 0
    @Published private(set) var toast: Toast?
    /// The choice a card is being dragged towards, or the button of the key just pressed.
    @Published var leaning: Decision?
    /// How the last cards left, so each one flies its own way.
    private(set) var thrown: [UUID: Decision] = [:]
    @Published private(set) var round = 0
    @Published private(set) var flights: [Flight] = []
    @Published private(set) var bumps = 0

    struct Toast: Equatable { let id = UUID(); let text: String }
    struct Flight: Identifiable { let id = UUID(); let item: Item; let from: CGRect; let to: CGRect; let delay: Double }

    /// The folders you came through to get here, the first one is where you started.
    @Published private(set) var trail: [URL] = []
    /// Every folder you have been in keeps its files and your place. Choices are shared: each file has its own id.
    private var levels: [String: Level] = [:]
    private struct Level {
        var items: [Item]
        let kinds: [FileKind], tab: Tab, mode: Mode, query: String, small: Bool, focus: UUID?, peek: Bool, arrived: Set<UUID>, hidden: Bool
    }

    private var byID: [UUID: Item] = [:]
    private var loading: Task<Void, Never>?
    private var watcher: DispatchSourceFileSystemObject?
    private var checking: Task<Void, Never>?
    private let store: BinFile
    private var ready = false

    init(store: BinFile = .standard) {
        self.store = store
        bin = store.load()
        ready = true
    }

    // MARK: Opening a folder

    private static let lastKey = "sweep.lastFolder", recentKey = "sweep.recent"

    func start() {
        guard Settings.shared.reopenLast, let path = UserDefaults.standard.string(forKey: Self.lastKey),
              FileManager.default.fileExists(atPath: path) else { return }
        open(URL(fileURLWithPath: path))
    }

    struct Recent: Identifiable { let url: URL; let date: Date; var id: String { url.path }
        var name: String { Everywhere.name(url) }
    }
    var recents: [Recent] {
        (UserDefaults.standard.dictionary(forKey: Self.recentKey) as? [String: Date] ?? [:])
            .map { Recent(url: URL(fileURLWithPath: $0.key), date: $0.value) }
            .filter { $0.url != folder && FileManager.default.fileExists(atPath: $0.url.path) }
            .sorted { $0.date > $1.date }.prefix(3).map { $0 }
    }

    private func remember(_ url: URL) {
        UserDefaults.standard.set(url.path, forKey: Self.lastKey)
        var all = UserDefaults.standard.dictionary(forKey: Self.recentKey) as? [String: Date] ?? [:]
        all[url.path] = .now
        let kept = all.sorted { $0.value > $1.value }.prefix(6)
        UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) }), forKey: Self.recentKey)
    }

    func pickFolder() {
        show(nil)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Apri"
        panel.message = "Quale cartella vuoi pulire?"
        panel.directoryURL = folder ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    func open(_ url: URL, remember keep: Bool = true, picked: (String, Glass)? = nil) {
        if trail.contains(where: { $0.path == url.path }) { return leave(to: url) }
        if keep { remember(url) }
        self.picked = picked.map { ($0.0, $0.1) }
        withAnimation(.slide) {
            trail = []; levels = [:]
            choices = [:]; refused = [:]; gone = []; freed = 0; mode = .list
            blank(url)
        }
        load(url)
    }

    /// A folder about to be read.
    private func blank(_ url: URL) {
        stopWatching()
        folder = url; stage = .weighing; weighed = (0, 0)
        items = []; waiting = 0; arrived = []
        tab = .all; query = ""; showsSmall = false; peek = true; focus = nil
        clearAbove()
    }

    private func clearAbove() {
        selection = []; menu = nil; zoomed = nil; comparing = nil; asking = false; inBin = false; before = nil
        looking?.cancel(); index?.cancel(); index = nil; everywhere = false; seeking = false; more = false
    }

    /// Reads `url` and shows it. With `first` you stay where you are until it is ready, or until it takes long enough to say so.
    private func load(_ url: URL, first: (@MainActor () -> Bool)? = nil) {
        loading?.cancel()
        let hidden = Settings.shared.showHidden
        loading = Task { [weak self] in
            let reading = Task.detached(priority: .userInitiated) {
                try await Reader.read(url, hidden: hidden) { done, total in
                    Task { @MainActor in if self?.folder == url { self?.weighed = (done, total) } }
                }
            }
            var moved = first == nil
            let late = Task { @MainActor in
                // A screen that lasts a blink only looks like a mistake.
                guard let first else { try? await Task.sleep(for: .seconds(0.7)); return }
                try? await Task.sleep(for: .seconds(0.25))
                guard !Task.isCancelled else { return }
                moved = true
                if withAnimation(.slide, { first() }) { try? await Task.sleep(for: .seconds(0.7)) } else { self?.loading?.cancel() }
            }
            let result = await reading.result
            if first != nil, !moved { late.cancel() }
            await late.value
            guard !Task.isCancelled, let self else { return }
            withAnimation(.slide) {
                // All in one go: emptied first and filled after, the page would blink.
                if !moved, first?() != true { return }
                switch result {
                case .success(let found):
                    let weights = Dictionary(grouping: found, by: \.kind).mapValues { $0.reduce(0) { $0 + $1.bytes } }
                    self.kinds = FileKind.allCases.enumerated().sorted {
                        let a = weights[$0.element] ?? 0, b = weights[$1.element] ?? 0
                        return a == b ? $0.offset < $1.offset : a > b
                    }.map(\.element)
                    self.items = self.learned(found)
                    self.stage = found.isEmpty ? .empty : .ready
                    self.settle()
                    self.watch(url)
                case .failure: self.stage = .locked
                }
            }
        }
    }

    // MARK: Folders inside the folder

    var parentName: String? { trail.last.map(Everywhere.name) }

    /// A folder of the list becomes the page: same tabs, same choices.
    func enter(_ item: Item) {
        guard stage == .ready, !inBin, item.kind == .dir, item.place == nil, let from = folder else { return }
        guard item.entry.exists else { return refresh(known: true) }
        focus = item.id
        let url = item.url
        if let level = levels[url.path] {
            heading = 1
            withAnimation(.slide) { park(); trail.append(from); resume(level, at: url, peek: true) }
            return refresh(known: level.hidden == Settings.shared.showHidden)
        }
        load(url) { [weak self] in
            guard let self, self.folder == from, self.choices[item.id] != .trash else { return false }
            self.heading = 1
            self.picked = nil
            self.park(); self.trail.append(from); self.blank(url)
            return true
        }
    }

    /// Back to where you came in, on the same folder. What it weighs now is read again.
    func leave(to wanted: URL? = nil) {
        guard let back = wanted ?? trail.last, let at = trail.firstIndex(where: { $0.path == back.path }), let level = levels[back.path] else { return }
        loading?.cancel()
        leaveBin()
        heading = -1
        withAnimation(.slide) {
            if stage == .ready || stage == .empty { park() }
            trail.removeSubrange(at...)
            resume(level, at: back, peek: level.peek)
        }
        refresh(known: level.hidden == Settings.shared.showHidden)
    }

    private func park() {
        guard let folder, !everywhere else { return }
        levels[folder.path] = Level(items: items, kinds: kinds, tab: tab, mode: mode, query: query, small: showsSmall, focus: focus, peek: peek,
                                    arrived: arrived, hidden: Settings.shared.showHidden)
    }

    private func resume(_ level: Level, at url: URL, peek: Bool) {
        folder = url
        items = level.items; kinds = level.kinds; tab = level.tab; mode = level.mode; query = level.query; showsSmall = level.small
        arrived = level.arrived; waiting = 0; self.peek = peek; focus = level.focus
        stage = items.isEmpty ? .empty : .ready
        clearAbove()
        settle()
        watch(url)
    }

    private func learned(_ found: [Item]) -> [Item] { Settings.shared.useLearning ? Reader.habits(in: found) : Reader.withoutHabits(found) }

    // MARK: Files that come in while the app is open

    /// It tells you, you decide when: the list never changes under your fingers.
    private func watch(_ url: URL) {
        stopWatching()
        let descriptor = Darwin.open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.count() } }
        source.setCancelHandler { close(descriptor) }
        watcher = source
        source.resume()
    }

    private func stopWatching() {
        watcher?.cancel(); watcher = nil
        checking?.cancel(); checking = nil
    }

    /// One download touches the folder many times: wait for the noise to end.
    private func count() {
        checking?.cancel()
        checking = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled, let self, let folder = self.folder else { return }
            let hidden = Settings.shared.showHidden
            let found = await Task.detached { FolderScanner.scan(folder, includeHidden: hidden).map(\.url.path) }.value
            guard !Task.isCancelled, self.folder == folder else { return }
            let known = Set(self.items.filter { self.choices[$0.id] != .trash }.map(\.url.path))
            withAnimation(.slide) { self.waiting = found.filter { !known.contains($0) && !Self.partial($0) }.count }
        }
    }

    /// A download still under way is not a file yet.
    nonisolated private static func partial(_ path: String) -> Bool {
        ["crdownload", "download", "part", "partial"].contains((path as NSString).pathExtension.lowercased())
    }

    /// Reads the folder again and keeps what you decided. `quiet` when it follows a setting, not your request.
    /// `known` only weighs again what is already listed: anything new is announced as usual.
    func refresh(quiet: Bool = false, known only: Bool = false) {
        if !only { show(nil) }
        if everywhere { readNames(); return seek() }
        guard let folder, stage == .ready || stage == .empty else { return }
        let alive = items.filter { choices[$0.id] != .trash }
        let ids = Dictionary(alive.map { ($0.url.path, $0.id) }, uniquingKeysWith: { a, _ in a })
        let hidden = Settings.shared.showHidden, quiet = quiet || only
        loading?.cancel()
        loading = Task { [weak self] in
            let read = try? await Task.detached(priority: .userInitiated) { () -> (items: [Item], new: Int) in
                let found = try await Reader.read(folder, hidden: hidden, ids: ids, known: only) { _, _ in }
                let new = only ? FolderScanner.scan(folder, includeHidden: hidden).filter { ids[$0.url.path] == nil && !Self.partial($0.url.path) }.count : 0
                return (found, new)
            }.value
            guard !Task.isCancelled, let self, self.folder == folder else { return }
            guard let read else { withAnimation(.slide) { self.stage = .locked }; return }
            let known = Set(ids.values)
            // You may have decided something while it was reading: what you did wins.
            let found = read.items.filter { self.choices[$0.id] != .trash }
            let paths = Set(found.map(\.url.path))
            let fresh = found.filter { !known.contains($0.id) }
            // A binned file keeps its row, unless one with the same name is here again.
            let kept = self.items.filter { !paths.contains($0.url.path) && (self.choices[$0.id] == .trash || !known.contains($0.id) && $0.entry.exists) }
            withAnimation(.slide) {
                let old = Set(self.items.map(\.id))
                self.items = self.learned(found) + kept
                let here = Set(self.items.map(\.id))
                for id in old.subtracting(here) { self.choices[id] = nil }
                self.selection.formIntersection(here)
                self.waiting = read.new
                if !fresh.isEmpty { Thumbs.shared.forget() }
                if !quiet { self.arrived = Set(fresh.map(\.id)) }
                self.stage = self.items.isEmpty ? .empty : .ready
                if only, self.mode == .list, !self.inBin { self.unfoldForFocus() }
                self.settle()
            }
            if !quiet {
                self.say(fresh.isEmpty ? "Non c'è niente di nuovo" : fresh.count == 1 ? "1 file aggiunto" : "\(fresh.count) file aggiunti")
            }
        }
    }

    /// The file you are on may have become a small one, and be folded with them.
    private func unfoldForFocus() {
        if let focus, page.small.contains(where: { $0.id == focus }) { showsSmall = true }
    }

    /// Back from another app: the permission may be there now, and someone may have been in the Trash.
    func wake() {
        if stage == .locked, let folder {
            withAnimation(.slide) { blank(folder) }
            return load(folder)
        }
        let lost = bin.filter { !FileManager.default.fileExists(atPath: $0.live.path) }
        guard !lost.isEmpty else { return }
        let ids = Set(lost.map(\.id))
        withAnimation(.slide) {
            bin.removeAll { ids.contains($0.id) }
            for item in lost {
                if item.entry.exists { choices[item.id] = nil; clearPlace(item.id) } else { gone.insert(item.id) }
            }
            if bin.isEmpty { leaveBin(); if menu == .bin { menu = nil }; asking = false }
            settle()
        }
    }

    // MARK: Reading

    var tabs: [Tab] { [.all, .tips] + kinds.map(Tab.kind) }
    var folderName: String { folder.map(Everywhere.name) ?? "" }

    func settled(_ item: Item) -> Bool { choices[item.id] == .trash || choices[item.id] == .keep }
    var openItems: [Item] { items.filter { !settled($0) } }
    func chosen(_ choice: Decision) -> [Item] { items.filter { choices[$0.id] == choice } }
    func item(_ id: UUID) -> Item? { byID[id] }

    /// A copy whose original is in the Trash is no longer a copy: it is the only one left. Same for an archive.
    func hint(_ item: Item) -> Hint? {
        switch item.hint {
        case .copy(let other), .extracted(let other, _): return choices[other] == .trash ? nil : item.hint
        default: return item.hint
        }
    }
    func isLast(_ item: Item) -> Bool { item.hint != nil && hint(item) == nil }

    func belongs(_ item: Item, to tab: Tab) -> Bool {
        switch tab {
        case .all: return true
        case .tips: return hint(item) != nil
        case .kind(let kind): return item.kind == kind
        }
    }

    func inTab(_ tab: Tab) -> [Item] { items.filter { belongs($0, to: tab) } }

    func title(_ tab: Tab) -> String {
        switch tab {
        case .all: return "Tutti"
        case .tips: return "Suggerimenti"
        case .kind(let kind): return kind.name
        }
    }
    var longTitle: String { tab == .all ? "Tutti i file" : title(tab) }

    private func ahead(_ a: Item, _ b: Item) -> Bool {
        if sort == .age, a.entry.referenceDate != b.entry.referenceDate { return a.entry.referenceDate < b.entry.referenceDate }
        if a.bytes != b.bytes { return a.bytes > b.bytes }
        return a.name.localizedStandardCompare(b.name) == .orderedAscending
    }

    private var words: String { query.trimmingCharacters(in: .whitespaces) }
    var searching: Bool { !words.isEmpty }
    private var split: [String] { words.split(separator: " ").map(String.init) }
    private func found(_ item: Item) -> Bool { everywhere && !inBin || split.allSatisfy { item.name.localizedStandardContains($0) } }

    /// One ordered pool feeds both the list and the swipe.
    var pool: [Item] {
        let files = inTab(tab).filter(found).sorted(by: ahead)
        guard tab == .tips else { return files }
        return Hint.Family.allCases.flatMap { family in files.filter { hint($0)?.family == family } }
    }
    /// What the swipe still has to show you.
    var deck: [Item] { pool.filter { choices[$0.id] == nil } }

    var binRows: [Item] {
        let rows = bin.filter(found)
        return binSort == .weight ? rows.sorted { $0.bytes > $1.bytes } : rows.reversed()
    }

    struct Section: Identifiable { let family: Hint.Family?; let rows: [Item]; var id: Int { family?.rawValue ?? -1 } }
    struct Page { let sections: [Section]; let small: [Item]; var rows: [Item] { sections.flatMap(\.rows) } }

    /// What the list shows. Files under 1 MB stay folded when they are many: they are not why you are here.
    var page: Page {
        if inBin { return Page(sections: [Section(family: nil, rows: binRows)], small: []) }
        let pool = pool
        if tab == .tips {
            return Page(sections: Hint.Family.allCases.compactMap { family in
                let rows = pool.filter { hint($0)?.family == family }
                return rows.isEmpty ? nil : Section(family: family, rows: rows)
            }, small: [])
        }
        let small = pool.filter { $0.bytes < Reader.floor && !settled($0) }
        guard !showsSmall, words.isEmpty, sort == .weight, small.count > 5 else {
            return Page(sections: [Section(family: nil, rows: pool)], small: [])
        }
        let ids = Set(small.map(\.id))
        return Page(sections: [Section(family: nil, rows: pool.filter { !ids.contains($0.id) })], small: small)
    }

    var focused: Item? { focus.flatMap { id in inBin ? bin.first { $0.id == id } : byID[id] } }
    var selected: [Item] { (inBin ? bin : items).filter { selection.contains($0.id) } }
    var binBytes: Int64 { bin.reduce(0) { $0 + $1.bytes } }

    /// Nothing left to decide in this tab, and you have just made the last choice.
    var ended: Bool {
        guard stage == .ready, !inBin, !everywhere else { return false }
        if mode == .swipe { return focus == nil }
        return words.isEmpty && !peek && inTab(tab).allSatisfy(settled)
    }
    /// Everything is decided: the screen that says so belongs to no tab.
    var finished: Bool { ended && words.isEmpty && openItems.isEmpty }

    // MARK: Moving around

    /// A tab always opens its list.
    func go(_ next: Tab) {
        guard next != tab || ended else { return }
        let from = tabs.firstIndex(of: tab) ?? 0, to = tabs.firstIndex(of: next) ?? 0
        heading = to == from ? 0 : to > from ? 1 : -1
        withAnimation(.slide) {
            tab = next; peek = true
            if openItems.isEmpty { mode = .list }
            restart()
        }
    }

    private func restart() { selection = []; showsSmall = false; focus = nil; settle() }

    func order(_ next: Sort) {
        guard next != sort else { return }
        heading = 0
        withAnimation(.slide) { sort = next; peek = true; restart() }
    }
    func order(_ next: BinSort) {
        guard next != binSort else { return }
        heading = 0
        withAnimation(.slide) { binSort = next; focus = nil; settle() }
    }

    /// List and swipe are two ways to look at the same files: the one you are on stays the same.
    func view(_ next: Mode) {
        guard next != mode else { return }
        withAnimation(.slide) {
            selection = []; mode = next
            if next == .list {
                peek = true
                unfoldForFocus()
            }
            settle()
        }
    }

    /// From an end screen back to the rows.
    func review() { withAnimation(.slide) { mode = .list; peek = true; restart() } }

    func search(_ text: String) {
        guard text != query else { return }
        withAnimation(.slide) { query = text; settle() }
        if everywhere, !inBin { seek() }
    }

    // MARK: Looking everywhere

    var canSeek: Bool { words.count > 1 }

    /// The folder you chose at the beginning, however deep you are now.
    var root: URL? { trail.first ?? folder }
    var rootName: String { root.map(Everywhere.name) ?? "" }
    var deepSearch: String { rootName == "Tutto il Mac" ? "Cerca in tutto il Mac" : "Cerca in \(rootName) e nelle sottocartelle" }

    private func readNames() {
        index?.cancel()
        guard let root else { return }
        let hidden = Settings.shared.showHidden
        index = Task.detached(priority: .userInitiated) { Everywhere.list(root, hidden: hidden) }
    }

    /// From this folder to all of them and back, with the same words.
    func look(everywhere on: Bool) {
        guard on != everywhere, !inBin, let folder, stage == .ready else { return }
        let text = query
        heading = on ? 1 : -1
        loading?.cancel()
        if on {
            withAnimation(.slide) {
                park(); stopWatching()
                everywhere = true; heavy = [:]; readNames()
                items = []; waiting = 0; arrived = []; selection = []; menu = nil
                tab = .all; mode = .list; focus = nil
            }
            seek()
        } else if let level = levels[folder.path] {
            withAnimation(.slide) { resume(level, at: folder, peek: true); query = text; settle() }
            refresh(known: level.hidden == Settings.shared.showHidden)
        }
    }

    private func seek() {
        looking?.cancel()
        guard canSeek else {
            withAnimation(.slide) { items = []; more = false; seeking = false; selection = []; settle() }
            return
        }
        withAnimation(.tint) { seeking = true }
        // A file already met keeps its id, and so what you decided about it.
        var ids: [String: UUID] = [:]
        for item in levels.values.flatMap(\.items) + items where choices[item.id] != .trash { ids[item.url.path] = item.id }
        let split = split, index = index, here = folder?.path ?? "", known = ids, heavy = heavy
        looking = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled, let all = await index?.value, !Task.isCancelled else { return }
            let work = Task.detached(priority: .userInitiated) { () -> (items: [Item], more: Bool) in
                let found = Everywhere.find(split, in: all, here: here)
                let items = await withTaskGroup(of: Item?.self) { group in
                    for url in found.urls {
                        group.addTask {
                            guard !Task.isCancelled, let entry = FolderScanner.entry(for: url) else { return nil }
                            if let old = heavy[url.path], old.entry.dateModified == entry.dateModified, old.id == known[url.path] ?? old.id { return old }
                            return await Reader.stoppable(entry, id: known[url.path])
                        }
                    }
                    return await group.reduce(into: [Item]()) { if let item = $1 { $0.append(item) } }
                }
                return (items, found.more)
            }
            let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard !Task.isCancelled, let self, self.everywhere else { return }
            withAnimation(.slide) {
                for item in result.items where item.kind == .dir { self.heavy[item.url.path] = item }
                self.focus = nil
                self.items = result.items; self.more = result.more; self.seeking = false
                self.selection.formIntersection(Set(result.items.map(\.id)))
                self.settle()
            }
        }
    }

    func look(at item: Item) { withAnimation(.glide) { focus = item.id } }

    func step(_ direction: Int) {
        let rows = page.rows
        guard !rows.isEmpty, mode == .list || inBin else { return }
        let at = rows.firstIndex { $0.id == focus } ?? 0
        withAnimation(.glide) { focus = rows[max(0, min(rows.count - 1, at + direction))].id }
    }

    func unfoldSmall() { withAnimation(.slide) { showsSmall = true } }

    /// The file you are on is always one the page shows.
    private func settle() {
        if mode == .swipe, !inBin {
            let deck = deck
            if !deck.contains(where: { $0.id == focus }) { focus = deck.first?.id; round += 1 }
            return
        }
        if ended { focus = nil; return }
        let page = page
        if !page.rows.contains(where: { $0.id == focus }) { focus = page.rows.first?.id ?? page.small.first?.id }
    }

    // MARK: Selecting

    var pickable: [Item] { let page = page; return inBin ? page.rows : (page.rows + page.small).filter { !settled($0) } }

    func toggle(_ item: Item) {
        guard inBin || !settled(item) else { return }
        withAnimation(.slide) {
            if selection.remove(item.id) == nil { selection.insert(item.id) }
            focus = item.id
        }
    }
    func toggleSmall() {
        let ids = Set(page.small.map(\.id))
        withAnimation(.slide) { if ids.isSubset(of: selection) { selection.subtract(ids) } else { selection.formUnion(ids) } }
    }
    func selectAll() {
        guard mode == .list || inBin, !ended else { return }
        withAnimation(.slide) { selection = Set(pickable.map(\.id)) }
    }
    func clearSelection() { withAnimation(.slide) { selection = [] } }

    // MARK: Deciding

    /// The file you are on, then the next one is ready.
    func decide(_ choice: Decision) {
        guard let item = focused, !inBin, !settled(item), stage == .ready else { return }
        if mode == .swipe { return toss(item, choice) }
        let before = page, at = before.rows.firstIndex { $0.id == item.id } ?? 0
        withAnimation(.slide) {
            guard apply(choice, to: [item]).isEmpty, !ended else { return settle() }
            let still = Set(page.rows.map(\.id))
            let free = { (next: Item) in !self.settled(next) && still.contains(next.id) }
            if let next = before.rows.dropFirst(at + 1).first(where: free) ?? before.rows.prefix(at).last(where: free) {
                focus = next.id
            } else if let next = before.small.first(where: { $0.id != item.id }) {
                showsSmall = true; focus = next.id
            } else { settle() }
        }
    }

    private func toss(_ item: Item, _ choice: Decision) {
        let order = pool, at = order.firstIndex { $0.id == item.id } ?? 0
        thrown = [item.id: choice].merging(thrown.count > 6 ? [:] : thrown) { new, _ in new }
        leaning = choice
        Task { try? await Task.sleep(for: .seconds(0.19)); if leaning == choice { leaning = nil } }
        withAnimation(.slide) {
            guard apply(choice, to: [item]).isEmpty else { return }
            let next = order.dropFirst(at + 1).first { choices[$0.id] == nil && byID[$0.id] != nil && belongs($0, to: tab) }
            focus = next?.id ?? deck.first?.id
            round += 1
        }
    }

    func decideSelection(_ choice: Decision) {
        let chosen = selected
        guard !chosen.isEmpty, !inBin else { return }
        withAnimation(.slide) {
            let left = apply(choice, to: chosen)
            selection = []
            if let first = left.first { focus = first.id }
            settle()
        }
    }

    /// From the comparison, where the file may not be the one you are on.
    func decideCompared(_ choice: Decision) {
        guard let item = comparing else { return }
        compare(nil)
        look(at: item)
        decide(choice)
    }

    /// Returns the ones the Mac refused.
    @discardableResult
    private func apply(_ choice: Decision, to wanted: [Item]) -> [Item] {
        // Among the results a folder may come with its own files: they follow it.
        let roots = everywhere && choice == .trash ? wanted.filter { $0.kind == .dir }.map { $0.url.path + "/" } : []
        let chosen = wanted.filter { item in !roots.contains { item.url.path.hasPrefix($0) } }
        var left: [Item] = [], sent: [Item] = [], lost = 0
        for item in chosen {
            guard item.entry.exists else { items.removeAll { $0.id == item.id }; lost += 1; continue }
            if choice == .trash, Everywhere.needed(item.url) {
                refused[item.id] = "Non cestinata, serve al Mac"; left.append(item); continue
            }
            if choice == .trash {
                do {
                    guard let place = try Trash.move(item.url) else { throw CocoaError(.fileWriteUnknown) }
                    Thumbs.shared.carry(item.url, place)
                    var binned = item
                    binned.place = place
                    for (from, to) in zip(item.inside, binned.liveInside) { Thumbs.shared.carry(from, to) }
                    sent.append(binned)
                    if let i = items.firstIndex(where: { $0.id == item.id }) { items[i].place = place }
                    for key in levels.keys { if let i = levels[key]!.items.firstIndex(where: { $0.id == item.id }) { levels[key]!.items[i].place = place } }
                    if everywhere, item.kind == .dir { items.removeAll { $0.url.path.hasPrefix(item.url.path + "/") } }
                } catch {
                    refused[item.id] = Self.reason(error); left.append(item); continue
                }
            }
            choices[item.id] = choice
            refused[item.id] = nil
            if Settings.shared.useLearning, choice != .postpone { Patterns.shared.record(item.entry, choice) }
        }
        peek = false
        if !sent.isEmpty { heavy = heavy.filter { path, _ in !sent.contains { $0.url.path.hasPrefix(path) } } }
        if !sent.isEmpty { bin += sent; fly(sent) }
        if !left.isEmpty {
            refusals += 1
            let done = chosen.count - left.count - lost
            say(done == 0 && left.count == 1 ? "\(left[0].name) è rimasto qui"
                : "\(done) nel Cestino, " + (left.count == 1 ? "1 è rimasto qui" : "\(left.count) sono rimasti qui"))
        } else if lost > 0 { say(lost == 1 ? "Non era più in questa cartella" : "\(lost) non erano più in questa cartella") }
        return left
    }

    private static func reason(_ error: Error) -> String {
        switch (error as NSError).code {
        case NSFileWriteNoPermissionError, NSFileReadNoPermissionError: return "Non cestinato, manca il permesso"
        case NSFileWriteVolumeReadOnlyError: return "Non cestinato, il disco è di sola lettura"
        default: return "Non cestinato, il Mac non lo permette"
        }
    }

    /// The files you can see fly into the Trash.
    private func fly(_ sent: [Item]) {
        bumps += 1
        guard mode == .list, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let list = Frames.all["list"], let to = Frames.all["bin"] else { return }
        let new = sent.compactMap { item in Frames.all[item.id.uuidString].map { (item, $0) } }
            .filter { list.contains(CGPoint(x: $0.1.midX, y: $0.1.midY)) }.sorted { $0.1.minY < $1.1.minY }.prefix(6).enumerated()
            .map { Flight(item: $1.0, from: $1.1, to: to, delay: Double($0) * 0.038) }
        guard !new.isEmpty else { return }
        flights += new
        let ids = Set(new.map(\.id))
        Task { try? await Task.sleep(for: .seconds(0.9)); flights.removeAll { ids.contains($0.id) } }
    }

    /// A kept file goes back to be decided.
    func rethink(_ item: Item) {
        guard choices[item.id] == .keep else { return }
        if Settings.shared.useLearning { Patterns.shared.forget(item.entry, .keep) }
        withAnimation(.slide) { choices[item.id] = nil; focus = item.id }
    }

    /// The postponed ones, again.
    func resume() {
        withAnimation(.slide) {
            var later = inTab(tab).filter { choices[$0.id] == .postpone }
            if later.isEmpty { later = chosen(.postpone); tab = .all }
            for item in later { choices[item.id] = nil }
            mode = .swipe; settle()
        }
    }

    // MARK: The Trash

    func enterBin() {
        guard !inBin, !bin.isEmpty else { return }
        heading = 0
        withAnimation(.slide) {
            before = (focus, query, showsSmall)
            menu = nil; inBin = true; binSort = .last; query = ""; selection = []; focus = nil; settle()
        }
    }

    func leaveBin() {
        guard inBin else { return }
        heading = 0
        withAnimation(.slide) {
            inBin = false; selection = []
            if let before { focus = before.focus; query = before.query; showsSmall = before.small }
            before = nil
            settle()
        }
    }

    /// Out of the Trash and back where they were, again to decide.
    func recover(_ wanted: [Item]) {
        let rows = binRows, at = rows.firstIndex { $0.id == focus } ?? 0
        var back: [Item] = [], trouble: String?
        for item in wanted {
            guard let place = item.place, FileManager.default.fileExists(atPath: place.path) else {
                trouble = "Non lo trovo più nel Cestino"; withAnimation(.slide) { bin.removeAll { $0.id == item.id } }; continue
            }
            guard !item.entry.exists else { trouble = "In \(item.home) c'è già un file con questo nome"; continue }
            do { try Trash.restore(from: place, to: item.url) } catch { trouble = "Non riesco a rimetterlo in \(item.home)"; continue }
            if Settings.shared.useLearning { Patterns.shared.forget(item.entry, .trash) }
            back.append(item)
        }
        if !back.isEmpty {
            let ids = Set(back.map(\.id))
            withAnimation(.slide) {
                bin.removeAll { ids.contains($0.id) }
                selection.subtract(ids)
                for item in back {
                    choices[item.id] = nil
                    clearPlace(item.id)
                    relist(item)
                }
                if bin.isEmpty { menu = menu == .bin ? nil : menu; leaveBin() }
                if inBin {
                    let left = Set(binRows.map(\.id))
                    focus = (rows.dropFirst(at) + rows.prefix(at).reversed()).first { left.contains($0.id) }?.id
                } else if back.count == 1, (mode == .swipe ? deck : page.rows).contains(where: { $0.id == back[0].id }) {
                    focus = back[0].id; round += 1
                }
                settle()
            }
        }
        // Something went back into a folder of this list, which weighs more now.
        if let folder, back.contains(where: { $0.url.path.hasPrefix(folder.path + "/") && $0.url.deletingLastPathComponent().path != folder.path }) {
            refresh(known: true)
        }
        if let trouble { say(trouble) } else if back.count == 1 { say("\(back[0].name) è di nuovo in \(back[0].home)") }
        else { say("\(Say.count(back)) di nuovo in \(back[0].home)") }
    }
    func recoverSelection() { recover(selected) }

    private func clearPlace(_ id: UUID) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].place = nil }
        for key in levels.keys { if let i = levels[key]!.items.firstIndex(where: { $0.id == id }) { levels[key]!.items[i].place = nil } }
    }

    /// A file binned another day has no row yet in its folder.
    private func relist(_ item: Item) {
        var again = item
        again.place = nil
        let home = item.url.deletingLastPathComponent().path
        if home == folder?.path, !everywhere { if byID[item.id] == nil { items.append(again) } }
        else if levels[home]?.items.contains(where: { $0.id == item.id }) == false { levels[home]!.items.append(again) }
    }

    func ask(_ on: Bool) { withAnimation(.slide) { menu = nil; asking = on && !bin.isEmpty } }

    /// **The only place in the app where something is deleted for real**, after an explicit yes, and only what
    /// Sweep itself put in the Trash.
    func emptyBin() async {
        guard asking, !emptying else { return }
        emptying = true
        let doomed = bin
        let deleted = await Task.detached(priority: .userInitiated) { () -> Set<UUID> in
            var done: Set<UUID> = []
            for item in doomed {
                guard let place = item.place, place.pathComponents.contains(where: { $0 == ".Trash" || $0 == ".Trashes" }) else { continue }
                if (try? FileManager.default.removeItem(at: place)) != nil || !FileManager.default.fileExists(atPath: place.path) { done.insert(item.id) }
            }
            return done
        }.value
        let bytes = doomed.filter { deleted.contains($0.id) }.reduce(0) { $0 + $1.bytes }
        withAnimation(.slide) {
            emptying = false; asking = false
            freed += bytes
            gone.formUnion(deleted)
            bin.removeAll { deleted.contains($0.id) }
            if bin.isEmpty { leaveBin() }
            settle()
        }
        let left = doomed.count - deleted.count
        say(left == 0 ? "\(Say.weight(bytes)) liberati" : left == 1 ? "1 non si può eliminare" : "\(left) non si possono eliminare")
    }

    // MARK: Settings

    func setLearning(_ on: Bool) { Settings.shared.useLearning = on; relearn() }
    func forgetLearned() { Patterns.shared.reset(); relearn() }
    private func relearn() { withAnimation(.slide) { items = learned(items); if tab == .tips { selection = [] }; settle() } }
    func setHidden(_ on: Bool) { Settings.shared.showHidden = on; let open = menu; refresh(quiet: true); show(open) }

    // MARK: Above the page

    /// A file is seen big, a folder is entered. In the Trash there is nothing to decide: there you only look inside.
    func zoom(_ item: Item?) {
        if let item, item.kind == .dir, item.place == nil, !inBin { return enter(item) }
        withAnimation(.slide) { zoomed = item }
    }
    func show(_ next: Menu?) { if menu != next { withAnimation(.slide) { menu = next } } }
    func compare(_ item: Item?) { withAnimation(.slide) { comparing = item } }
    func reveal(_ item: Item) { NSWorkspace.shared.activateFileViewerSelecting([item.live]) }

    func say(_ text: String) {
        let note = Toast(text: text)
        withAnimation(.slide) { toast = note }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if toast == note { withAnimation(.easeIn(duration: 0.22)) { toast = nil } }
        }
    }
}
