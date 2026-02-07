//
//  ArticleViewModel.swift
//  TelegraphBlog
//
//  ViewModel for managing articles
//

import Foundation
import SwiftUI
import SwiftData

@MainActor
@Observable
final class ArticleViewModel {
    // MARK: - Properties
    
    var articles: [Article] = [] {
        didSet {
            if !isBatchUpdating {
                rebuildIndexes()
            }
        }
    }
    var folders: [ArticleFolder] = [] {
        didSet {
            rebuildFolderCounts()
        }
    }
    var selectedArticle: Article?
    var selectedFolderId: UUID? {
        didSet {
            rebuildFilteredArticles()
        }
    }
    var searchText: String = "" {
        didSet {
            rebuildFilteredArticles()
        }
    }
    var isLoading: Bool = false
    var errorMessage: String?
    var showError: Bool = false
    var successMessage: String?
    var showSuccess: Bool = false
    
    private var modelContext: ModelContext?
    private var settings: AppSettings?
    private var isBatchUpdating = false
    
    // MARK: - Computed Properties
    
    var filteredArticles: [Article] = []
    var folderCounts: [UUID: Int] = [:]

    var allArticlesCount: Int {
        articles.count
    }

    var selectedFolder: ArticleFolder? {
        guard let selectedFolderId else { return nil }
        return folders.first { $0.id == selectedFolderId }
    }
    
    var hasValidAccount: Bool {
        settings?.hasValidTelegraphAccount ?? false
    }
    
    // MARK: - Initialization
    
    func configure(modelContext: ModelContext) {
        self.modelContext = modelContext
        loadSettings()
        fetchFolders()
        fetchArticles()
    }
    
    // MARK: - Article CRUD
    
    func fetchArticles() {
        guard let modelContext = modelContext else { return }

        let descriptor = FetchDescriptor<Article>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )

