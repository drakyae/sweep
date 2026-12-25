import SwiftUI
import WebKit
import UniformTypeIdentifiers

/// How a file is best shown. When the name does not help, what is inside decides.
enum Look: Sendable {
    /// `picture` is whatever the Mac can draw, `drawn` has no picture and gets ours.
    case picture, video, pdf, office, words(Words), book, letter, web, font, film, drawn

    private static let sheets: Set<String> = ["rtf", "rtfd", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pps", "key", "pages", "numbers", "odt", "epub", "ics", "vcf", "webarchive"]

    static func of(_ url: URL, _ kind: FileKind) -> Look {
        let ext = url.pathExtension.lowercased()
        switch kind {
        case .audio, .zip, .app, .dir: return .drawn
        case .foto: return .picture
        case .video: return ext == "webm" ? .film : .video
        case .doc, .altro: break
        }
        switch ext {
        case "pdf": return .pdf
        case "html", "htm", "xhtml": return .web
        case "otf", "ttf", "woff", "woff2": return .font
        case "md", "markdown", "mdx": return .words(.markdown)
        case "csv", "tsv": return .words(.table)
        case "xlsx", "xlsm": return .book
        case "docx", "docm", "doc", "rtf", "odt": return .letter
        case _ where sheets.contains(ext): return .office
        case "ai", "psd", "eps": return .picture
        default: return Words.isText(url) ? .words(["", "txt", "text", "me"].contains(ext) ? .plain : .code) : .picture
        }
    }

    /// Made by us in a page, not by the Mac.
    var isPage: Bool { switch self { case .words, .book, .letter, .web, .font, .film: true; default: false } }
    /// As tall as what is written on it.
    var isSheet: Bool { switch self { case .words, .book, .letter, .font: true; default: false } }
}

/// What a page may ask for: itself and the files next to it. Never the rest of the Mac.
struct Shelf: Sendable {
    let file: URL
    /// Written by us, or nil when the file is itself a page.
    let body: String?
    let runs: Bool
    /// A page that came from the internet does not go back to it: it could tell what it finds here.
    let online: Bool

    init(_ file: URL, _ look: Look, small: Bool = false, still: Bool = false, cover: Data? = nil) {
        self.file = file
        switch look {
        case .words(let words): body = words.page(file, narrow: small)
        // Locked with a password, or damaged: nothing to read.
        case .book: body = Words.book(file, narrow: small)
        case .letter: body = Letter.page(file, narrow: small)
        case .font: body = Words.specimen(file, narrow: small)
        case .film: body = Words.film(file, cover: cover)
        default: body = nil
        }
        if case .web = look { runs = true } else { runs = false }
        // In doubt it stays offline: only a clear "no such mark" counts.
        online = runs && !still && getxattr(file.path, "com.apple.quarantine", nil, 0, 0, 0) < 0 && errno == ENOATTR
    }

    static func path(_ url: URL) -> String { "/" + (url.lastPathComponent.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "") }

    /// "index.html" is the home of its site, so it answers to "/".
    var entry: String { runs && !file.lastPathComponent.lowercased().hasPrefix("index.") ? Self.path(file) : "/" }

    func find(_ path: String) -> URL? {
        let parts = path.split(separator: "/").map(String.init)
        guard !parts.contains(where: { $0.hasPrefix(".") }) else { return nil }
        var base = file.deletingLastPathComponent().resolvingSymlinksInPath()
        // A page of a site asks for files from the top of the site, which may be a few folders up.
        for _ in 0..<(online ? 4 : 1) {
            var wanted = parts.reduce(base) { $0.appendingPathComponent($1) }.resolvingSymlinksInPath()
            var folder: ObjCBool = false
            if wanted.path.hasPrefix(base.path + "/"), FileManager.default.fileExists(atPath: wanted.path, isDirectory: &folder) {
                if folder.boolValue { wanted.appendPathComponent("index.html") }
                if FileManager.default.isReadableFile(atPath: wanted.path) { return wanted }
            }
            base.deleteLastPathComponent()
            guard base.path.hasPrefix(NSHomeDirectory() + "/"), base.pathComponents.count > URL(fileURLWithPath: NSHomeDirectory()).pathComponents.count + 1 else { return nil }
        }
        return nil
    }

    /// Either it reads what is around it, or it reaches the internet. Never both, so nothing it reads can leave.
    var policy: String {
        if online { return "connect-src https: data: blob:; frame-src https: data: blob:; object-src 'none'; form-action 'none'" }
        return "default-src sweep: data: blob: 'unsafe-inline' 'unsafe-eval'; form-action 'none'" + (runs ? "" : "; script-src 'none'; frame-src 'none'")
    }
}

/// Hands files to the pages, under an address that only exists in here.
@MainActor
final class Shelves: NSObject, WKURLSchemeHandler {
    static let shared = Shelves()
    private var all: [String: Shelf] = [:]
    private var open: Set<ObjectIdentifier> = []

