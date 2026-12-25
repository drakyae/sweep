import Foundation

/// Turns a text file into a page that is nice to read. Nothing in it can run.
enum Words: Sendable {
    case plain, code, markdown, table

    /// Enough to understand what a file is. Beyond this it would only be slow.
    static let most = 300_000

    static func read(_ url: URL, most: Int = Words.most) -> (text: String, cut: Bool)? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let data = try? file.read(upToCount: most + 1) else { return nil }
        let cut = data.count > most, body = cut ? data.prefix(most) : data
        if body.starts(with: [0xff, 0xfe]) || body.starts(with: [0xfe, 0xff]) { return String(data: body, encoding: .utf16).map { ($0, cut) } }
        if let text = String(data: body, encoding: .utf8) { return (text, cut) }
        // Cut in the middle of a letter, or an old file from Windows.
        if cut, let text = String(data: body.dropLast(3), encoding: .utf8) { return (text, cut) }
        return String(data: body, encoding: .windowsCP1252).map { ($0, cut) } ?? (String(decoding: body, as: UTF8.self), cut)
    }

    /// Letters or something else? The name does not always tell.
    static func isText(_ url: URL) -> Bool {
        guard let file = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? file.close() }
        guard let head = try? file.read(upToCount: 4096), !head.isEmpty else { return false }
        if head.starts(with: [0xff, 0xfe]) || head.starts(with: [0xfe, 0xff]) { return true }
        guard !head.contains(0) else { return false }
        return (0...3).contains { String(data: head.dropLast($0), encoding: .utf8) != nil }
            || head.allSatisfy { $0 >= 32 || $0 == 9 || $0 == 10 || $0 == 13 } && head.filter { $0 >= 128 }.count * 10 < head.count
    }

    // MARK: The page

    /// `narrow` for the small pictures in the lists.
    func page(_ url: URL, narrow: Bool = false) -> String {
        guard let (text, cut) = Self.read(url, most: narrow ? 12_000 : Self.most) else { return Self.wrap("", "") }
        let clean = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let ext = url.pathExtension.lowercased(), end = cut && !narrow ? "<p class=end>Qui c'è solo l'inizio, il file è molto lungo.</p>" : ""
        let small = narrow ? " small" : ""
        switch self {
        case .markdown: return Self.wrap("prose" + small, Markdown.html(clean) + end)
        case .table: return Self.wrap("sheet" + small, Self.table(clean, tab: ext == "tsv") + end)
        case .code: return Self.wrap("code" + small, Self.code(clean, ext) + end)
        case .plain:
            // Columns made with spaces only hold with letters all of the same width.
            let columns = clean.range(of: #"\S {3,}\S|\t\S.*\t|[─│┌└├═║]"#, options: .regularExpression) != nil
            // A short first line on its own is a title.
            let first = clean.prefix { $0 != "\n" }, titled = !columns && (3...70).contains(first.count) && clean.dropFirst(first.count).hasPrefix("\n\n")
            let body = titled ? "<b>\(Self.escape(String(first)))</b>\(Self.escape(String(clean.dropFirst(first.count + 1))))" : Self.escape(clean)
            return Self.wrap((columns ? "plain mono" : "plain") + small, "<div>\(body)</div>" + end)
        }
    }

    /// Every sheet of a workbook, one under the other. Nil when it cannot be read: macOS shows it then.
    static func book(_ url: URL, narrow: Bool) -> String? {
        let sheets = Book.read(url, rows: narrow ? 14 : 400)
        guard !sheets.isEmpty else { return nil }
        let names = sheets.count > 1
        let body = sheets.prefix(narrow ? 1 : 30).map { sheet in
            (names ? "<h3>\(escape(sheet.name))</h3>" : "") + table(sheet.rows)
                + (sheet.cut && !narrow ? "<p class=end>Qui c'è solo l'inizio, il file è molto lungo.</p>" : "")
        }.joined()
        return wrap("sheet" + (narrow ? " small" : ""), body)
    }

    /// A few lines set in the font itself.
    static func specimen(_ url: URL, narrow: Bool) -> String {
        let face = "<style>@font-face{font-family:F;src:url('\(Shelf.path(url))')}</style>"
        if narrow { return wrap("font small", face + "<b>Aa</b>") }
        return wrap("font", face + """
            <b>Aa</b><h1>Ma la volpe, col suo balzo, ha raggiunto il quieto Fido</h1>
            <p>ABCDEFGHIJKLMNOPQRSTUVWXYZ<br>abcdefghijklmnopqrstuvwxyz<br>0123456789 àèéìòù &amp; ? ! @ € % ( ) « »</p>
            """)
    }

    static func film(_ url: URL, cover: Data? = nil) -> String {
        "<!doctype html><style>html,body{margin:0;height:100%;background:#000}video{width:100%;height:100%;object-fit:contain}</style><video controls preload=auto \(cover.map { "poster='data:image/jpeg;base64,\($0.base64EncodedString())' " } ?? "")src='\(Shelf.path(url))'></video>"
    }

    static func wrap(_ look: String, _ body: String) -> String {
        """
        <!doctype html><html lang=it><meta charset=utf-8><style>
        *{box-sizing:border-box}html{background:#fff;color:#17181a;-webkit-font-smoothing:antialiased;color-scheme:light}
        body{margin:0;padding:60px 76px 68px;font:16.5px/1.68 -apple-system,system-ui;overflow-wrap:anywhere}
        body.small{padding:26px 26px;zoom:1}.end{margin-top:36px;font:14px/1.5 -apple-system;color:#6b6d71}
        .plain div{white-space:pre-wrap;tab-size:4}.plain b{display:block;font-size:24px;line-height:1.3;font-weight:600;letter-spacing:-.018em}.mono div{font:14px/1.7 ui-monospace,Menlo}
        body.code{padding:36px 40px 44px 0;font:13.5px/1.72 ui-monospace,Menlo;counter-reset:n}
        .code .l{display:flex;counter-increment:n}.code .l:before{content:counter(n);flex:0 0 74px;padding-right:22px;text-align:right;color:#b4b5b1}
        .code .l span{white-space:pre-wrap;min-height:1.72em;tab-size:4}
        body.code.small{padding:20px 14px;font-size:15px}.code.small .l:before{display:none}
        .c{color:#8a8c88}.s{color:#12715a}.n{color:#b04a12}.k{color:#3350c4}.t{color:#8a3d9c}
        .prose>:first-child{margin-top:0}h1,h2,h3,h4,h5,h6{line-height:1.25;font-weight:600;letter-spacing:-.018em;margin:1.7em 0 .55em}
        h1{font-size:34px;letter-spacing:-.03em;margin-top:1.2em}h2{font-size:25px}h3{font-size:20px}h4,h5,h6{font-size:17px}
        p,ul,ol,blockquote,pre,table{margin:0 0 1.05em}ul,ol{padding-left:1.45em}li{margin:.28em 0}li>ul,li>ol{margin:.28em 0}li::marker{color:#9a9c98}
        a{color:#2454c9;text-decoration-color:#b9c8f2;text-underline-offset:3px}strong{font-weight:600}
        blockquote{padding:14px 20px;background:#f4f4f2;border-radius:14px;color:#46484c}blockquote>:last-child{margin:0}
        code{font:.86em ui-monospace,Menlo;background:#f1f1ee;border-radius:6px;padding:.16em .4em}
        pre{background:#f6f6f4;border-radius:14px;padding:18px 20px;font:13.5px/1.65 ui-monospace,Menlo;white-space:pre-wrap}pre code{all:unset}
        hr{border:0;height:0;margin:2.2em 0}img{max-width:100%;border-radius:12px}li.box{list-style:none;margin-left:-1.45em}
        li.box>ul,li.box>ol{margin-left:1.45em}li.box:before{content:'';display:inline-block;width:15px;height:15px;border-radius:5px;background:#e3e3df;margin-right:.55em;vertical-align:-2px}li.box.on:before{background:#17181a}
        .prose td{background:#f8f8f6;padding:10px 14px}.prose tr:nth-child(odd) td{background:#f1f1ee}td>:last-child{margin-bottom:0}.box,.line{display:block}.line{margin-bottom:.5em}
        body.sheet{padding:36px 36px 44px;font-size:14.5px;line-height:1.45}.sheet.small{padding:14px}
        table{border-collapse:separate;border-spacing:0;max-width:100%}th,td{text-align:left;vertical-align:top;padding:9px 14px}th{font-weight:600;background:#ecece9}
        tr:nth-child(odd) td{background:#f8f8f6}th:first-child{border-radius:10px 0 0 10px}th:last-child{border-radius:0 10px 10px 0}
        td:first-child{border-radius:8px 0 0 8px}td:last-child{border-radius:0 8px 8px 0}.sheet table{min-width:100%}.sheet h3{font-size:18px;margin:34px 14px 12px}.sheet h3:first-child{margin-top:4px}.r{text-align:right}.sheet td{white-space:pre-line}.sheet td{font-variant-numeric:tabular-nums}th,td{overflow-wrap:break-word}.small th,.small td{white-space:nowrap}
        body.font{font-family:F;padding:56px 64px;line-height:1.3}.font b{font-weight:400;font-size:200px;line-height:1.05;display:block}
        .font h1{font-weight:400;font-size:44px;letter-spacing:0;line-height:1.2;margin:.5em 0 .7em}.font p{font-size:25px;line-height:1.55;margin:0}
        body.font.small{padding:0;height:100vh;display:grid;place-items:center}.font.small b{font-size:150px}
        </style><body class="\(look)">\(body)
        """
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: Code

    private static let marks: Set<String> = ["html", "htm", "xml", "svg", "plist", "vue", "astro", "svelte", "xhtml"]
    private static let hash: Set<String> = ["py", "sh", "zsh", "bash", "yaml", "yml", "toml", "ini", "conf", "rb", "r", "env", "makefile", "properties"]
    private static let dash: Set<String> = ["sql", "lua"]
    private static let none: Set<String> = ["json", "jsonl", "log", "srt", "vtt", "ass", "cube", "txt", "csv"]
    private static let words = "import|export|from|default|return|if|else|elif|for|while|do|in|of|function|def|class|struct|enum|let|var|const|func|new|async|await|try|catch|except|finally|throw|public|private|static|true|false|null|nil|None|True|False|self|this|type|interface|extends|switch|case|break|continue|local|end|then|and|or|not|with|as|SELECT|FROM|WHERE|INSERT|INTO|VALUES|CREATE|TABLE|UPDATE|DELETE|JOIN|ON|ORDER|BY|GROUP|LIMIT"

    /// Comments, strings, numbers and a few words. Enough to find your way, whatever the language.
    static func paint(_ text: String, _ ext: String) -> [String] {
        let comment = marks.contains(ext) ? #"<!--[\s\S]*?(?:-->|$)"# : hash.contains(ext) ? #"(?<![^\s])#[^\n]*"#
            : dash.contains(ext) ? #"--[^\n]*|/\*[\s\S]*?\*/"# : none.contains(ext) ? "(?!)" : ext == "css" ? #"/\*[\s\S]*?\*/"# : #"(?<!:)//[^\n]*|/\*[\s\S]*?\*/"#
        let plain = ["log", "srt", "vtt", "ass", "cube", "txt"].contains(ext)
        let string = plain ? "(?!)" : #""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`"#
        let word = marks.contains(ext) ? #"</?[A-Za-z][\w:.-]*|/?>"# : plain ? "(?!)" : #"\b(?:\#(words))\b"#
        guard let regex = try? NSRegularExpression(pattern: "(\(comment))|(\(string))|(\(word))|((?<![\\w.#-])\\d+(?:[.,:]\\d+)*(?![\\w]))") else {
            return text.components(separatedBy: "\n").map(escape)
        }
        let whole = text as NSString
        var out = "", at = 0
        func add(_ part: String, _ name: String?) {
            // A comment on many lines is closed and opened again on each.
            out += part.components(separatedBy: "\n").map { name == nil || $0.isEmpty ? escape($0) : "<i class=\(name!) style=font-style:normal>\(escape($0))</i>" }.joined(separator: "\n")
        }
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: whole.length)) { found, _, _ in
            guard let found, found.range.length > 0 else { return }
            add(whole.substring(with: NSRange(location: at, length: found.range.location - at)), nil)
            let piece = whole.substring(with: found.range)
            var name = found.range(at: 1).length > 0 ? "c" : found.range(at: 2).length > 0 ? "s" : found.range(at: 3).length > 0 ? (marks.contains(ext) ? "t" : "k") : "n"
            // In a list of names and values, the names stand out.
            if name == "s", ["json", "jsonl"].contains(ext) {
                let next = whole.substring(with: NSRange(location: found.range.upperBound, length: min(3, whole.length - found.range.upperBound)))
                if next.drop(while: { $0 == " " }).first == ":" { name = "k" }
            }
            add(piece, name)
            at = found.range.upperBound
        }
        add(whole.substring(from: at), nil)
        return out.components(separatedBy: "\n")
    }

    private static func code(_ text: String, _ ext: String) -> String {
        var lines = paint(text, ext)
        while lines.count > 1, lines.last == "" { lines.removeLast() }
        return lines.prefix(6000).map { "<div class=l><span>\($0)</span></div>" }.joined()
    }

    // MARK: Tables

    private static func table(_ text: String, tab: Bool) -> String {
        let first = text.prefix { $0 != "\n" }
        let mark: Character = tab ? "\t" : [";", ",", "\t"].max { a, b in first.filter { $0 == a }.count < first.filter { $0 == b }.count }!
        var rows: [[String]] = [[]], cell = "", quoted = false
        var at = text.startIndex
        while at < text.endIndex, rows.count <= 400 {
            let c = text[at], next = text.index(after: at)
            if quoted {
                if c == "\"" { if next < text.endIndex, text[next] == "\"" { cell.append(c); at = text.index(after: next); continue } else { quoted = false } } else { cell.append(c) }
            } else if c == "\"", cell.isEmpty { quoted = true }
            else if c == mark { rows[rows.count - 1].append(cell); cell = "" }
            else if c == "\n" { rows[rows.count - 1].append(cell); cell = ""; rows.append([]) }
            else { cell.append(c) }
            at = next
        }
        if !cell.isEmpty || !rows[rows.count - 1].isEmpty { rows[rows.count - 1].append(cell) }
        return Self.table(rows)
    }

    static func table(_ all: [[String]], heads: Bool = true) -> String {
        var rows = all.filter { !$0.allSatisfy(\.isEmpty) }
        let wide = rows.map { ($0.lastIndex { !$0.isEmpty } ?? -1) + 1 }.max() ?? 0
        rows = rows.map { Array(($0 + Array(repeating: "", count: max(0, wide - $0.count))).prefix(wide)) }
        guard let head = rows.first else { return "" }
        // Numbers line up on the right, so you can compare them.
        let sums = (0..<wide).map { c in
            let cells = rows.dropFirst().map { $0[c] }.filter { !$0.isEmpty }
            return !cells.isEmpty && cells.allSatisfy { $0.range(of: #"^[-+€$£]?\s?\d[\d.,' ]*\s?[€$£%]?$"#, options: .regularExpression) != nil }
        }
        func line(_ cells: [String], _ tag: String) -> String {
            "<tr>" + cells.enumerated().map { "<\(tag)\(sums[$0.offset] ? " class=r" : "")>\(escape($0.element))</\(tag)>" }.joined() + "</tr>"
        }
        return "<table>" + line(head, heads ? "th" : "td") + rows.dropFirst().map { line($0, "td") }.joined() + "</table>"
    }
}

/// The part of Markdown people really use.
enum Markdown {
    static func html(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n"), out = ""
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            out = "<pre>\(Words.paint(lines[1..<end].joined(separator: "\n"), "yaml").joined(separator: "\n"))</pre>"
            lines.removeFirst(end + 1)
        }
        return out + blocks(lines)
    }

    private static func match(_ line: String, _ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: line).map { String(line[$0]) } ?? "" }
    }
    private static func blank(_ line: String) -> Bool { line.allSatisfy(\.isWhitespace) }
    private static let item = #"^(\s*)([-*+]|\d{1,9}[.)])(\s+)(.*)$"#
    private static let rule = #"^\s{0,3}([-*_])(\s*\1){2,}\s*$"#
    private static func starts(_ line: String) -> Bool {
        match(line, #"^\s{0,3}(#{1,6}\s|>|```|~~~)"#) != nil || match(line, item) != nil || match(line, rule) != nil
    }

    private static func blocks(_ lines: [String]) -> String {
        var out = "", i = 0
        while i < lines.count {
            let line = lines[i]
            if blank(line) { i += 1; continue }
            if let m = match(line, #"^\s{0,3}(```+|~~~+)\s*([\w+-]*)"#) {
                var body: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(m[1]) { body.append(lines[i]); i += 1 }
                i += 1
                out += "<pre><code>\(Words.paint(body.joined(separator: "\n"), m[2].isEmpty ? "txt" : m[2].lowercased()).joined(separator: "\n"))</code></pre>"
            } else if let m = match(line, #"^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$"#) {
                out += "<h\(m[1].count)>\(inline(m[2]))</h\(m[1].count)>"; i += 1
            } else if match(line, rule) != nil { out += "<hr>"; i += 1 }
            else if line.drop(while: { $0 == " " }).hasPrefix(">") {
                var body: [String] = []
                while i < lines.count, !blank(lines[i]), lines[i].drop(while: { $0 == " " }).hasPrefix(">") || !starts(lines[i]) {
                    body.append(lines[i].replacingOccurrences(of: #"^\s*> ?"#, with: "", options: .regularExpression)); i += 1
                }
                out += "<blockquote>\(blocks(body))</blockquote>"
            } else if line.contains("|"), i + 1 < lines.count, match(lines[i + 1], #"^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$"#) != nil, lines[i + 1].contains("|") {
                out += "<table><tr>\(cells(line).map { "<th>\(inline($0))</th>" }.joined())</tr>"
                i += 2
                while i < lines.count, lines[i].contains("|") { out += "<tr>\(cells(lines[i]).map { "<td>\(inline($0))</td>" }.joined())</tr>"; i += 1 }
                out += "</table>"
            } else if let m = match(line, item) {
                let depth = m[1].count, number = m[2].first!.isNumber
                out += number ? "<ol start=\(m[2].dropLast())>" : "<ul>"
                while i < lines.count, let m = match(lines[i], item), m[1].count <= depth + 1, m[2].first!.isNumber == number, match(lines[i], rule) == nil {
                    let inner = m[1].count + m[2].count + min(m[3].count, 4)
                    var body = [m[4]]
                    i += 1
                    while i < lines.count {
                        let lead = lines[i].prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
                        if blank(lines[i]) {
                            guard i + 1 < lines.count, !blank(lines[i + 1]), lines[i + 1].prefix(while: { $0 == " " || $0 == "\t" }).count >= 2 else { break }
                            body.append("")
                        } else if lead > depth + 1 {
                            body.append(String(lines[i].replacingOccurrences(of: "\t", with: "    ").dropFirst(min(lead, inner))))
                        } else if starts(lines[i]) || body.last == "" { break } else { body.append(lines[i]) }
                        i += 1
                    }
                    var kind = ""
                    if let box = match(body[0], #"^\[([ xX])\]\s+(.*)$"#) { kind = box[1] == " " ? " class=box" : " class=\"box on\""; body[0] = box[2] }
                    var inside = blocks(body)
                    if inside.hasPrefix("<p>"), let end = inside.range(of: "</p>") { inside = String(inside[inside.index(inside.startIndex, offsetBy: 3)..<end.lowerBound] + inside[end.upperBound...]) }
                    out += "<li\(kind)>\(inside)</li>"
                    // One empty line between two entries does not end the list.
                    if i + 1 < lines.count, blank(lines[i]), let next = match(lines[i + 1], item), next[1].count <= depth + 1, next[2].first!.isNumber == number { i += 1 }
                }
                out += number ? "</ol>" : "</ul>"
            } else if match(line, #"^\s{0,3}<(/?[a-zA-Z!])"#) != nil {
                while i < lines.count, !blank(lines[i]) { out += local(lines[i]) + "\n"; i += 1 }
            } else {
                var body = [line]
                i += 1
                var level: Int?
                while i < lines.count, !blank(lines[i]) {
                    if match(lines[i], #"^\s{0,3}(=+|-+)\s*$"#) != nil { level = lines[i].contains("=") ? 1 : 2; i += 1; break }
                    if starts(lines[i]) { break }
                    body.append(lines[i]); i += 1
                }
                let text = body.map { $0.hasSuffix("  ") ? inline($0.trimmingCharacters(in: .whitespaces)) + "<br>" : inline($0.trimmingCharacters(in: .whitespaces)) }.joined(separator: "\n")
                out += level.map { "<h\($0)>\(text)</h\($0)>" } ?? "<p>\(text)</p>"
            }
        }
        return out
    }

    private static func cells(_ line: String) -> [String] {
        var line = line.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("|") { line.removeFirst() }
        if line.hasSuffix("|"), !line.hasSuffix("\\|") { line.removeLast() }
        return line.replacingOccurrences(of: "\\|", with: "\u{1}").components(separatedBy: "|")
            .map { $0.replacingOccurrences(of: "\u{1}", with: "|").trimmingCharacters(in: .whitespaces) }
    }

    /// Nothing is fetched from the internet: of a picture that lives there only the name stays.
    private static func local(_ html: String) -> String {
        html.replacingOccurrences(of: #"<img[^>]+src=["']?https?:[^>]*>"#, with: "", options: .regularExpression)
    }

    private static func inline(_ source: String) -> String {
        var codes: [String] = [], text = source
        while let at = text.range(of: #"(`+)(?!`)[\s\S]+?(?<!`)\1(?!`)"#, options: .regularExpression) {
            let ticks = text[at].prefix { $0 == "`" }.count
            codes.append("<code>\(Words.escape(String(text[at].dropFirst(ticks).dropLast(ticks)).trimmingCharacters(in: .whitespaces)))</code>")
            text.replaceSubrange(at, with: "\u{2}\(codes.count - 1)\u{3}")
        }
        text = local(text).replacingOccurrences(of: #"&(?!#?\w+;)"#, with: "&amp;", options: .regularExpression)
        for (from, to) in [
            (#"<(https?://[^>\s]+)>"#, "<a href=\"$1\">$1</a>"),
            (#"<(?![a-zA-Z/!])"#, "&lt;"),
            (#"!\[([^\]]*)\]\(https?:[^)]*\)"#, "$1"),
            (#"!\[([^\]]*)\]\(<?([^)\s>]+)>?[^)]*\)"#, "<img alt=\"$1\" src=\"$2\">"),
            (#"\[([^\]]+)\]\(<?([^)\s>]+)>?[^)]*\)"#, "<a href=\"$2\">$1</a>"),
            (#"\\([\\`*_{}\[\]()#+.!-])"#, "\u{4}$1"),
            (#"(?<!\u0004)\*\*\*(?=\S)([^\n]+?)(?<=\S)\*\*\*"#, "<strong><em>$1</em></strong>"),
            (#"(?<!\u0004)\*\*(?=\S)([\s\S]+?)(?<=\S)\*\*"#, "<strong>$1</strong>"),
            (#"(?<![\w\u0004])__(?=\S)([\s\S]+?)(?<=\S)__(?!\w)"#, "<strong>$1</strong>"),
            (#"(?<![\u0004*])\*(?=[^\s*])([^*]+?)(?<=\S)\*"#, "<em>$1</em>"),
            (#"(?<![\w\u0004"/])_(?=\S)([^_]+?)(?<=\S)_(?![\w"])"#, "<em>$1</em>"),
            (#"~~(?=\S)([\s\S]+?)~~"#, "<del>$1</del>"),
        ] { text = text.replacingOccurrences(of: from, with: to, options: .regularExpression) }
        text = text.replacingOccurrences(of: "\u{4}", with: "")
        for (i, code) in codes.enumerated() { text = text.replacingOccurrences(of: "\u{2}\(i)\u{3}", with: code) }
        return text
    }
}

/// Reads an Excel workbook: what is written in the cells, with dates and percentages as you see them there.
enum Book {
    struct Sheet { let name: String; let rows: [[String]]; let cut: Bool }

    static func read(_ url: URL, rows most: Int) -> [Sheet] {
        let parts = Archive.open(url) { $0.hasPrefix("xl/") && ($0.hasSuffix(".xml") || $0.hasSuffix(".rels")) && !$0.contains("/drawings/") && !$0.contains("/theme/") }
        guard let book = parts["xl/workbook.xml"] else { return [] }
        var links: [String: String] = [:]
        for node in Tag.all(parts["xl/_rels/workbook.xml.rels"], ["Relationship"]) {
            guard let id = node.of["Id"], let to = node.of["Target"] else { continue }
            links[id] = to.hasPrefix("/") ? String(to.dropFirst()) : "xl/" + to
        }
        let words = Tag.all(parts["xl/sharedStrings.xml"], ["si"], text: ["t"], skip: ["rPh"]).map(\.text)
        let old = Tag.all(book, ["workbookPr"]).first.map { ["1", "true"].contains($0.of["date1904"] ?? "") } ?? false
        let looks = styles(parts["xl/styles.xml"])
        return Tag.all(book, ["sheet"]).compactMap { sheet in
            guard sheet.of["state"] == nil || sheet.of["state"] == "visible", let id = sheet.of["r:id"], let part = links[id].flatMap({ parts[$0] }) else { return nil }
            let grid = Grid(words: words, looks: looks, old: old, most: most)
            let parser = XMLParser(data: part)
            parser.delegate = grid
            parser.parse()
            return grid.rows.contains { !$0.allSatisfy(\.isEmpty) } ? Sheet(name: sheet.of["name"] ?? "", rows: grid.rows, cut: grid.cut) : nil
        }
    }

    /// The number format of every cell style.
    private static func styles(_ data: Data?) -> [String] {
        let own = Dictionary(Tag.all(data, ["numFmt"]).compactMap { t in t.of["numFmtId"].map { ($0, t.of["formatCode"] ?? "") } }, uniquingKeysWith: { a, _ in a })
        let known = ["1": "0", "2": "0.00", "3": "#,##0", "4": "#,##0.00", "9": "0%", "10": "0.00%", "14": "dd/mm/yyyy", "15": "d mmm yy", "16": "d mmm", "17": "mmm yy",
                     "18": "h:mm", "19": "h:mm:ss", "20": "h:mm", "21": "h:mm:ss", "22": "dd/mm/yyyy h:mm", "37": "#,##0", "38": "#,##0", "39": "#,##0.00", "40": "#,##0.00", "44": "#,##0.00", "45": "mm:ss", "46": "[h]:mm:ss"]
        return Tag.all(data, ["xf"], inside: "cellXfs").map { own[$0.of["numFmtId"] ?? ""] ?? known[$0.of["numFmtId"] ?? ""] ?? "" }
    }

    static func show(_ value: String, _ format: String, old: Bool) -> String {
        guard let number = Double(value) else { return value }
        let first = format.components(separatedBy: ";")[0]
        // What is in quotes or brackets is not part of the format, except the currency.
        let bare = first.replacingOccurrences(of: #""[^"]*"|\\.|\[(?!h|m|s|\$)[^\]]*\]|_.|\*."#, with: "", options: .regularExpression)
        let shape = bare.replacingOccurrences(of: #"\[\$[^\]]*\]"#, with: "", options: .regularExpression).lowercased()
        if shape.range(of: "[ymdhs]", options: .regularExpression) != nil, !shape.contains("0#"), !shape.contains("general") {
            if shape.contains("[h]") { let s = Int((number * 86400).rounded()); return String(format: "%d:%02d", s / 3600, s / 60 % 60) }
            let hours = shape.contains("h"), day = shape.contains("y") || shape.contains("d")
            let date = Date(timeIntervalSince1970: ((number - 25569 + (old ? 1462 : 0)) * 86400).rounded())
            let print = DateFormatter()
            print.locale = Locale(identifier: "it_IT"); print.timeZone = TimeZone(identifier: "UTC")
            print.dateFormat = [day || !hours ? (shape.contains("mmmm") ? "d MMMM yyyy" : !shape.contains("d") ? "MMM yyyy" : "dd/MM/yyyy") : nil, hours ? "HH:mm" : nil].compactMap { $0 }.joined(separator: " ")
            return print.string(from: date)
        }
        let digits = shape.components(separatedBy: ".").dropFirst().first?.prefix { $0 == "0" || $0 == "#" }.count ?? 0
        let print = NumberFormatter()
        // "1.260,50": in Italian the dot would only come from ten thousand.
        print.locale = Locale(identifier: "de_DE"); print.numberStyle = .decimal
        let general = !shape.contains("0") && !shape.contains("#")
        print.usesGroupingSeparator = shape.contains(",")
        print.minimumFractionDigits = general ? 0 : digits
        print.maximumFractionDigits = general ? 10 : digits
        let percent = shape.contains("%"), text = print.string(from: NSNumber(value: percent ? number * 100 : number)) ?? value
        let coin = ["€", "$", "£"].first { first.replacingOccurrences(of: "[$", with: "[").contains($0) }
        return text + (percent ? "%" : coin.map { " " + $0 } ?? "")
    }

    private final class Grid: NSObject, XMLParserDelegate {
        let words: [String], looks: [String], old: Bool, most: Int
        var rows: [[String]] = [], cut = false
        private var kind = "", look = "", column = 0, text = "", taking = false
        init(words: [String], looks: [String], old: Bool, most: Int) { self.words = words; self.looks = looks; self.old = old; self.most = most }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes of: [String: String]) {
            switch name {
            case "row":
                if rows.count >= most { cut = true; parser.abortParsing(); return }
                rows.append([])
            case "c":
                kind = of["t"] ?? ""; text = ""
                look = of["s"].flatMap { Int($0) }.flatMap { looks.indices.contains($0) ? looks[$0] : nil } ?? ""
                // "AB12" is column 27.
                let letters = (of["r"] ?? "").unicodeScalars.prefix { $0.value >= 65 && $0.value <= 90 }
                column = letters.isEmpty ? rows.last?.count ?? 0 : letters.reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1
            case "v", "t": taking = true
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if taking { text += string } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "v" || name == "t" { taking = false }
            guard name == "c", !text.isEmpty, column < 60, !rows.isEmpty else { return }
            let value: String = switch kind {
            case "s": Int(text).flatMap { words.indices.contains($0) ? words[$0] : nil } ?? ""
            case "b": text == "1" ? "Vero" : "Falso"
            case "str", "inlineStr", "e", "d": text
            default: show(text, look, old: old)
            }
            while rows[rows.count - 1].count <= column { rows[rows.count - 1].append("") }
            rows[rows.count - 1][column] = value
        }
    }
}

/// The few tags that matter in a file, with what they carry.
private final class Tag: NSObject, XMLParserDelegate {
    struct Found { let of: [String: String]; var text = "" }
    private let wanted: Set<String>, texts: Set<String>, skip: Set<String>, inside: String?
    private var found: [Found] = [], taking = false, skipping = 0, home: Bool

    static func all(_ data: Data?, _ wanted: Set<String>, text: Set<String> = [], skip: Set<String> = [], inside: String? = nil) -> [Found] {
        guard let data else { return [] }
        let tag = Tag(wanted, text, skip, inside), parser = XMLParser(data: data)
        parser.delegate = tag
        parser.parse()
        return tag.found
    }
    private init(_ wanted: Set<String>, _ texts: Set<String>, _ skip: Set<String>, _ inside: String?) {
        self.wanted = wanted; self.texts = texts; self.skip = skip; self.inside = inside; home = inside == nil
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes of: [String: String]) {
        if name == inside { home = true }
        if skip.contains(name) { skipping += 1 }
        if home, wanted.contains(name) { found.append(Found(of: of)) }
        if texts.contains(name), skipping == 0 { taking = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if taking, !found.isEmpty { found[found.count - 1].text += string } }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == inside { home = false }
        if skip.contains(name) { skipping -= 1 }
        if texts.contains(name) { taking = false }
    }
}
