import SwiftUI

/// Drives the state of the page on a made-up folder. Files really go to the Trash and come back.
@main
struct DeskTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print("  \(ok ? "ok  " : "NO  ")\(what)"); if !ok { failures += 1 } }

    static let memory = FileManager.default.temporaryDirectory.appendingPathComponent("sweep-bin-\(UUID().uuidString).json")

    @MainActor static func open(_ folder: URL) async -> Desk {
        let desk = Desk(store: BinFile(url: memory))
        desk.open(folder, remember: false)
        while desk.stage == .weighing { try? await Task.sleep(for: .milliseconds(20)) }
        return desk
    }

    @MainActor static func main() async {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1]), fm = FileManager.default
        let before = Set((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
        let desk = await open(folder)
        func item(_ name: String) -> Item { desk.items.first { $0.name == name }! }

        print("== READING ==")
        check(desk.stage == .ready && desk.items.count == before.count, "every element is there (\(desk.items.count))")
        check(desk.items.allSatisfy { $0.kind != .dir || $0.mix.reduce(0) { $0 + $1.bytes } == $0.bytes }, "a folder weighs the sum of its kinds")
        let weights = desk.kinds.map { kind in desk.items.filter { $0.kind == kind }.reduce(0) { $0 + $1.bytes } }
        check(weights == weights.sorted(by: >), "tabs go from the heaviest")
        let rows = desk.page.rows
        check(rows.map(\.bytes) == rows.map(\.bytes).sorted(by: >), "list goes from the heaviest")
        check(!desk.page.small.isEmpty && rows.allSatisfy { $0.bytes >= Reader.floor }, "small files are folded")
        check(desk.focus == rows.first?.id, "starts on the first")

        print("== SUGGESTIONS ==")
        let copy = item("lancio-giorno-1 (1).mov"), original = item("lancio-giorno-1.mov")
        check(desk.hint(copy) == .copy(of: original.id) && desk.hint(original) == nil, "the copy is the marked one")
        check(desk.hint(item("texture-pack-vol2.zip"))?.family == .extracted, "archive already open")
        check(item("contratto-affitto.pdf").personal, "personal paper is recognised")

        let names = ["GrandPerspective-3_7_2": "grandperspective", "02_RapidRAW_v1.5.9_macos-14_aarch64": "rapidraw", "Google-Earth": "googleearth",
                     "Affinity-3.2": "affinity", "Notion Calendar 1.2": "notioncalendar", "Figma-126": "figma"]
        check(names.allSatisfy { Installed.plain($0.key) == $0.value }, "installers are read by name, without version and system")

        print("== DECIDING ==")
        let order = desk.page.rows.map(\.id)
        desk.look(at: original); desk.decide(.trash)
        check(!original.entry.exists && desk.bin.count == 1, "binned for real")
        check(desk.page.rows.map(\.id) == order, "the list does not move")
        check(desk.focused.map { !desk.settled($0) } == true, "moves on to one still open")
        check(desk.hint(copy) == nil && desk.isLast(copy), "the copy is now the only one left")
        check(!desk.inTab(.tips).contains { $0.id == copy.id }, "and leaves the suggestions")
        let there = desk.bin[0]
        try? "x".write(to: original.url, atomically: true, encoding: .utf8)
        desk.recover([there])
        check(desk.bin.count == 1, "does not overwrite a file with the same name")
        try? fm.removeItem(at: original.url)
        desk.recover([there])
        check(original.entry.exists && desk.bin.isEmpty && !desk.settled(original), "comes back, to be decided again")
        check(desk.focus == original.id, "and you are on it")

        print("== MANY AT ONCE ==")
        desk.go(.kind(.foto)); desk.selectAll()
        let photos = desk.selected.count
        check(photos == desk.inTab(.kind(.foto)).count && photos > 5, "select all takes the folded ones too (\(photos))")
        desk.decideSelection(.trash)
        check(desk.bin.count == photos && desk.selection.isEmpty, "all binned, selection empty")
        desk.recover(desk.bin)
        check(desk.bin.isEmpty && desk.inTab(.kind(.foto)).allSatisfy(\.entry.exists), "all back")

        print("== KEEP, GONE, REFUSED ==")
        desk.go(.all)
        desk.look(at: copy); desk.decide(.keep)
        check(desk.choices[copy.id] == .keep && copy.entry.exists, "kept")
        desk.rethink(copy); check(!desk.settled(copy), "and back to decide")
        let moved = item("voce-prova-02.wav"), away = folder.deletingLastPathComponent().appendingPathComponent("via.wav")
        try? fm.moveItem(at: moved.url, to: away)
        desk.look(at: moved); desk.decide(.trash)
        check(!desk.items.contains { $0.id == moved.id } && desk.bin.isEmpty, "a file moved elsewhere leaves the list")
        try? fm.moveItem(at: away, to: moved.url)
        try? fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        let stuck = item("intervista-studio-cam-A.mp4")
        desk.look(at: stuck); desk.decide(.trash)
        check(stuck.entry.exists && desk.refused[stuck.id] != nil && desk.focus == stuck.id, "refused: stays, with the reason (\(desk.refused[stuck.id] ?? "-"))")
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)

        print("== SEARCH ==")
        desk.search("INTERVISTA"); check(desk.page.rows.count == 2, "finds by name")
        desk.search("zzz"); check(desk.page.rows.isEmpty && desk.focused == nil, "nothing found, nothing focused")
        desk.search(""); check(desk.focused != nil, "back to the list")

        print("== SWIPE ==")
        desk.go(.all); desk.look(at: original); desk.view(.swipe)
        check(desk.focus == original.id, "stays on the same file")
        let deck = desk.deck.map(\.id), first = desk.focused!
        desk.decide(.postpone)
        check(desk.choices[first.id] == .postpone && first.entry.exists && desk.focus != first.id, "postponed, on to the next")
        let second = desk.focused!
        desk.decide(.trash)
        check(!second.entry.exists && desk.bin.map(\.id) == [second.id], "binned from the card")
        check(desk.deck.map(\.id) == deck.filter { $0 != first.id && $0 != second.id }, "the order of the others is the same")
        desk.recover(desk.bin)
        check(second.entry.exists && desk.focus == second.id, "recovered, it is the card in front")
        desk.view(.list); check(desk.focus == second.id, "back to the list, on the same file")

        print("== INSIDE THE TRASH ==")
        desk.go(.kind(.video)); let place = desk.focus
        desk.selectAll(); desk.decideSelection(.trash)
        let sent = desk.bin.count
        check(desk.ended && !desk.finished, "that tab is over, the work is not")
        desk.review(); check(!desk.ended && desk.page.rows.count == sent, "the list can still be read")
        desk.enterBin(); check(desk.inBin && desk.page.rows.first?.id == desk.bin.last?.id, "last binned first")
        let again = Desk(store: BinFile(url: memory))
        check(again.bin.map(\.name) == desk.bin.map(\.name) && again.bin.allSatisfy { $0.place != nil }, "remembered at the next opening (\(again.bin.count))")
        desk.search("zzz"); check(desk.page.rows.isEmpty, "its own search")
        desk.search(""); desk.toggle(desk.bin[0]); desk.recoverSelection()
        check(desk.bin.count == sent - 1 && desk.inBin, "recovers the selected one and stays")
        desk.recover(desk.bin)
        check(!desk.inBin && desk.bin.isEmpty && desk.tab == .kind(.video), "nothing left: back to the files")
        check(place != nil && desk.inTab(.kind(.video)).allSatisfy { $0.entry.exists && $0.place == nil }, "all back in the folder")

        print("== NEW FILES ==")
        // The one moved away and back before counts as new too: take it in first.
        desk.refresh(); try? await Task.sleep(for: .seconds(1.2))
        let count = desk.items.count, new = folder.appendingPathComponent("nuovo-arrivo.pdf"), half = folder.appendingPathComponent("a-meta.crdownload")
        desk.go(.all); desk.look(at: copy); desk.decide(.keep); let on = desk.focus
        try? Data(repeating: 7, count: 2_000_000).write(to: new); try? Data(repeating: 7, count: 2_000).write(to: half)
        for _ in 0..<40 where desk.waiting == 0 { try? await Task.sleep(for: .milliseconds(100)) }
        check(desk.waiting == 1 && desk.items.count == count, "says 1 new, not the one still downloading, and touches nothing")
        try? fm.removeItem(at: half)
        desk.refresh()
        for _ in 0..<60 where desk.items.count == count { try? await Task.sleep(for: .milliseconds(100)) }
        check(desk.items.count == count + 1 && desk.arrived.count == 1 && desk.waiting == 0, "added when you ask")
        check(desk.choices[copy.id] == .keep && desk.focus == on, "choices and place are kept")

        print("== EMPTYING ==")
        let arrived = desk.items.first { $0.name == "nuovo-arrivo.pdf" }!
        desk.look(at: arrived); desk.decide(.trash)
        let gone = desk.bin[0].place!
        await desk.emptyBin(); check(fm.fileExists(atPath: gone.path) && desk.bin.count == 1, "never without the question")
        desk.ask(true); check(desk.asking, "asks"); desk.ask(false); check(fm.fileExists(atPath: gone.path), "no means no")
        desk.ask(true); await desk.emptyBin()
        check(!fm.fileExists(atPath: gone.path) && desk.bin.isEmpty && desk.freed == arrived.bytes && desk.gone == [arrived.id], "deleted, and says how much")

        print("== THE END ==")
        desk.go(.all); desk.selectAll(); desk.decideSelection(.keep)
        check(desk.finished && desk.focus == nil, "all kept: the end screen, no tab")
        desk.go(.all); check(!desk.finished && !desk.ended && desk.page.rows.count == desk.items.count, "Tutti can still be opened")
        desk.rethink(copy); desk.view(.swipe); check(desk.focus == copy.id, "one more to decide")
        desk.decide(.postpone); check(desk.ended, "postponed: end screen")
        desk.resume(); check(desk.focus == copy.id && desk.mode == .swipe, "and taken up again")

        print("== WHAT IT LEARNS ==")
        Patterns.shared.reset()
        for _ in 0..<6 { Patterns.shared.record(item("voce-prova-02.wav").entry, .trash) }
        check(Patterns.shared.choicesLearned == 6, "a choice counts once (\(Patterns.shared.choicesLearned))")
        desk.setLearning(true); check(desk.hint(item("voce-prova-02.wav"))?.family == .habit, "speaks from five choices up")
        desk.forgetLearned(); check(desk.hint(item("voce-prova-02.wav")) == nil && Patterns.shared.choicesLearned == 0, "and forgets")

        print("== INSIDE A FOLDER ==")
        func still() async { try? await Task.sleep(for: .seconds(0.9)) }
        func arrive(_ name: String) async { for _ in 0..<200 where desk.folder?.lastPathComponent != name || desk.stage == .weighing { try? await Task.sleep(for: .milliseconds(20)) } }
        let top = desk.folder!, dir = item("texture-pack-vol2"), files = Set(try! fm.contentsOfDirectory(atPath: dir.url.path)), kept = desk.choices
        let zip = item("texture-pack-vol2.zip"), weight = dir.bytes
        desk.view(.list); desk.go(.kind(.dir)); desk.zoom(dir); await arrive("texture-pack-vol2")
        check(desk.zoomed == nil && desk.folder?.path == dir.url.path && desk.parentName != nil, "goes in, and knows the way back")
        check(Set(desk.items.map(\.name)) == files && desk.items.allSatisfy { !desk.settled($0) }, "its files are there, to be decided (\(files.count))")
        let inner = item("grana.raw"), pic = item("ritratto-team-05.png")
        desk.look(at: inner); desk.decide(.trash); desk.look(at: pic); desk.decide(.keep)
        check(!inner.entry.exists && desk.bin.last?.id == inner.id && desk.choices[pic.id] == .keep, "bins and keeps in there")
        desk.leave(); check(desk.folder == top && desk.parentName == nil && desk.focus == dir.id && desk.tab == .kind(.dir), "back, on the same folder and tab")
        check(kept.allSatisfy { desk.choices[$0.key] == $0.value }, "choices outside are untouched")
        await still(); check(desk.item(dir.id)!.bytes < weight && desk.item(dir.id)!.entry.childCount == files.count - 1, "it weighs less now")
        check(desk.hint(zip) != nil && desk.hint(desk.item(zip.id)!) == nil, "the archive is no longer the same as the folder")
        desk.zoom(desk.item(dir.id)!); await still()
        check(desk.choices[pic.id] == .keep && desk.items.contains { $0.id == pic.id }, "inside again, it remembers")
        check(desk.items.contains { $0.id == inner.id && $0.place != nil }, "and the binned one keeps its row")
        desk.leave(); await still()
        desk.recover(desk.bin); await still()
        check(inner.entry.exists && desk.item(dir.id)!.bytes == weight && desk.waiting == 0, "recovered from outside: back inside, same weight as before")
        check(desk.hint(desk.item(zip.id)!) != nil, "and the archive is a suggestion again")
        let event = item("Materiali evento Milano")
        desk.zoom(event); await arrive(event.name); desk.zoom(item("foto")); await arrive("foto")
        check(desk.trail.count == 2 && desk.items.count == 4, "a folder inside a folder")
        try? fm.copyItem(at: top.appendingPathComponent("note.txt"), to: top.appendingPathComponent("arrivato-intanto.txt"))
        desk.open(top, remember: false); check(desk.folder == top && desk.trail.isEmpty && desk.focus == event.id, "from the menu, straight back to the start")
        let asked = Date(); while desk.waiting == 0, Date().timeIntervalSince(asked) < 5 { await still() }
        print("  announced after \(String(format: "%.1f", Date().timeIntervalSince(asked))) s")
        check(desk.waiting == 1 && !desk.items.contains { $0.name == "arrivato-intanto.txt" }, "what came in meanwhile is announced, not added (\(desk.waiting), \(desk.stage), \(desk.items.count))")
        try? fm.removeItem(at: top.appendingPathComponent("arrivato-intanto.txt"))
        desk.zoom(desk.item(dir.id)!); await still(); desk.selectAll(); desk.decideSelection(.keep)
        check(desk.finished, "all decided in there: end screen"); desk.leave(); await still()
        check(desk.choices[dir.id] == kept[dir.id], "which decides nothing about the folder itself")

        print("== LOOKING EVERYWHERE ==")
        await everywhere(folder)

        print("== EMPTY AND CLOSED ==")
        let spare = folder.deletingLastPathComponent().appendingPathComponent("vuota")
        try? fm.createDirectory(at: spare, withIntermediateDirectories: true)
        let empty = await open(spare); check(empty.stage == .empty, "empty folder")
        try? fm.setAttributes([.posixPermissions: 0], ofItemAtPath: spare.path)
        let locked = await open(spare); check(locked.stage == .locked, "closed folder")
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: spare.path); try? fm.removeItem(at: spare)

        try? fm.removeItem(at: memory)
        check(Set((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []) == before, "the folder is as it was")
        print(failures == 0 ? "ALL OK" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
    }

    @MainActor static func everywhere(_ folder: URL) async {
        let desk = await open(folder)
        func wait() async { try? await Task.sleep(for: .milliseconds(60)); while desk.seeking { try? await Task.sleep(for: .milliseconds(20)) } }
        func parked() async { try? await Task.sleep(for: .milliseconds(500)) }
        let count = desk.items.count, first = desk.items.first { $0.name == "ritratto-team-04.png" }!
        desk.search("ritratto 04")
        check(desk.page.rows.map(\.id) == [first.id], "in the folder, words in any order find one")
        desk.look(everywhere: true); await wait()
        let rows = desk.page.rows
        check(rows.count > 1 && rows.allSatisfy { $0.name.contains("ritratto-team-04") }, "everywhere finds the ones inside folders too (\(rows.count))")
        check(rows.contains { $0.id == first.id }, "a file already met is the same one")
        check(!desk.items.contains { $0.url.path == folder.path } && !desk.ended, "never the folder you are in")
        desk.look(at: first); desk.decide(.trash)
        check(!first.entry.exists && desk.bin.count == 1, "bins from the results")
        desk.look(everywhere: false)
        check(desk.items.count == count && desk.query == "ritratto 04" && desk.choices[first.id] == .trash, "back in the folder: binned there too, same words")
        await parked()
        check(desk.item(first.id)?.place != nil, "and the row knows where it went")
        desk.look(everywhere: true); await wait()
        desk.recover(desk.bin)
        check(first.entry.exists && desk.bin.isEmpty, "recovered while looking everywhere")
        desk.look(everywhere: false); await parked()
        check(desk.item(first.id).map { !desk.settled($0) && $0.place == nil } == true, "to be decided again in its folder")
        desk.look(everywhere: true); desk.search("a"); await wait()
        check(desk.items.isEmpty, "one letter is too little")
        desk.search("Materiali"); await wait()
        guard let dir = desk.items.first(where: { $0.kind == .dir && $0.name.hasPrefix("Materiali") }) else { return check(false, "finds folders") }
        check(dir.bytes > 0, "a folder found is weighed")
        desk.enter(dir)
        for _ in 0..<100 where desk.folder?.path != dir.url.path || desk.stage != .ready { try? await Task.sleep(for: .milliseconds(20)) }
        check(!desk.everywhere && desk.folder?.path == dir.url.path && desk.parentName != nil, "enters a folder found")
        desk.leave(); await parked()
        check(desk.items.count == count && !desk.everywhere, "and comes back to the first one, whole")
        desk.search("ritratto"); desk.look(everywhere: true); desk.search("team"); desk.leaveBin(); desk.search("miniatura"); await wait()
        check(!desk.items.isEmpty && desk.items.allSatisfy { $0.name.contains("miniatura") }, "typing fast, the last words win")
        desk.look(everywhere: false); await parked()
        desk.enter(desk.items.first { $0.id == dir.id }!)
        for _ in 0..<100 where desk.folder?.path != dir.url.path || desk.stage != .ready { try? await Task.sleep(for: .milliseconds(20)) }
        desk.search("miniatura"); desk.look(everywhere: true); await wait()
        check(desk.root?.path == folder.path && !desk.items.isEmpty, "from a folder inside, it still looks in the one chosen first")
        desk.search("Materiali"); await wait()
        check(!desk.items.contains { $0.id == dir.id }, "but never offers the folder you are in")
        let inner = desk.items.first
        desk.leave(); await parked()
        check(!desk.everywhere && desk.folder?.path == folder.path && desk.items.count == count, "and back from there \(inner == nil ? "" : "too")")
        let home = "/Users/x", yes = ["", "/Documents", "/Downloads", "/Library", "/.ssh"], no = ["/Lavoro", "/Documents/a.pdf", "/Desktop/Documents", "/foto.jpg"]
        check(yes.allSatisfy { Everywhere.needed(URL(fileURLWithPath: home + $0), home: home) }, "what the Mac needs is never binned")
        check(!no.contains { Everywhere.needed(URL(fileURLWithPath: home + $0), home: home) }, "everything else is yours")
    }
}