    func put(_ shelf: Shelf) -> (id: String, url: URL) {
        let id = UUID().uuidString.lowercased()
        all[id] = shelf
        return (id, URL(string: "sweep://\(id)\(shelf.entry)")!)
    }
    func drop(_ id: String?) { if let id { all[id] = nil } }

    func webView(_ view: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let shelf = url.host.flatMap({ all[$0] }) else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
        let key = ObjectIdentifier(task), range = task.request.value(forHTTPHeaderField: "Range")
        open.insert(key)
        Task {
            let (response, data) = await Task.detached(priority: .userInitiated) { Self.answer(url, shelf, range) }.value
            guard open.remove(key) != nil else { return }
            task.didReceive(response); task.didReceive(data); task.didFinish()
        }
    }
    func webView(_ view: WKWebView, stop task: WKURLSchemeTask) { open.remove(ObjectIdentifier(task)) }

    nonisolated private static func answer(_ url: URL, _ shelf: Shelf, _ range: String?) -> (HTTPURLResponse, Data) {
        var head = ["Cache-Control": "no-store"], code = 200, data = Data()
        head["Content-Security-Policy"] = shelf.policy
        let path = url.path.isEmpty ? "/" : url.path, home = url.path(percentEncoded: true) == shelf.entry || path == "/" && shelf.entry == "/"
        if home, let body = shelf.body {
            data = Data(body.utf8); head["Content-Type"] = "text/html; charset=utf-8"
        } else if let file = home ? shelf.file : shelf.find(path), let all = try? Data(contentsOf: file, options: .mappedIfSafe) {
            data = all
            head["Content-Type"] = kind(file)
            // Sounds and videos ask for a piece at a time.
            head["Accept-Ranges"] = "bytes"
            if let range, range.hasPrefix("bytes="), !all.isEmpty {
                let ends = range.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
                let from = min(max(0, ends.first.flatMap { $0 } ?? 0), all.count - 1)
                let to = min(max(from, ends.count > 1 ? ends[1] ?? all.count - 1 : all.count - 1), all.count - 1, from + 8_000_000)
                data = all.subdata(in: from..<to + 1); code = 206
                head["Content-Range"] = "bytes \(from)-\(to)/\(all.count)"
            }
        } else { code = 404 }
        head["Content-Length"] = "\(data.count)"
        return (HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1", headerFields: head)!, data)
    }

    nonisolated private static func kind(_ file: URL) -> String {
        switch file.pathExtension.lowercased() {
        case "html", "htm": "text/html; charset=utf-8"
        case "js", "mjs": "text/javascript; charset=utf-8"
        case "css": "text/css; charset=utf-8"
        case "json", "map": "application/json"
        case "svg": "image/svg+xml"
        case "woff2": "font/woff2"
        case "woff": "font/woff"
        case "webm": "video/webm"
        case let ext: UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
        }
    }
}

/// A page with no memory: it keeps nothing, opens nothing and goes nowhere.
@MainActor
final class PageView: WKWebView, WKNavigationDelegate {
    private var shelf: String?
    private var done: ((Bool) -> Void)?

    init(size: CGSize, runs: Bool) {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        setup.defaultWebpagePreferences.allowsContentJavaScript = runs
        setup.preferences.javaScriptCanOpenWindowsAutomatically = false
        // A site never starts to play by itself. Our own page has nothing that does, and must show the first frame.
        setup.mediaTypesRequiringUserActionForPlayback = runs ? .all : []
        setup.setURLSchemeHandler(Shelves.shared, forURLScheme: "sweep")
        super.init(frame: CGRect(origin: .zero, size: size), configuration: setup)
        navigationDelegate = self
    }
    required init?(coder: NSCoder) { nil }

    /// True when it is there. A page that never ends loading is shown as it is.
    func show(_ next: Shelf) async -> Bool {
        close()
        let (id, url) = Shelves.shared.put(next)
        shelf = id
        return await withCheckedContinuation { go in
            var asked = true
            done = { ok in if asked { asked = false; go.resume(returning: ok) } }
            load(URLRequest(url: url))
            let mine = id
            Task { @MainActor in try? await Task.sleep(for: .seconds(5)); if self.shelf == mine { self.finish(true) } }
        }
    }

    /// Some pages only live inside their own site and stay white here.
    func isBlank() async -> Bool {
        let look = "!!document.body && (document.body.innerText.trim().length > 0 || !!document.querySelector('img,canvas,svg,video,iframe,input,button'))"
        return (try? await evaluateJavaScript(look) as? Bool) == false
    }

    func appear() { NSAnimationContext.runAnimationGroup { $0.duration = 0.2; animator().alphaValue = 1 } }

    func close() {
        finish(false)
        stopLoading()
        Shelves.shared.drop(shelf)
        shelf = nil
    }

    private func finish(_ ok: Bool) { let tell = done; done = nil; tell?(ok) }
    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { finish(true) }
    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(false) }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(false) }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { finish(false) }
    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let main = action.targetFrame?.isMainFrame ?? true
        decisionHandler(["sweep", "about", "blob", "data"].contains(action.request.url?.scheme) || !main && shelf.flatMap(Shelves.shared.peek)?.online == true ? .allow : .cancel)
    }
}

