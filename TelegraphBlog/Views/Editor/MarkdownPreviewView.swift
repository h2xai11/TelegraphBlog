//
//  MarkdownPreviewView.swift
//  TelegraphBlog
//
//  Markdown preview using WKWebView
//

import SwiftUI
import WebKit

struct MarkdownPreviewView: NSViewRepresentable {
    let content: String
    private static let baseHTML = buildBaseHTML()
    
    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(Self.baseHTML, baseURL: nil)
        context.coordinator.didLoadBase = true
        return webView
    }
    
    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(content: content, webView: webView)
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, WKNavigationDelegate {
        private let baseDebounceInterval: TimeInterval = 0.15
        private let renderQueue = DispatchQueue(label: "markdown.preview.render", qos: .userInitiated)
        private var pendingWorkItem: DispatchWorkItem?
        private var lastContent: String = ""
        var didLoadBase: Bool = false
        private var isReady: Bool = false
        private var pendingHTML: String?

        func update(content: String, webView: WKWebView) {
            guard content != lastContent else { return }
            lastContent = content

            pendingWorkItem?.cancel()
            let delay = baseDebounceInterval + min(0.35, TimeInterval(content.count) / 8000.0)
            let workItem = DispatchWorkItem { [weak self, weak webView] in
                guard let self, let webView else { return }
                let bodyHTML = MarkdownPreviewView.markdownToHTML(content)
                DispatchQueue.main.async {
                    self.applyHTML(bodyHTML, to: webView)
                }
            }
            pendingWorkItem = workItem
            renderQueue.asyncAfter(deadline: .now() + delay, execute: workItem)
        }

        private func applyHTML(_ bodyHTML: String, to webView: WKWebView) {
            if !isReady {
                pendingHTML = bodyHTML
                if !didLoadBase {
                    webView.loadHTMLString(MarkdownPreviewView.baseHTML, baseURL: nil)
                    didLoadBase = true
                }
                return
            }

            let escaped = MarkdownPreviewView.javascriptStringLiteral(bodyHTML)
            webView.evaluateJavaScript("window.setContent(\(escaped));", completionHandler: nil)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Open external links in browser
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            if let pendingHTML {
                self.pendingHTML = nil
                applyHTML(pendingHTML, to: webView)
            }
        }
    }
    
    private static func buildBaseHTML() -> String {
        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
                :root {
                    color-scheme: light dark;
                }
                
                body {
                    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;
                    font-size: 16px;
                    line-height: 1.6;
                    color: var(--text-color);
                    background-color: var(--bg-color);
                    padding: 24px;
                    max-width: 800px;
                    margin: 0 auto;
                    
                    --text-color: #1d1d1f;
                    --bg-color: #ffffff;
                    --code-bg: #f5f5f7;
                    --border-color: #d2d2d7;
                    --link-color: #0066cc;
                }
                
                @media (prefers-color-scheme: dark) {
                    body {
                        --text-color: #f5f5f7;
                        --bg-color: #1d1d1f;
                        --code-bg: #2d2d2f;
                        --border-color: #424245;
                        --link-color: #2997ff;
                    }
                }
                
                h1, h2, h3, h4 {
                    margin-top: 1.5em;
                    margin-bottom: 0.5em;
                    font-weight: 600;
                }
                
                h1 { font-size: 2em; }
                h2 { font-size: 1.5em; }
                h3 { font-size: 1.25em; }
                h4 { font-size: 1.1em; }
                
                p {
                    margin: 1em 0;
                }
                
                a {
                    color: var(--link-color);
                    text-decoration: none;
                }
                
                a:hover {
                    text-decoration: underline;
                }
                
                code {
                    font-family: 'SF Mono', Menlo, Monaco, 'Courier New', monospace;
                    font-size: 0.9em;
                    background-color: var(--code-bg);
                    padding: 0.2em 0.4em;
                    border-radius: 4px;
                }
                
                pre {
                    background-color: var(--code-bg);
                    padding: 16px;
                    border-radius: 8px;
                    overflow-x: auto;
                }
                
                pre code {
                    background: none;
                    padding: 0;
                }
                
                blockquote {
                    border-left: 4px solid var(--border-color);
                    margin: 1em 0;
                    padding-left: 16px;
                    color: #6e6e73;
                }
                
                img {
                    max-width: 100%;
                    height: auto;
                    border-radius: 8px;
                }
                
                hr {
                    border: none;
                    border-top: 1px solid var(--border-color);
                    margin: 2em 0;
                }
                
                ul, ol {
                    padding-left: 1.5em;
                }
                
                li {
                    margin: 0.5em 0;
                }
                
                table {
                    border-collapse: collapse;
                    width: 100%;
                    margin: 1em 0;
                }
                
                th, td {
                    border: 1px solid var(--border-color);
                    padding: 8px 12px;
                    text-align: left;
                }
                
                th {
                    background-color: var(--code-bg);
                    font-weight: 600;
                }
            </style>
            <script>
                window.setContent = function(html) {
                    document.body.innerHTML = html;
                };
            </script>
        </head>
        <body></body>
        </html>
        """
    }

    private static func javascriptStringLiteral(_ string: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [string], options: []),
           let json = String(data: data, encoding: .utf8),
           json.count >= 2 {
            return String(json.dropFirst().dropLast())
        }
        return "\"\""
    }
    
    private static func markdownToHTML(_ markdown: String) -> String {
        var html = markdown
        
        // Headers
        html = html.replacingOccurrences(of: "(?m)^#### (.+)$", with: "<h4>$1</h4>", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?m)^### (.+)$", with: "<h3>$1</h3>", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?m)^## (.+)$", with: "<h2>$1</h2>", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?m)^# (.+)$", with: "<h1>$1</h1>", options: .regularExpression)
        
        // Bold and Italic
        html = html.replacingOccurrences(of: "\\*\\*\\*(.+?)\\*\\*\\*", with: "<strong><em>$1</em></strong>", options: .regularExpression)
        html = html.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "<strong>$1</strong>", options: .regularExpression)
        html = html.replacingOccurrences(of: "\\*(.+?)\\*", with: "<em>$1</em>", options: .regularExpression)
        
        // Strikethrough
        html = html.replacingOccurrences(of: "~~(.+?)~~", with: "<del>$1</del>", options: .regularExpression)
        
        // Code blocks
        html = html.replacingOccurrences(of: "```([\\s\\S]*?)```", with: "<pre><code>$1</code></pre>", options: .regularExpression)
        
        // Inline code
        html = html.replacingOccurrences(of: "`([^`]+)`", with: "<code>$1</code>", options: .regularExpression)
        
        // Images
        html = html.replacingOccurrences(of: "!\\[([^\\]]*)\\]\\(([^\\)]+)\\)", with: "<img src=\"$2\" alt=\"$1\">", options: .regularExpression)
        
        // Links
        html = html.replacingOccurrences(of: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)", with: "<a href=\"$2\" target=\"_blank\">$1</a>", options: .regularExpression)
        
        // Horizontal rules
        html = html.replacingOccurrences(of: "(?m)^---+$", with: "<hr>", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?m)^\\*\\*\\*+$", with: "<hr>", options: .regularExpression)
        
        // Blockquotes
        html = html.replacingOccurrences(of: "(?m)^> (.+)$", with: "<blockquote>$1</blockquote>", options: .regularExpression)
        
        // Unordered lists (simple)
        html = html.replacingOccurrences(of: "(?m)^[\\-\\*] (.+)$", with: "<li>$1</li>", options: .regularExpression)
        
        // Ordered lists (simple)
        html = html.replacingOccurrences(of: "(?m)^\\d+\\. (.+)$", with: "<li>$1</li>", options: .regularExpression)
        
        // Wrap consecutive li elements in ul
        html = html.replacingOccurrences(of: "(<li>.*?</li>\\n)+", with: "<ul>$0</ul>", options: .regularExpression)
        
        // Paragraphs (simple: wrap non-tag lines)
        let lines = html.components(separatedBy: "\n")
        var result: [String] = []
        var inParagraph = false
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            if trimmed.isEmpty {
                if inParagraph {
                    result.append("</p>")
                    inParagraph = false
                }
                continue
            }
            
            let isTag = trimmed.hasPrefix("<h") ||
                       trimmed.hasPrefix("<pre") ||
                       trimmed.hasPrefix("<ul") ||
                       trimmed.hasPrefix("<ol") ||
                       trimmed.hasPrefix("<li") ||
                       trimmed.hasPrefix("<blockquote") ||
                       trimmed.hasPrefix("<hr") ||
                       trimmed.hasPrefix("<img") ||
                       trimmed.hasPrefix("</")
            
            if isTag {
                if inParagraph {
                    result.append("</p>")
                    inParagraph = false
                }
                result.append(line)
            } else {
                if !inParagraph {
                    result.append("<p>")
                    inParagraph = true
                }
                result.append(line)
            }
        }
        
        if inParagraph {
            result.append("</p>")
        }
        
        return result.joined(separator: "\n")
    }
}

#Preview {
    MarkdownPreviewView(content: """
    # Hello World
    
    This is a **bold** and *italic* text.
    
    ## Code Example
    
    ```
    let x = 10
    print(x)
    ```
    
    > This is a quote
    
    - Item 1
    - Item 2
    - Item 3
    
    [Link](https://example.com)
    """)
    .frame(width: 400, height: 500)
}
