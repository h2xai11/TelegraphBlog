//
//  Article.swift
//  TelegraphBlog
//
//  Article model for local storage with SwiftData
//

import Foundation
import SwiftData

@Model
final class Article {
    var id: UUID
    var title: String
    var content: String  // Markdown content
    var authorName: String
    var authorURL: String

    // Encryption
    var isEncrypted: Bool = false
    @Attribute(.externalStorage)
    var encryptedContent: Data? = nil
    var encryptionSalt: Data? = nil
    
    // Telegraph specific
    var telegraphPath: String?  // Path on Telegraph (e.g., "Sample-Page-12-15")
    var telegraphURL: String?   // Full URL (e.g., "https://telegra.ph/Sample-Page-12-15")
    var accessToken: String?    // Token used to create/edit this page

    // Folder
    var folder: ArticleFolder?
    
    // Metadata
    var createdAt: Date
    var updatedAt: Date
    var publishedAt: Date?
    var views: Int
    
    // Status
    var isDraft: Bool
    var isPublished: Bool
    var needsSync: Bool  // Local changes not yet synced
    
    init(
        id: UUID = UUID(),
        title: String = "",
        content: String = "",
        authorName: String = "",
        authorURL: String = "",
        isEncrypted: Bool = false,
        encryptedContent: Data? = nil,
        encryptionSalt: Data? = nil,
        telegraphPath: String? = nil,
        telegraphURL: String? = nil,
        accessToken: String? = nil,
        folder: ArticleFolder? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        publishedAt: Date? = nil,
        views: Int = 0,
        isDraft: Bool = true,
        isPublished: Bool = false,
        needsSync: Bool = false
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.authorName = authorName
        self.authorURL = authorURL
        self.isEncrypted = isEncrypted
        self.encryptedContent = encryptedContent
        self.encryptionSalt = encryptionSalt
        self.telegraphPath = telegraphPath
        self.telegraphURL = telegraphURL
        self.accessToken = accessToken
        self.folder = folder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.publishedAt = publishedAt
        self.views = views
        self.isDraft = isDraft
        self.isPublished = isPublished
        self.needsSync = needsSync
    }
}

enum ArticleStatus {
    case draft
    case modified
    case published
}

// MARK: - Computed Properties
extension Article {
    var hasEncryptedContent: Bool {
        encryptedContent != nil || encryptionSalt != nil || isEncrypted
    }

    var status: ArticleStatus {
        if isDraft && !isPublished {
            return .draft
        }
        if needsSync {
            return .modified
        }
        if isPublished {
            return .published
        }
        return .draft
    }

    var displayTitle: String {
        title.isEmpty ? "Untitled" : title
    }
    
    var statusText: String {
        switch status {
        case .draft:
            return "Draft"
        case .modified:
            return "Modified"
        case .published:
            return "Published"
        }
    }
    
    var shareURL: URL? {
        guard let urlString = telegraphURL else { return nil }
        return URL(string: urlString)
    }
}
