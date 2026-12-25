import AppKit

/// Turns a Word document into a page like the others: titles, lists, tables and pictures stay, the printed page does not.
struct Letter {
    private let parts: [String: Data]
    private var links: [String: String] = [:]
    private var looks: [String: (level: Int, bold: Bool)] = [:]
    /// For every list and depth: numbered or not.
    private var numbered: [String: Bool] = [:]
    private let small: Bool

    static func page(_ url: URL, narrow: Bool) -> String? {
        let body = switch url.pathExtension.lowercased() {
        case "docx", "docm": Letter(url, small: narrow)?.body()
        default: rich(url, narrow: narrow)
        }
        return body.map { Words.wrap("prose" + (narrow ? " small" : ""), $0) }
    }

    /// The older formats macOS already knows how to read.
    private static func rich(_ url: URL, narrow: Bool) -> String? {
        guard var text = try? NSAttributedString(url: url, options: [:], documentAttributes: nil), text.length > 0 else { return nil }
        if narrow, text.length > 3000 { text = text.attributedSubstring(from: NSRange(location: 0, length: 3000)) }
        guard let data = try? text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.html]),
              let html = String(data: data, encoding: .utf8), let start = html.range(of: "<body>"), let end = html.range(of: "</body>", options: .backwards) else { return nil }
        let style = html.range(of: "<style type=\"text/css\">").flatMap { from in html.range(of: "</style>").map { String(html[from.upperBound..<$0.lowerBound]) } } ?? ""
        // Every line comes with its own font and height: only the size is worth keeping.
        let plain = style.replacingOccurrences(of: #"font: ([^;]*?)([\d.]+px)[^;}]*"#, with: "font: $1$2 -apple-system; line-height: 1.5", options: .regularExpression)
            .replacingOccurrences(of: #"; min-height: [\d.]+px"#, with: "", options: .regularExpression)
        // They are written for the size of a printed page.
        return "<style>\(plain)</style><div style=\"zoom:1.34\">\(html[start.upperBound..<end.lowerBound])</div>"
    }

    private init?(_ url: URL, small: Bool) {
        self.small = small
        parts = Archive.open(url, most: 12_000_000) {
            ["word/document.xml", "word/styles.xml", "word/numbering.xml", "word/_rels/document.xml.rels"].contains($0) || $0.hasPrefix("word/media/")
        }
        guard parts["word/document.xml"] != nil else { return nil }
        for node in tree("word/_rels/document.xml.rels")?.kids ?? [] { if let id = node["Id"], let to = node["Target"] { links[id] = to } }
        for style in tree("word/styles.xml")?.kids("style") ?? [] {
            guard let id = style["styleId"] else { continue }
            let name = (style.kid("name")?["val"] ?? id).lowercased()
            let level = name == "title" ? 1 : name.hasPrefix("heading ") ? Int(name.dropFirst(8)) ?? 0 : (style.kid("pPr")?.kid("outlineLvl")?["val"]).flatMap { Int($0) }.map { $0 + 1 } ?? 0
            looks[id] = (level > 6 ? 0 : level, style["type"] == "character" && style.kid("rPr").map { Self.on($0, "b") } ?? false)
        }
        if let list = tree("word/numbering.xml") {
            var kinds: [String: [String: Bool]] = [:]
            for one in list.kids("abstractNum") {
                kinds[one["abstractNumId"] ?? ""] = Dictionary(one.kids("lvl").map { ($0["ilvl"] ?? "0", !["bullet", "none"].contains($0.kid("numFmt")?["val"] ?? "bullet")) }, uniquingKeysWith: { a, _ in a })
            }
            for one in list.kids("num") {
                for (level, yes) in kinds[one.kid("abstractNumId")?["val"] ?? ""] ?? [:] { numbered["\(one["numId"] ?? "") \(level)"] = yes }
            }
        }
    }

    private func tree(_ name: String) -> XMLElement? {
        parts[name].flatMap { try? XMLDocument(data: $0, options: [.nodeLoadExternalEntitiesNever, .nodePreserveWhitespace]) }?.rootElement()
    }
    private static func on(_ node: XMLElement, _ name: String) -> Bool { node.kid(name).map { !["0", "false", "none"].contains($0["val"] ?? "1") } ?? false }

    private func body() -> String? { tree("word/document.xml")?.kid("body").map { blocks($0.kids) } }

    private func blocks(_ nodes: [XMLElement]) -> String {
        var out = "", open: [Bool] = [], done = 0
        func close(_ to: Int) { while open.count > to { out += open.removeLast() ? "</ol>" : "</ul>" } }
        for node in nodes {
            // For the small pictures the beginning is enough.
            if small, done > 40 { break }
            done += 1
            switch node.localName {
            case "p":
                let look = node.kid("pPr"), style = looks[look?.kid("pStyle")?["val"] ?? ""]
                let text = runs(node.kids)
                let list = look?.kid("numPr"), id = list?.kid("numId")?["val"]
                if let id, id != "0", (style?.level ?? 0) == 0 {
                    let depth = min(5, Int(list?.kid("ilvl")?["val"] ?? "0") ?? 0), number = numbered["\(id) \(depth)"] ?? false
                    close(depth + 1)
                    if open.count == depth + 1, open[depth] != number { close(depth) }
                    while open.count <= depth { open.append(number); out += number ? "<ol>" : "<ul>" }
                    out += "<li>\(text)</li>"
                    continue
                }
                close(0)
                if text.isEmpty { continue }
                let side = ["center": "center", "right": "right", "end": "right"][look?.kid("jc")?["val"] ?? ""].map { " style=\"text-align:\($0)\"" } ?? ""
                let tag = (style?.level ?? 0) > 0 ? "h\(style!.level)" : "p"
                out += "<\(tag)\(side)>\(text)</\(tag)>"
            case "tbl":
                close(0)
                out += "<table>" + node.kids("tr").prefix(small ? 12 : 1000).map { row in
                    "<tr>" + row.kids("tc").map { cell in
                        let wide = cell.kid("tcPr")?.kid("gridSpan")?["val"].flatMap { Int($0) } ?? 1
                        return "<td\(wide > 1 ? " colspan=\(wide)" : "")>\(blocks(cell.kids))</td>"
                    }.joined() + "</tr>"
                }.joined() + "</table>"
            case "sdt": close(0); out += blocks(node.kid("sdtContent")?.kids ?? [])
            default: break
            }
        }
        close(0)
        return out
    }

    private func runs(_ nodes: [XMLElement]) -> String {
        nodes.map { node in
            switch node.localName {
            case "r":
                var text = runs(node.kids)
                guard !text.isEmpty, let look = node.kid("rPr") else { return text }
                if Self.on(look, "vanish") { return "" }
                if Self.on(look, "b") || looks[look.kid("rStyle")?["val"] ?? ""]?.bold == true { text = "<strong>\(text)</strong>" }
                if Self.on(look, "i") { text = "<em>\(text)</em>" }
                if Self.on(look, "u") { text = "<u>\(text)</u>" }
                if Self.on(look, "strike") { text = "<del>\(text)</del>" }
                return text
            case "t": return Words.escape(node.stringValue ?? "")
            case "tab": return " &emsp;"
            case "br", "cr": return node["type"] == "page" ? "" : "<br>"
            case "noBreakHyphen": return "-"
            case "hyperlink": return "<a href=\"\(Words.escape(links[node["id"] ?? ""] ?? "#"))\">\(runs(node.kids))</a>"
            case "ins", "smartTag", "fldSimple", "sdtContent": return runs(node.kids)
            case "sdt": return runs(node.kid("sdtContent")?.kids ?? [])
            // The same drawing is written twice, the second time for old versions of Word.
            case "AlternateContent": return runs(node.kid("Choice")?.kids ?? [])
            case "drawing", "pict": return drawing(node)
            default: return ""
            }
        }.joined()
    }

    private func drawing(_ node: XMLElement) -> String {
        var out = ""
        func look(_ node: XMLElement) {
            if node.localName == "txbxContent" { out += "<span class=box>\(blocks(node.kids).replacingOccurrences(of: "<p", with: "<span class=line").replacingOccurrences(of: "</p>", with: "</span>"))</span>"; return }
            if ["blip", "imagedata"].contains(node.localName), let to = links[node["embed"] ?? node["id"] ?? ""], let data = parts["word/" + to],
               let kind = ["png": "png", "jpg": "jpeg", "jpeg": "jpeg", "gif": "gif", "webp": "webp"][(to as NSString).pathExtension.lowercased()] {
                out += "<img src=\"data:image/\(kind);base64,\(data.base64EncodedString())\">"
            }
            node.kids.forEach(look)
        }
        look(node)
        return out
    }
}

private extension XMLElement {
    var kids: [XMLElement] { (children ?? []).compactMap { $0 as? XMLElement } }
    func kids(_ name: String) -> [XMLElement] { kids.filter { $0.localName == name } }
    func kid(_ name: String) -> XMLElement? { kids.first { $0.localName == name } }
    subscript(_ name: String) -> String? { attributes?.first { $0.localName == name }?.stringValue }
}
