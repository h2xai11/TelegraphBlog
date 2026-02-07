//
//  MarkdownParser.swift
//  TelegraphBlog
//
//  Markdown to Telegraph Node converter
//

import Foundation

final class MarkdownParser {
    static let shared = MarkdownParser()
    
    private init() {}
    
    // MARK: - Markdown to Telegraph Nodes
    
    /// Convert Markdown to Telegraph Node array
    func markdownToNodes(_ markdown: String) -> [TelegraphNode] {
        var nodes: [TelegraphNode] = []
        let lines = markdown.components(separatedBy: .newlines)
        
        var i = 0
        while i < lines.count {
            let line = lines[i]
            
            // Skip empty lines
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
                continue
            }
            
            // Headers
            if line.hasPrefix("#### ") {
                let content = String(line.dropFirst(5))
                nodes.append(.element(TelegraphNodeElement(
                    tag: "h4",
                    children: parseInlineElements(content)
                )))
            } else if line.hasPrefix("### ") {
                let content = String(line.dropFirst(4))
                nodes.append(.element(TelegraphNodeElement(
                    tag: "h3",
                    children: parseInlineElements(content)
                )))
            } else if line.hasPrefix("## ") || line.hasPrefix("# ") {
                // Telegraph only supports h3 and h4, convert h1/h2 to h3
                let content = line.replacingOccurrences(of: "^#{1,2}\\s+", with: "", options: .regularExpression)
                nodes.append(.element(TelegraphNodeElement(
                    tag: "h3",
                    children: parseInlineElements(content)
                )))
            }
            // Horizontal rule
            else if line.trimmingCharacters(in: .whitespaces).hasPrefix("---") ||
                    line.trimmingCharacters(in: .whitespaces).hasPrefix("***") {
                nodes.append(.element(TelegraphNodeElement(tag: "hr")))
            }
            // Code block
            else if line.hasPrefix("```") {
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                let code = codeLines.joined(separator: "\n")
                nodes.append(.element(TelegraphNodeElement(
                    tag: "pre",
                    children: [.text(code)]
                )))
            }
            // Blockquote
            else if line.hasPrefix("> ") {
                var quoteLines: [String] = []
                while i < lines.count && lines[i].hasPrefix("> ") {
                    quoteLines.append(String(lines[i].dropFirst(2)))
                    i += 1
                }
                i -= 1 // Adjust for the outer loop increment
                let quoteContent = quoteLines.joined(separator: "\n")
                nodes.append(.element(TelegraphNodeElement(
                    tag: "blockquote",
                    children: parseInlineElements(quoteContent)
                )))
            }
            // Unordered list
            else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                var listItems: [TelegraphNode] = []
                while i < lines.count && (lines[i].hasPrefix("- ") || lines[i].hasPrefix("* ")) {
                    let itemContent = String(lines[i].dropFirst(2))
                    listItems.append(.element(TelegraphNodeElement(
                        tag: "li",
                        children: parseInlineElements(itemContent)
                    )))
                    i += 1
                }
                i -= 1
                nodes.append(.element(TelegraphNodeElement(
                    tag: "ul",
                    children: listItems
                )))
            }
            // Ordered list
            else if line.range(of: "^\\d+\\.\\s+", options: .regularExpression) != nil {
                var listItems: [TelegraphNode] = []
                while i < lines.count && lines[i].range(of: "^\\d+\\.\\s+", options: .regularExpression) != nil {
                    let itemContent = lines[i].replacingOccurrences(of: "^\\d+\\.\\s+", with: "", options: .regularExpression)
                    listItems.append(.element(TelegraphNodeElement(
                        tag: "li",
                        children: parseInlineElements(itemContent)
                    )))
                    i += 1
                }
                i -= 1
                nodes.append(.element(TelegraphNodeElement(
                    tag: "ol",
                    children: listItems
                )))
            }
            // Image
            else if let imageMatch = line.range(of: "!\\[([^\\]]*)\\]\\(([^\\)]+)\\)", options: .regularExpression) {
                let imageMarkdown = String(line[imageMatch])
                if let parsed = parseImage(imageMarkdown) {
                    nodes.append(.element(TelegraphNodeElement(
                        tag: "figure",
                        children: [
                            .element(TelegraphNodeElement(
                                tag: "img",
                                attrs: ["src": parsed.url]
                            )),
                            parsed.alt.isEmpty ? nil : .element(TelegraphNodeElement(
                                tag: "figcaption",
                                children: [.text(parsed.alt)]
                            ))
                        ].compactMap { $0 }
                    )))
                }
            }
            // Regular paragraph
            else {
                nodes.append(.element(TelegraphNodeElement(
                    tag: "p",
                    children: parseInlineElements(line)
                )))
            }
            