        do {
            articles = try modelContext.fetch(descriptor)
            normalizeEncryptionFlagsIfNeeded()
        } catch {
            showError(message: "Failed to fetch articles: \(error.localizedDescription)")
        }
    }

    // MARK: - Folder CRUD

    func fetchFolders() {
        guard let modelContext = modelContext else { return }

        let descriptor = FetchDescriptor<ArticleFolder>(
            sortBy: [
                SortDescriptor(\.sortOrder, order: .forward),
                SortDescriptor(\.name, order: .forward)
            ]
        )

        do {
            folders = try modelContext.fetch(descriptor)
            normalizeFolderOrderIfNeeded()
            if let selectedFolderId, !folders.contains(where: { $0.id == selectedFolderId }) {
                self.selectedFolderId = nil
            }
            rebuildFolderCounts()
        } catch {
            showError(message: "Failed to fetch folders: \(error.localizedDescription)")
        }
    }

    private func normalizeEncryptionFlagsIfNeeded() {
        var needsSave = false

        for article in articles {
            if article.encryptedContent != nil && !article.isEncrypted {
                article.isEncrypted = true
                needsSave = true
            }

            if article.encryptedContent == nil {
                let trimmed = article.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix(EncryptionService.payloadPrefix),
                   let encrypted = EncryptionService.parsePayload(trimmed) {
                    article.encryptedContent = encrypted
                    article.encryptionSalt = EncryptionService.extractSalt(from: encrypted)
                    article.isEncrypted = true
                    article.content = ""
                    needsSave = true
                }
            }
        }

        if needsSave {
            saveContext()
        }
    }

    func normalizeEncryptionState(for article: Article) {
        var needsSave = false

        if article.encryptedContent != nil && !article.isEncrypted {
            article.isEncrypted = true
            needsSave = true
        }

        if article.encryptionSalt == nil,
           let encrypted = article.encryptedContent,
           let salt = EncryptionService.extractSalt(from: encrypted) {
            article.encryptionSalt = salt
            needsSave = true
        }

        if article.encryptedContent == nil {
            let trimmed = article.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(EncryptionService.payloadPrefix),
               let encrypted = EncryptionService.parsePayload(trimmed) {
                article.encryptedContent = encrypted
                article.encryptionSalt = EncryptionService.extractSalt(from: encrypted)
                article.isEncrypted = true
                article.content = ""
                needsSave = true
            }
        }

        if needsSave {
            saveContext()
            rebuildFilteredArticles()
        }
    }

    func createFolder(name: String, icon: String) {
        guard let modelContext = modelContext else { return }

        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showError(message: "Folder name cannot be empty")
            return
        }

        let nextOrder = (folders.map { $0.sortOrder }.max() ?? -1) + 1
        let folder = ArticleFolder(name: trimmed, icon: normalizedIcon(icon), sortOrder: nextOrder)
        modelContext.insert(folder)
        saveContext()

        folders.append(folder)
        folders.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        selectedFolderId = folder.id
        rebuildFolderCounts()

        NotificationCenter.default.post(name: .folderListDidChange, object: nil)
    }

    func renameFolder(_ folder: ArticleFolder, to name: String, icon: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showError(message: "Folder name cannot be empty")
            return
        }

        folder.name = trimmed
        folder.icon = normalizedIcon(icon)
        folder.updatedAt = Date()
        saveContext()

        folders.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        rebuildFolderCounts()
        NotificationCenter.default.post(name: .folderListDidChange, object: nil)
    }

    func deleteFolder(_ folder: ArticleFolder) {
        guard let modelContext = modelContext else { return }

        if selectedFolderId == folder.id {
            selectedFolderId = nil
        }

        folder.articles.forEach { $0.folder = nil }
        modelContext.delete(folder)
        saveContext()

        folders.removeAll { $0.id == folder.id }
        normalizeFolderOrderIfNeeded()
        rebuildFolderCounts()
        NotificationCenter.default.post(name: .folderListDidChange, object: nil)
    }

    func moveFolder(from offsets: IndexSet, to destination: Int) {
        previewMoveFolder(from: offsets, to: destination)
        persistFolderOrder()
    }

    func previewMoveFolder(from offsets: IndexSet, to destination: Int) {
        guard !folders.isEmpty else { return }
        var updated = folders
        updated.move(fromOffsets: offsets, toOffset: destination)
        folders = updated
    }

    func persistFolderOrder() {
        guard !folders.isEmpty else { return }
        for (index, folder) in folders.enumerated() {
            folder.sortOrder = index
        }
        saveContext()
        NotificationCenter.default.post(name: .folderListDidChange, object: nil)
    }

    func moveArticle(_ article: Article, to folder: ArticleFolder?) {
        article.folder = folder
        saveContext()
        rebuildIndexes()
    }

    func moveArticles(with ids: Set<UUID>, to folder: ArticleFolder?) {
        guard !ids.isEmpty else { return }

        var didUpdate = false
        for article in articles where ids.contains(article.id) {
            article.folder = folder
            didUpdate = true
        }

        guard didUpdate else { return }
        saveContext()
        rebuildIndexes()
    }

    private func normalizedIcon(_ icon: String) -> String {
        let trimmed = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return ""
        }
        return String(trimmed.prefix(1))
    }

    private func normalizeFolderOrderIfNeeded() {
        guard !folders.isEmpty else { return }

        let existingOrders = folders.map { $0.sortOrder }
        let hasNonZero = existingOrders.contains { $0 != 0 }
        if !hasNonZero {
            let updated = folders.sorted { $0.createdAt < $1.createdAt }
            for (index, folder) in updated.enumerated() {
                folder.sortOrder = index
            }
            folders = updated
            saveContext()
            return
        }

        let sorted = folders.sorted {
            if $0.sortOrder == $1.sortOrder {
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            return $0.sortOrder < $1.sortOrder
        }
        folders = sorted
    }
    
    func createNewArticle() {
        guard let modelContext = modelContext else { return }
        let folder = selectedFolder

        let article = Article(
            title: "",
            content: "",
            authorName: settings?.telegraphAuthorName ?? "",
            authorURL: settings?.telegraphAuthorURL ?? "",
            folder: folder
        )
        
        modelContext.insert(article)
        saveContext()
        
        articles.insert(article, at: 0)
        selectedArticle = article
    }
    
    func deleteArticle(_ article: Article) async {
        guard let modelContext = modelContext else { return }

        if article.isPublished, let path = article.telegraphPath {
            guard let accessToken = resolveAccessToken(for: article) else {
                showError(message: "Cannot remove remote page. Missing access token.")
                return
            }

            isLoading = true
            defer { isLoading = false }

            do {
                let nodes: [TelegraphNode] = [
                    .element(TelegraphNodeElement(
                        tag: "p",
                        children: [.text("This page has been deleted.")]
                    ))
                ]

                _ = try await TelegraphService.shared.editPage(
                    accessToken: accessToken,
                    path: path,
                    title: "Deleted",
                    content: nodes,
                    returnContent: false
                )
            } catch {
                showError(message: "Failed to remove remote page: \(error.localizedDescription)")
                return
            }
        }

        if selectedArticle?.id == article.id {
            selectedArticle = nil
        }
        
        modelContext.delete(article)
        saveContext()

        articles.removeAll { $0.id == article.id }
        rebuildIndexes()
    }
    
    func deleteArticles(at offsets: IndexSet) async {
        let toDelete = offsets.compactMap { filteredArticles[safe: $0] }
        for article in toDelete {
            await deleteArticle(article)
        }
    }

    func deleteArticles(with ids: Set<UUID>) async {
        guard !ids.isEmpty else { return }
        let toDelete = articles.filter { ids.contains($0.id) }
        for article in toDelete {
            await deleteArticle(article)
        }
    }

    
    // MARK: - Publishing
    
    func publishArticle(_ article: Article) async {
        if !article.hasEncryptedContent {
            let trimmedContent = article.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedContent.isEmpty else {
                showError(message: "Please add content before publishing")
                return
            }
        }

        guard let settings = settings,
              !settings.telegraphAccessToken.isEmpty else {
            showError(message: "Telegraph account not configured. Please set up in Settings.")
            return
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            let nodes: [TelegraphNode]
            if article.hasEncryptedContent {
                guard let encrypted = article.encryptedContent else {
                    showError(message: "Encrypted content is missing")
                    return
                }
                let payload = EncryptionService.payloadString(from: encrypted)
                nodes = [
                    .element(TelegraphNodeElement(tag: "p", children: [.text(payload)]))
                ]
            } else {
                let parsed = MarkdownParser.shared.markdownToNodes(article.content)
                guard !parsed.isEmpty else {
                    showError(message: "Please add content before publishing")
                    return
                }
                nodes = parsed
            }
            
            if let path = article.telegraphPath {
                // Edit existing page
                let page = try await TelegraphService.shared.editPage(
                    accessToken: settings.telegraphAccessToken,
                    path: path,
                    title: article.title.isEmpty ? "Untitled" : article.title,
                    content: nodes,
                    authorName: article.authorName.isEmpty ? nil : article.authorName,
                    authorUrl: article.authorURL.isEmpty ? nil : article.authorURL
                )
                
                updateArticleFromPage(article, page: page)
            } else {
                // Create new page
                let page = try await TelegraphService.shared.createPage(
                    accessToken: settings.telegraphAccessToken,
                    title: article.title.isEmpty ? "Untitled" : article.title,
                    content: nodes,
                    authorName: article.authorName.isEmpty ? nil : article.authorName,
                    authorUrl: article.authorURL.isEmpty ? nil : article.authorURL
                )
                
                updateArticleFromPage(article, page: page)
                article.accessToken = settings.telegraphAccessToken
            }

            
            article.isPublished = true
            article.isDraft = false
            article.needsSync = false
            article.publishedAt = Date()
            
            saveContext()
            
        } catch {
            showError(message: "Failed to publish: \(error.localizedDescription)")
        }
    }
    
    func syncFromTelegraph() async {
        guard let settings = settings,
              !settings.telegraphAccessToken.isEmpty else {
            showError(message: "Telegraph account not configured")
            return
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            let pageList = try await TelegraphService.shared.getPageList(
                accessToken: settings.telegraphAccessToken,
                limit: 200
            )
            
            isBatchUpdating = true
            defer {
                isBatchUpdating = false
                rebuildIndexes()
            }

            for telegraphPage in pageList.pages {
                // Check if we already have this article
                if let existingArticle = articles.first(where: { $0.telegraphPath == telegraphPage.path }) {
                    // Update if not modified locally
                    if !existingArticle.needsSync {
                        existingArticle.title = telegraphPage.title
                        existingArticle.views = telegraphPage.views
                        existingArticle.telegraphURL = telegraphPage.url
                    }
                } else {
                    // Fetch full content
                    let fullPage = try await TelegraphService.shared.getPage(
                        path: telegraphPage.path,
                        returnContent: true
                    )
                    
                    if let contentNodes = fullPage.content,
                       let payloadText = extractEncryptedPayload(from: contentNodes),
                       let encrypted = EncryptionService.parsePayload(payloadText) {
                        let salt = EncryptionService.extractSalt(from: encrypted)
                        let article = Article(
                            title: fullPage.title,
                            content: "",
                            authorName: fullPage.authorName ?? "",
                            authorURL: fullPage.authorUrl ?? "",
                            isEncrypted: true,
                            encryptedContent: encrypted,
                            encryptionSalt: salt,
                            telegraphPath: fullPage.path,
                            telegraphURL: fullPage.url,
                            accessToken: settings.telegraphAccessToken,
                            views: fullPage.views,
                            isDraft: false,
                            isPublished: true
                        )

                        modelContext?.insert(article)
                        articles.append(article)
                    } else {
                        let contentString = fullPage.content.map {
                            MarkdownParser.shared.nodesToMarkdown($0)
                        } ?? ""
                        let article = Article(
                            title: fullPage.title,
                            content: contentString,
                            authorName: fullPage.authorName ?? "",
                            authorURL: fullPage.authorUrl ?? "",
                            telegraphPath: fullPage.path,
                            telegraphURL: fullPage.url,
                            accessToken: settings.telegraphAccessToken,
                            views: fullPage.views,
                            isDraft: false,
                            isPublished: true
                        )

                        modelContext?.insert(article)
                        articles.append(article)
                    }
                }
            }
            
            saveContext()

        } catch {
            showError(message: "Failed to sync: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Sharing
    
    func copyShareLink(_ article: Article) {
        guard let url = article.telegraphURL else {
            showError(message: "Article has not been published yet")
            return
        }
        NSPasteboard.copyString(url)
        showSuccess(message: "Link copied to clipboard")
    }
    
    // MARK: - Helper Methods
    
    func saveArticle(_ article: Article) {
        article.updatedAt = Date()
        if article.isPublished {
            article.needsSync = true
        }
        saveContext()
        rebuildFilteredArticles()
    }
    
    private func updateArticleFromPage(_ article: Article, page: TelegraphPage) {
        article.telegraphPath = page.path
        article.telegraphURL = page.url
        article.views = page.views
    }

    private func resolveAccessToken(for article: Article) -> String? {
        if let token = article.accessToken, !token.isEmpty {
            return token
        }
        if let token = settings?.telegraphAccessToken, !token.isEmpty {
            return token
        }
        return nil
    }

    private func extractEncryptedPayload(from nodes: [TelegraphNode]) -> String? {
        guard nodes.count == 1 else { return nil }
        guard case .element(let element) = nodes[0], element.tag == "p" else { return nil }
        guard let children = element.children, children.count == 1 else { return nil }
        guard case .text(let text) = children[0] else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
    
    private func loadSettings() {
        guard let modelContext = modelContext else { return }
        
        let descriptor = FetchDescriptor<AppSettings>()
        
        do {
            let allSettings = try modelContext.fetch(descriptor)
            if let existing = allSettings.first {
                settings = existing
            } else {
                // Create default settings
                let newSettings = AppSettings()
                modelContext.insert(newSettings)
                settings = newSettings
                saveContext()
            }
        } catch {
            print("Failed to load settings: \(error)")
        }
    }

    

    private func rebuildIndexes() {
        rebuildFilteredArticles()
        rebuildFolderCounts()
    }

    private func rebuildFilteredArticles() {
        let baseArticles: [Article]
        if let selectedFolderId {
            baseArticles = articles.filter { $0.folder?.id == selectedFolderId }
        } else {
            baseArticles = articles
        }

        if searchText.isEmpty {
            filteredArticles = baseArticles.sorted { $0.updatedAt > $1.updatedAt }
            return
        }

        filteredArticles = baseArticles.filter { article in
            article.title.localizedCaseInsensitiveContains(searchText) ||
            article.content.localizedCaseInsensitiveContains(searchText)
        }.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func rebuildFolderCounts() {
        var counts: [UUID: Int] = [:]
        for article in articles {
            if let folderId = article.folder?.id {
                counts[folderId, default: 0] += 1
            }
        }
        folderCounts = counts
    }
    
    private func saveContext() {
        guard let modelContext = modelContext else { return }
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to save: \(error)")
        }
    }
    
    private func showError(message: String) {
        errorMessage = message
        showError = true
    }

    private func showSuccess(message: String) {
        successMessage = message
        showSuccess = true
    }
}
