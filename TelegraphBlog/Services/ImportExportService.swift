//
//  ImportExportService.swift
//  TelegraphBlog
//
//  Service for importing and exporting articles
//

import Foundation
import UniformTypeIdentifiers
import Compression

final class ImportExportService {
    static let shared = ImportExportService()
    
    private init() {}
    
    // MARK: - Export
    
    /// Export a single article to Markdown
    func exportToMarkdown(article: Article) -> String {
        var markdown = ""
        
        // Add frontmatter
        markdown += "---\n"
        markdown += "title: \(article.title)\n"
        markdown += "author: \(article.authorName)\n"
        if !article.authorURL.isEmpty {
            markdown += "author_url: \(article.authorURL)\n"
        }
        markdown += "created_at: \(ISO8601DateFormatter().string(from: article.createdAt))\n"
        if let publishedAt = article.publishedAt {
            markdown += "published_at: \(ISO8601DateFormatter().string(from: publishedAt))\n"
        }
        if let url = article.telegraphURL {
            markdown += "telegraph_url: \(url)\n"
        }
        markdown += "---\n\n"
        
        // Add content
        markdown += article.content
        
        return markdown
    }
    
    /// Export multiple articles to a ZIP file
    func exportToZip(articles: [Article], to url: URL) throws {
        let fileManager = FileManager.default
        
        // Create temporary directory
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
        
        defer {
            try? fileManager.removeItem(at: tempDir)
        }
        
        // Write each article as a markdown file
        for article in articles {
            let markdown = exportToMarkdown(article: article)
            let filename = sanitizeFilename(article.displayTitle) + ".md"
            let fileURL = tempDir.appendingPathComponent(filename)
            try markdown.write(to: fileURL, atomically: true, encoding: .utf8)
        }
        
        // Create ZIP archive
        try createZipArchive(from: tempDir, to: url)
    }
    
    // MARK: - Import
    
    /// Import a single Markdown file
    func importFromMarkdown(url: URL) throws -> (title: String, content: String, metadata: [String: String]) {
        let markdown = try String(contentsOf: url, encoding: .utf8)
        return parseMarkdownWithFrontmatter(markdown)
    }
    
    /// Import articles from a ZIP file
    func importFromZip(url: URL) throws -> [(title: String, content: String, metadata: [String: String])] {
        let fileManager = FileManager.default
        
        // Create temporary directory for extraction
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
        
        defer {
            try? fileManager.removeItem(at: tempDir)
        }
        
        // Extract ZIP
        try extractZipArchive(from: url, to: tempDir)
        
        // Find all markdown files
        let contents = try fileManager.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
        let markdownFiles = contents.filter { $0.pathExtension.lowercased() == "md" }
        
        var articles: [(title: String, content: String, metadata: [String: String])] = []
        
        for file in markdownFiles {
            let result = try importFromMarkdown(url: file)
            articles.append(result)
        }
        
        return articles
    }
    
    // MARK: - Private Methods
    
    private func sanitizeFilename(_ filename: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "\\/:*?\"<>|")
        var sanitized = filename.components(separatedBy: invalidCharacters).joined(separator: "_")
        sanitized = sanitized.trimmingCharacters(in: .whitespaces)
        
        if sanitized.isEmpty {
            sanitized = "untitled"
        }
        
        // Limit length
        if sanitized.count > 100 {
            sanitized = String(sanitized.prefix(100))
        }
        
        return sanitized
    }
    
    private func parseMarkdownWithFrontmatter(_ markdown: String) -> (title: String, content: String, metadata: [String: String]) {
        var metadata: [String: String] = [:]
        var content = markdown
        var title = ""
        
        // Check for frontmatter
        if markdown.hasPrefix("---") {
            let parts = markdown.components(separatedBy: "---")
            if parts.count >= 3 {
                let frontmatter = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                content = parts.dropFirst(2).joined(separator: "---").trimmingCharacters(in: .whitespacesAndNewlines)
                
                // Parse frontmatter
                for line in frontmatter.components(separatedBy: .newlines) {
                    let keyValue = line.components(separatedBy: ":").map { $0.trimmingCharacters(in: .whitespaces) }
                    if keyValue.count >= 2 {
                        let key = keyValue[0]
                        let value = keyValue.dropFirst().joined(separator: ":")
                        metadata[key] = value
                        
                        if key == "title" {
                            title = value
                        }
                    }
                }
            }
        }
        
        // If no title in frontmatter, try to extract from first heading
        if title.isEmpty {
            let lines = content.components(separatedBy: .newlines)
            for line in lines {
                if line.hasPrefix("# ") {
                    title = String(line.dropFirst(2))
                    break
                }
            }
        }
        
        return (title: title, content: content, metadata: metadata)
    }
    
    private func createZipArchive(from sourceDir: URL, to destinationURL: URL) throws {
        let fileManager = FileManager.default
        
        // Use Process to call zip command (simpler than implementing ZIP from scratch)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = sourceDir
        
        let files = try fileManager.contentsOfDirectory(at: sourceDir, includingPropertiesForKeys: nil)
        let filenames = files.map { $0.lastPathComponent }
        
        process.arguments = ["-r", destinationURL.path] + filenames
        
        try process.run()
        process.waitUntilExit()
        
        guard process.terminationStatus == 0 else {
            throw ImportExportError.zipCreationFailed
        }
    }
    
    private func extractZipArchive(from sourceURL: URL, to destinationDir: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-o", sourceURL.path, "-d", destinationDir.path]
        
        try process.run()
        process.waitUntilExit()
        
        guard process.terminationStatus == 0 else {
            throw ImportExportError.zipExtractionFailed
        }
    }
}

// MARK: - Errors
enum ImportExportError: LocalizedError {
    case zipCreationFailed
    case zipExtractionFailed
    case invalidMarkdown
    
    var errorDescription: String? {
        switch self {
        case .zipCreationFailed:
            return "Failed to create ZIP archive"
        case .zipExtractionFailed:
            return "Failed to extract ZIP archive"
        case .invalidMarkdown:
            return "Invalid Markdown format"
        }
    }
}