            i += 1
        }
        
        return nodes
    }
    
    // MARK: - Telegraph Nodes to Markdown
    
    /// Convert Telegraph Node array to Markdown
    func nodesToMarkdown(_ nodes: [TelegraphNode]) -> String {
        var markdown = ""
        
        for node in nodes {
            markdown += nodeToMarkdown(node)
        }
        
        return markdown.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func nodeToMarkdown(_ node: TelegraphNode) -> String {
        switch node {
        case .text(let text):
            return text
            
        case .element(let element):
            let childrenMarkdown = element.children?.map { nodeToMarkdown($0) }.joined() ?? ""
            
            switch element.tag {
            case "h3":
                return "### \(childrenMarkdown)\n\n"
            case "h4":
                return "#### \(childrenMarkdown)\n\n"
            case "p":
                return "\(childrenMarkdown)\n\n"
            case "blockquote":
                let lines = childrenMarkdown.components(separatedBy: .newlines)
                return lines.map { "> \($0)" }.joined(separator: "\n") + "\n\n"
            case "pre":
                return "```\n\(childrenMarkdown)\n```\n\n"
            case "code":
                return "`\(childrenMarkdown)`"
            case "b", "strong":
                return "**\(childrenMarkdown)**"
            case "i", "em":
                return "*\(childrenMarkdown)*"
            case "u":
                return "__\(childrenMarkdown)__"
            case "s":
                return "~~\(childrenMarkdown)~~"
            case "a":
                let href = element.attrs?["href"] ?? ""
                return "[\(childrenMarkdown)](\(href))"
            case "img":
                let src = element.attrs?["src"] ?? ""
                return "![](\(src))"
            case "figure":
                return childrenMarkdown
            case "figcaption":
                return ""  // Skip figcaption in markdown
            case "ul":
                return childrenMarkdown
            case "ol":
                var result = ""
                for (index, child) in (element.children ?? []).enumerated() {
                    if case .element(let li) = child, li.tag == "li" {
                        let content = li.children?.map { nodeToMarkdown($0) }.joined() ?? ""
                        result += "\(index + 1). \(content)\n"
                    }
                }
                return result + "\n"
            case "li":
                return "- \(childrenMarkdown)\n"
            case "hr":
                return "---\n\n"
            case "br":
                return "\n"
            case "video":
                let src = element.attrs?["src"] ?? ""
                return "[Video](\(src))\n\n"
            case "iframe":
                let src = element.attrs?["src"] ?? ""
                return "[Embed](\(src))\n\n"
            default:
                return childrenMarkdown
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func parseInlineElements(_ text: String) -> [TelegraphNode] {
        guard !text.isEmpty else { return [] }

        let patterns: [(NSRegularExpression, (NSTextCheckingResult, String) -> TelegraphNode)] = [
            (try! NSRegularExpression(pattern: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)"),
             { match, source in
                let linkText = self.matchString(match, in: source, at: 1)
                let url = self.matchString(match, in: source, at: 2)
                return .element(TelegraphNodeElement(
                    tag: "a",
                    attrs: ["href": url],
                    children: self.parseInlineElements(linkText)
                ))
            }),
            (try! NSRegularExpression(pattern: "\\*\\*(.+?)\\*\\*"),
             { match, source in
                let content = self.matchString(match, in: source, at: 1)
                return .element(TelegraphNodeElement(
                    tag: "b",
                    children: self.parseInlineElements(content)
                ))
            }),
            (try! NSRegularExpression(pattern: "__([^_]+?)__"),
             { match, source in
                let content = self.matchString(match, in: source, at: 1)
                return .element(TelegraphNodeElement(
                    tag: "b",
                    children: self.parseInlineElements(content)
                ))
            }),
            (try! NSRegularExpression(pattern: "~~(.+?)~~"),
             { match, source in
                let content = self.matchString(match, in: source, at: 1)
                return .element(TelegraphNodeElement(
                    tag: "s",
                    children: self.parseInlineElements(content)
                ))
            }),
            (try! NSRegularExpression(pattern: "`(.+?)`"),
             { match, source in
                let content = self.matchString(match, in: source, at: 1)
                return .element(TelegraphNodeElement(tag: "code", children: [.text(content)]))
            }),
            (try! NSRegularExpression(pattern: "\\*(.+?)\\*"),
             { match, source in
                let content = self.matchString(match, in: source, at: 1)
                return .element(TelegraphNodeElement(
                    tag: "i",
                    children: self.parseInlineElements(content)
                ))
            }),
            (try! NSRegularExpression(pattern: "_([^_]+?)_"),
             { match, source in
                let content = self.matchString(match, in: source, at: 1)
                return .element(TelegraphNodeElement(
                    tag: "i",
                    children: self.parseInlineElements(content)
                ))
            })
        ]

        var nodes: [TelegraphNode] = []
        var remaining = text

        while !remaining.isEmpty {
            var bestMatch: (NSTextCheckingResult, Int, Int)?

            for (index, pattern) in patterns.enumerated() {
                let range = NSRange(remaining.startIndex..., in: remaining)
                guard let match = pattern.0.firstMatch(in: remaining, range: range) else {
                    continue
                }

                if let current = bestMatch {
                    if match.range.location < current.1 {
                        bestMatch = (match, match.range.location, index)
                    } else if match.range.location == current.1, index < current.2 {
                        bestMatch = (match, match.range.location, index)
                    }
                } else {
                    bestMatch = (match, match.range.location, index)
                }
            }

            guard let best = bestMatch,
                  let matchRange = Range(best.0.range, in: remaining) else {
                nodes.append(.text(remaining))
                break
            }

            let prefix = String(remaining[..<matchRange.lowerBound])
            if !prefix.isEmpty {
                nodes.append(.text(prefix))
            }

            let node = patterns[best.2].1(best.0, remaining)
            nodes.append(node)

            remaining = String(remaining[matchRange.upperBound...])
        }

        return nodes
    }

    private func matchString(
        _ match: NSTextCheckingResult,
        in text: String,
        at index: Int
    ) -> String {
        guard let range = Range(match.range(at: index), in: text) else {
            return ""
        }
        return String(text[range])
    }
    
    private func parseImage(_ markdown: String) -> (alt: String, url: String)? {
        // Pattern: ![alt](url)
        guard let altRange = markdown.range(of: "(?<=!\\[)[^\\]]*(?=\\])", options: .regularExpression),
              let urlRange = markdown.range(of: "(?<=\\()[^\\)]+(?=\\))", options: .regularExpression) else {
            return nil
        }
        
        let alt = String(markdown[altRange])
        let url = String(markdown[urlRange])
        
        return (alt: alt, url: url)
    }
}
