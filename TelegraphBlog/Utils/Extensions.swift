//
//  Extensions.swift
//  TelegraphBlog
//
//  Useful extensions for the app
//

import SwiftUI

// MARK: - View Extensions

extension View {
    /// Apply a modifier conditionally
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
    
    /// Show placeholder when collection is empty
    @ViewBuilder
    func emptyPlaceholder<Items: Collection, Placeholder: View>(
        _ items: Items,
        placeholder: () -> Placeholder
    ) -> some View {
        if items.isEmpty {
            placeholder()
        } else {
            self
        }
    }
}

// MARK: - String Extensions

extension String {
    /// Truncate string to specified length with ellipsis
    func truncated(to length: Int, trailing: String = "...") -> String {
        if self.count <= length {
            return self
        }
        return String(self.prefix(length)) + trailing
    }
    
    /// Get word count
    var wordCount: Int {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return 0
        }

        let cjkCount = matchCount(pattern: "[\\p{Han}\\p{Hiragana}\\p{Katakana}\\p{Hangul}]")
        let latinCount = matchCount(pattern: "[A-Za-z0-9]+(?:'[A-Za-z0-9]+)?")
        return cjkCount + latinCount
    }
    
    /// Get reading time estimate (assuming 200 words per minute)
    var readingTime: Int {
        max(1, wordCount / 200)
    }
    
    /// Check if string is valid URL
    var isValidURL: Bool {
        guard let url = URL(string: self) else { return false }
        return url.scheme != nil && url.host != nil
    }
}

private extension String {
    func matchCount(pattern: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return 0
        }
        let range = NSRange(startIndex..., in: self)
        return regex.numberOfMatches(in: self, range: range)
    }
}

// MARK: - Date Extensions

extension Date {
    /// Format as relative time (e.g., "2 hours ago")
    var relativeFormatted: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: self, relativeTo: Date())
    }
    
    /// Format as short date
    var shortFormatted: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: self)
    }
    
    /// Format as full date time
    var fullFormatted: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter.string(from: self)
    }
}

// MARK: - Color Extensions

extension Color {
    static let telegraphBlue = Color(red: 0.0, green: 0.48, blue: 1.0)
    static let telegraphGray = Color(red: 0.56, green: 0.56, blue: 0.58)
    
    static var secondaryBackground: Color {
        Color(nsColor: .controlBackgroundColor)
    }
    
    static var tertiaryBackground: Color {
        Color(nsColor: .textBackgroundColor)
    }
}

// MARK: - Data Extensions

extension Data {
    /// Append string to data
    mutating func append(_ string: String) {
        if let data = string.data(using: .utf8) {
            append(data)
        }
    }
}

// MARK: - URL Extensions

extension URL {
    /// Get file size in bytes
    var fileSize: Int64? {
        let values = try? resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }
    
    /// Check if URL is an image
    var isImage: Bool {
        let imageExtensions = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tiff"]
        return imageExtensions.contains(pathExtension.lowercased())
    }
    
    /// Check if URL is a video
    var isVideo: Bool {
        let videoExtensions = ["mp4", "mov", "avi", "mkv", "webm"]
        return videoExtensions.contains(pathExtension.lowercased())
    }
}

// MARK: - Collection Extensions

extension Collection {
    /// Safe subscript that returns nil if index is out of bounds
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

// MARK: - NSPasteboard Extension

extension NSPasteboard {
    /// Copy string to clipboard
    static func copyString(_ string: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
    }
}
