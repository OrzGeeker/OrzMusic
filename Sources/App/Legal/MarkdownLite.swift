import Foundation

/// 极小的 Markdown 子集渲染器（`/license` 与 `/privacy` 用）。
///
/// 只覆盖仓库里那两份法律文档实际用到的语法：标题、段落、无序/有序列表、
/// 表格、引用块、分隔线、行内 `code` / **粗体** / 链接。
/// 不引第三方依赖 —— 这个项目只需要渲染两份自己维护的文档，没必要拉一个
/// 完整的 CommonMark 实现进来。
enum MarkdownLite {

    static func render(_ markdown: String) -> String {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var html: [String] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 分隔线
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                html.append("<hr>")
                i += 1
                continue
            }

            // 标题
            if let heading = headingLevel(trimmed) {
                let text = String(trimmed.dropFirst(heading + 1)).trimmingCharacters(in: .whitespaces)
                html.append("<h\(heading)>\(inline(text))</h\(heading)>")
                i += 1
                continue
            }

            // 引用块
            if trimmed.hasPrefix(">") {
                var parts: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.hasPrefix(">") else { break }
                    parts.append(String(t.dropFirst()).trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                html.append("<blockquote><p>\(inline(joinLines(parts)))</p></blockquote>")
                continue
            }

            // 表格：当前行有 | 且下一行是分隔行
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                let header = cells(trimmed)
                var rows: [[String]] = []
                i += 2
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.contains("|"), !t.isEmpty else { break }
                    rows.append(cells(t))
                    i += 1
                }
                var out = "<table><thead><tr>"
                out += header.map { "<th>\(inline($0))</th>" }.joined()
                out += "</tr></thead><tbody>"
                for row in rows {
                    out += "<tr>" + row.map { "<td>\(inline($0))</td>" }.joined() + "</tr>"
                }
                out += "</tbody></table>"
                html.append(out)
                continue
            }

            // 无序列表
            if isUnorderedItem(line) {
                var items: [String] = []
                while i < lines.count, isUnorderedItem(lines[i]) {
                    items.append(String(lines[i].trimmingCharacters(in: .whitespaces).dropFirst(2)))
                    i += 1
                    // 续行（缩进的非列表行）
                    while i < lines.count {
                        let t = lines[i].trimmingCharacters(in: .whitespaces)
                        if t.isEmpty || isUnorderedItem(lines[i]) || isOrderedItem(lines[i])
                            || headingLevel(t) != nil || t.hasPrefix(">") {
                            break
                        }
                        if lines[i].hasPrefix("  ") {
                            items[items.count - 1] += "\u{200B}" + t
                            i += 1
                        } else {
                            break
                        }
                    }
                }
                html.append("<ul>" + items.map { "<li>\(inline($0.replacingOccurrences(of: "\u{200B}", with: "")))</li>" }.joined() + "</ul>")
                continue
            }

            // 有序列表
            if isOrderedItem(line) {
                var items: [String] = []
                while i < lines.count, isOrderedItem(lines[i]) {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    let body = t.split(separator: ".", maxSplits: 1).last.map(String.init) ?? ""
                    items.append(body.trimmingCharacters(in: .whitespaces))
                    i += 1
                    while i < lines.count {
                        let next = lines[i].trimmingCharacters(in: .whitespaces)
                        if next.isEmpty || isOrderedItem(lines[i]) || isUnorderedItem(lines[i]) {
                            break
                        }
                        if lines[i].hasPrefix("  ") {
                            items[items.count - 1] += "\u{200B}" + next
                            i += 1
                        } else {
                            break
                        }
                    }
                }
                html.append("<ol>" + items.map { "<li>\(inline($0.replacingOccurrences(of: "\u{200B}", with: "")))</li>" }.joined() + "</ol>")
                continue
            }

            // 段落：一直到空行或下一个块级元素
            var parts: [String] = []
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.isEmpty || headingLevel(t) != nil || t.hasPrefix(">") || t == "---"
                    || isUnorderedItem(lines[i]) || isOrderedItem(lines[i])
                    || (t.contains("|") && i + 1 < lines.count && isTableSeparator(lines[i + 1])) {
                    break
                }
                parts.append(t)
                i += 1
            }
            html.append("<p>\(inline(joinLines(parts)))</p>")
        }
        return html.joined(separator: "\n")
    }

    // MARK: - 块级辅助

    private static func headingLevel(_ line: String) -> Int? {
        var count = 0
        for ch in line {
            if ch == "#" { count += 1 } else { break }
        }
        guard (1...6).contains(count) else { return nil }
        let rest = line.dropFirst(count)
        guard rest.isEmpty || rest.first == " " else { return nil }
        return count
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("-"), t.contains("|") || t.hasPrefix("-") else { return false }
        let allowed = Set("|-: ")
        return t.allSatisfy { allowed.contains($0) } && t.contains("-")
    }

    private static func cells(_ line: String) -> [String] {
        var t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") { t.removeLast() }
        return t.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isUnorderedItem(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("+ ")
    }

    private static func isOrderedItem(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard let dot = t.firstIndex(of: ".") else { return false }
        let number = t[t.startIndex..<dot]
        guard !number.isEmpty, number.allSatisfy(\.isNumber) else { return false }
        let rest = t[t.index(after: dot)...]
        return rest.hasPrefix(" ")
    }

    /// 中文硬换行不插空格；英文行之间保留空格。
    private static func joinLines(_ lines: [String]) -> String {
        var result = ""
        for line in lines {
            if result.isEmpty {
                result = line
                continue
            }
            let last = result.last!
            let first = line.first!
            let asciiPair = last.isASCII && first.isASCII
                && (last.isLetter || last.isNumber || ",.;:!?".contains(last))
                && (first.isLetter || first.isNumber)
            result += (asciiPair ? " " : "") + line
        }
        return result
    }

    // MARK: - 行内

    private static func inline(_ text: String) -> String {
        var s = escapeHTML(text)

        // `code`（先做，避免里面的 * 被当成粗体）
        var codeSpans: [String] = []
        s = replace(pattern: "`([^`]+)`", in: s) { match in
            codeSpans.append(match[1])
            return "\u{FFFC}\(codeSpans.count - 1)\u{FFFC}"
        }

        // [text](url)
        s = replace(pattern: "\\[([^\\]]+)\\]\\(([^)\\s]+)\\)", in: s) { match in
            let label = match[1]
            let url = match[2]
            let safe = url.hasPrefix("http://") || url.hasPrefix("https://") || url.hasPrefix("mailto:")
                || url.hasPrefix("/") || url.hasPrefix("#")
            guard safe else { return label }
            return "<a href=\"\(url)\" target=\"_blank\" rel=\"noopener noreferrer\">\(label)</a>"
        }

        // **bold**
        s = replace(pattern: "\\*\\*([^*]+)\\*\\*", in: s) { match in
            "<strong>\(match[1])</strong>"
        }

        // 还原 code
        for (index, code) in codeSpans.enumerated() {
            s = s.replacingOccurrences(of: "\u{FFFC}\(index)\u{FFFC}", with: "<code>\(code)</code>")
        }
        return s
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func replace(pattern: String, in text: String, transform: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var result = ""
        var cursor = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            var groups: [String] = []
            for g in 0..<match.numberOfRanges {
                let range = match.range(at: g)
                groups.append(range.location == NSNotFound ? "" : ns.substring(with: range))
            }
            result += transform(groups)
            cursor = match.range.location + match.range.length
        }
        result += ns.substring(from: cursor)
        return result
    }
}
