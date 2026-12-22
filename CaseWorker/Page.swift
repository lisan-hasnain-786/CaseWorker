import Foundation

/// A document as headings, paragraphs and lists, saved as text or as a web page.
struct Page: Equatable {
    enum Block: Equatable {
        case heading(String), paragraph(String), list([String])
    }
    var title: String
    var blocks: [Block]

    init(title: String, blocks: [Block]) { self.title = title; self.blocks = blocks }

    /// Text someone has edited: blank lines separate paragraphs, and lines starting with "- " are a list.
    init(title: String, text: String) {
        self.title = title
        blocks = []
        var paragraph: [String] = [], items: [String] = []
        func flush() -> [Block] {
            defer { paragraph = []; items = [] }
            return (paragraph.isEmpty ? [] : [.paragraph(paragraph.joined(separator: "\n"))])
                + (items.isEmpty ? [] : [.list(items)])
        }
        for line in text.components(separatedBy: .newlines) {
            if line.hasPrefix("- ") {
                if !paragraph.isEmpty { blocks += flush() }
                items.append(String(line.dropFirst(2)))
            } else if line.trimmingCharacters(in: .whitespaces).isEmpty {
                blocks += flush()
            } else {
                if !items.isEmpty { blocks += flush() }
                paragraph.append(line)
            }
        }
        blocks += flush()
    }

    var text: String {
        ([title] + blocks.flatMap { block -> [String] in
            switch block {
            case .heading(let text): return ["", text]
            case .paragraph(let text): return [text]
            case .list(let items): return items
            }
        }).joined(separator: "\n")
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    /// No scripts and nothing loaded from anywhere, enforced by the page's own policy.
    var html: String {
        func safe(_ text: String) -> String { Self.escape(text).replacingOccurrences(of: "\n", with: "<br>\n") }
        let body = blocks.map { block -> String in
            switch block {
            case .heading(let text): return "<h2>\(safe(text))</h2>"
            case .paragraph(let text): return "<p>\(safe(text))</p>"
            case .list(let items): return "<ul>\n" + items.map { "<li>\(safe($0))</li>\n" }.joined() + "</ul>"
            }
        }.joined(separator: "\n")
        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(Self.escape(title))</title>
        <style>
        :root { color-scheme: light dark; }
        body { font: 1.125rem/1.6 system-ui, sans-serif; max-width: 40rem; margin: 2rem auto; padding: 0 1rem; overflow-wrap: anywhere; }
        </style>
        </head>
        <body>
        <main>
        <h1>\(Self.escape(title))</h1>
        \(body)
        </main>
        </body>
        </html>

        """
    }
}