extension Shelves { func peek(_ id: String) -> Shelf? { all[id] } }

/// Takes the pictures of the pages for the lists, one at a time.
@MainActor
final class Printer {
    static let shared = Printer()
    private var paper: PageView?
    private var busy = false
    private var line: [CheckedContinuation<Void, Never>] = []

    func picture(_ url: URL, _ look: Look, side: CGFloat) async -> NSImage? {
        // The file you are on goes before the small ones of the list.
        if busy { await withCheckedContinuation { if side > 128 { line.insert($0, at: 0) } else { line.append($0) } } } else { busy = true }
        defer { if line.isEmpty { busy = false } else { line.removeFirst().resume() } }
        guard !Task.isCancelled else { return nil }
        return await take(url, look, side)
    }

    private func take(_ url: URL, _ look: Look, _ side: CGFloat) async -> NSImage? {
        let small = side <= 128, big = side > 1000, font = if case .font = look { true } else { false }
        let web = if case .web = look { true } else { false }, film = if case .film = look { true } else { false }
        let size = web ? CGSize(width: 1180, height: 780) : film ? CGSize(width: 960, height: 540)
            : small ? CGSize(width: 300, height: 314) : big || font ? CGSize(width: Paperwork.width, height: big ? 1040 : 700)
            // Beside the list a page is small: fewer words, but you can read them.
            : CGSize(width: 480, height: 460)
        // A picture in a list is made without asking you: there a page never reaches the internet.
        let shelf = await Task.detached { Shelf(url, look, small: small || !big && !font, still: true) }.value
        guard shelf.runs || shelf.body != nil else { return nil }
        let view: PageView
        if shelf.runs { view = PageView(size: size, runs: true) } else { view = paper ?? PageView(size: size, runs: false); paper = view }
        view.frame.size = size
        // Videos only load in a window. This one is never shown.
        let window = film ? NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: .borderless, backing: .buffered, defer: false) : nil
        window?.isReleasedWhenClosed = false
        window?.contentView = view
        window?.orderBack(nil)
        defer { window?.contentView = nil; window?.close() }
        guard await view.show(shelf) else { view.close(); return nil }
        defer { view.close() }
        if film { return await still(view) }
        if shelf.runs {
            try? await Task.sleep(for: .seconds(0.9))
            if await view.isBlank() { return await take(url, .words(.code), side) }
        }
        let shot = WKSnapshotConfiguration()
        shot.rect = CGRect(origin: .zero, size: size)
        if big, !web, let tall = try? await view.evaluateJavaScript("document.body.getBoundingClientRect().height") as? Double {
            shot.rect.size.height = min(size.height, max(300, tall.rounded(.up)))
        }
        return try? await view.takeSnapshot(configuration: shot)
    }

    /// One second in: the first frame is often black.
    private func still(_ view: PageView) async -> NSImage? {
        let script = """
            const v = document.querySelector('video');
            await new Promise((ok, no) => { if (v.readyState > 0) ok(); else { v.onloadedmetadata = ok; v.onerror = no; setTimeout(no, 3000) } });
            await new Promise((ok, no) => { v.onseeked = ok; setTimeout(no, 3000); v.currentTime = Math.min(1, (v.duration || 2) / 2) });
            const c = document.createElement('canvas'); c.width = v.videoWidth; c.height = v.videoHeight;
            c.getContext('2d').drawImage(v, 0, 0); return c.toDataURL('image/jpeg', .9)
            """
        guard let text = try? await view.callAsyncJavaScript(script, contentWorld: .defaultClient) as? String,
              let comma = text.firstIndex(of: ","), let data = Data(base64Encoded: String(text[text.index(after: comma)...])) else { return nil }
        return NSImage(data: data)
    }
}

/// The page seen big, over its own picture until it is ready.
struct Paperwork: NSViewRepresentable {
    static let width = 820.0
    let url: URL
    let look: Look

    func makeNSView(context: Context) -> PageView {
        let runs = if case .web = look { true } else { false }
        let view = PageView(size: CGSize(width: Self.width, height: 700), runs: runs)
        view.alphaValue = 0
        let (url, look) = (url, look)
        // Until it plays a video is black: its picture stays in front.
        var cover: Data?
        if case .film = look, let tiff = Thumbs.shared.ready(url, 1400)?.tiffRepresentation {
            cover = NSBitmapImageRep(data: tiff)?.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
        }
        Task { [weak view, cover] in
            let shelf = await Task.detached { Shelf(url, look, cover: cover) }.value
            guard let view, view.window != nil || !Task.isCancelled else { return }
            var there = await view.show(shelf)
            if runs {
                try? await Task.sleep(for: .seconds(0.5))
                if await view.isBlank() { there = await view.show(await Task.detached { Shelf(url, .words(.code)) }.value) }
            }
            guard there else { return }
            view.appear()
        }
        return view
    }
    func updateNSView(_ view: PageView, context: Context) {}
    static func dismantleNSView(_ view: PageView, coordinator: ()) { view.close() }
}
