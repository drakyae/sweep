import SwiftUI

/// Draws the page to PNG files, in a real window kept off screen. What it bins for the pictures is put back.
@main
struct RenderPreviews {
    @MainActor static func main() async {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let out = URL(fileURLWithPath: CommandLine.arguments[1]), folder = URL(fileURLWithPath: CommandLine.arguments[2])
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        let desk = Desk(store: BinFile(url: out.appendingPathComponent("bin.json")))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1180, height: 780),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        let host = NSHostingView(rootView: Page(desk: desk))
        window.contentView = host

        func shoot(_ name: String, _ size: CGSize = CGSize(width: 1180, height: 780), wait: Double = 1.2) async {
            window.setContentSize(size)
            window.layoutIfNeeded()
            try? await Task.sleep(for: .seconds(wait))
            let frame = window.contentView!.superview!
            guard let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { return print("no \(name)") }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name + ".png"))
        }

        /// The screens inside a folder, on their own: `dentro` as third argument.
        func inside() async {
            guard let event = desk.items.first(where: { $0.kind == .dir && $0.mix.count > 2 }) else { return }
            desk.look(at: event); desk.zoom(event); try? await Task.sleep(for: .seconds(0.8)); await shoot("20-dentro")
            await shoot("21-dentro-piccola", CGSize(width: 920, height: 620))
            desk.view(.swipe); await shoot("22-dentro-swipe"); desk.view(.list)
            desk.selectAll(); desk.decideSelection(.keep); await shoot("23-dentro-fine"); desk.leave(); await shoot("24-tornata")
        }
        if CommandLine.arguments.last == "dentro" {
            desk.open(folder, remember: false)
            while desk.stage == .weighing { try? await Task.sleep(for: .milliseconds(30)) }
            await inside(); print("ok \(out.path)"); exit(0)
        }

        await shoot("1-benvenuto")
        desk.open(folder, remember: false)
        while desk.stage == .weighing { try? await Task.sleep(for: .milliseconds(30)) }
        await shoot("2-elenco", wait: 2.5)
        if let folder = desk.items.first(where: { $0.kind == .dir }) { desk.look(at: folder) }
        await shoot("3-cartella")
        desk.go(.tips)
        await shoot("4-suggerimenti")
        desk.go(.kind(.video)); desk.order(.age); desk.selectAll()
        await shoot("5-selezione")
        desk.clearSelection(); desk.order(Desk.Sort.weight); desk.go(.all)
        await shoot("6-piccola", CGSize(width: 920, height: 620))
        await shoot("7-grande", CGSize(width: 1600, height: 1040))

        desk.show(.settings); await shoot("8-impostazioni")
        desk.show(.place); await shoot("9-cartelle")
        desk.show(nil); desk.view(.swipe); await shoot("10-swipe", wait: 2)
        if let folder = desk.items.first(where: { $0.kind == .dir }) { desk.look(at: folder) }
        await shoot("11-swipe-cartella", CGSize(width: 920, height: 620))
        desk.view(.list)
        if let copy = desk.items.first(where: { desk.hint($0)?.family == .copy }) { desk.look(at: copy); await shoot("12-colonna"); desk.compare(copy) }
        await shoot("13-confronta"); desk.compare(nil)
        if let zip = desk.items.first(where: { desk.hint($0)?.family == .extracted }) { desk.look(at: zip); desk.compare(zip); await shoot("14-confronta-archivio"); desk.compare(nil) }
        desk.go(.kind(.video)); desk.selectAll(); desk.decideSelection(.trash); await shoot("15-fine-tipo")
        desk.show(.bin); await shoot("16-tendina-cestino")
        desk.enterBin(); await shoot("17-cestino")
        desk.leaveBin(); desk.go(.all); desk.selectAll(); desk.decideSelection(.keep); await shoot("18-fine")
        desk.ask(true); await shoot("19-svuotare"); desk.ask(false)
        let sent = desk.bin.count
        desk.recover(desk.bin); print("binned \(sent), left \(desk.bin.count)")
        print("ok \(out.path)")
        exit(0)
    }
}
