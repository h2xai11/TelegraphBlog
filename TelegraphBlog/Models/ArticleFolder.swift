//
//  ArticleFolder.swift
//  TelegraphBlog
//
//  Article folder model for local storage with SwiftData
//

import Foundation
import SwiftData

@Model
final class ArticleFolder {
    var id: UUID
    var name: String
    var icon: String = ""
    var sortOrder: Int = 0
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .nullify, inverse: \Article.folder)
    var articles: [Article] = []

    init(
        id: UUID = UUID(),
        name: String,
        icon: String = "",
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension ArticleFolder {
    var displayName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : name
    }

    var displayIcon: String? {
        let trimmed = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(1))
    }
}
