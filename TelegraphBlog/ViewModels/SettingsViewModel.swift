//
//  SettingsViewModel.swift
//  TelegraphBlog
//
//  ViewModel for app settings
//

import Foundation
import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers
import Security

@MainActor
@Observable
final class SettingsViewModel {
    // MARK: - Properties
    
    var settings: AppSettings?
    var aiModels: [AIModelConfig] = []
    
    var isCreatingAccount: Bool = false
    var isSyncing: Bool = false
    var accountInfo: TelegraphAccount?
    var errorMessage: String?
    var showError: Bool = false
    var successMessage: String?
    var showSuccess: Bool = false
    
    private var modelContext: ModelContext?
    
    // MARK: - Configuration
    
    func configure(modelContext: ModelContext) {
        self.modelContext = modelContext
        loadSettings()
        loadAIModels()
    }
    
    // MARK: - Settings Management
    
    private func loadSettings() {
        guard let modelContext = modelContext else { return }
        
        let descriptor = FetchDescriptor<AppSettings>()
        
        do {
            let allSettings = try modelContext.fetch(descriptor)
            if let existing = allSettings.first {
                settings = existing
            } else {
                let newSettings = AppSettings()
                modelContext.insert(newSettings)
                settings = newSettings
                saveContext()
            }
        } catch {
            print("Failed to load settings: \(error)")
        }
    }
    
    func saveSettings() {
        saveContext()
        showSuccess(message: "Settings saved")
    }

    func exportUserConfig() {
        guard let settings = settings else {
            showError(message: "Settings not ready")
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.json]
        panel.nameFieldStringValue = "telegraphblog-config.json"

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        do {
            let config = UserConfig(
                version: 1,
                exportedAt: Date(),
                settings: UserSettingsSnapshot(from: settings),
                aiModels: aiModels.map { AIModelSnapshot(from: $0) }
            )

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601

            let data = try encoder.encode(config)
            try data.write(to: url, options: .atomic)
            showSuccess(message: "Configuration exported")
        } catch {
            showError(message: "Export failed: \(error.localizedDescription)")
        }
    }

    func importUserConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let config = try decoder.decode(UserConfig.self, from: data)

            try applyUserConfig(config)
            showSuccess(message: "Configuration imported")

            Task {
                await loadAccountInfo()
            }
        } catch {
            showError(message: "Import failed: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Telegraph Account
    
    func createTelegraphAccount(shortName: String, authorName: String, authorURL: String) async {
        isCreatingAccount = true
        
        do {
            let account = try await TelegraphService.shared.createAccount(
                shortName: shortName,
                authorName: authorName.isEmpty ? nil : authorName,
                authorUrl: authorURL.isEmpty ? nil : authorURL
            )
            
            guard let accessToken = account.accessToken else {
                throw TelegraphError.apiError("No access token received")
            }
            
            // Save to Keychain
            try KeychainService.shared.save(
                key: KeychainService.Keys.telegraphAccessToken,
                value: accessToken
            )
            
            // Update settings
            settings?.telegraphAccessToken = accessToken
            settings?.telegraphShortName = account.shortName
            settings?.telegraphAuthorName = account.authorName ?? ""
            settings?.telegraphAuthorURL = account.authorUrl ?? ""
            
            accountInfo = account
            saveContext()

            await ensureFolderConfigPageIfNeeded()
            
            showSuccess(message: "Telegraph account created successfully")
            
        } catch {
            showError(message: "Failed to create account: \(error.localizedDescription)")
        }
        
        isCreatingAccount = false
    }
    
    func loadAccountInfo() async {
        guard let token = settings?.telegraphAccessToken, !token.isEmpty else {
            return
        }
        
        do {
            accountInfo = try await TelegraphService.shared.getAccountInfo(
                accessToken: token,
                fields: ["short_name", "author_name", "author_url", "page_count"]
            )
            await ensureFolderConfigPageIfNeeded()
        } catch {
            // Token might be invalid
            print("Failed to load account info: \(error)")
        }
    }
    
    func updateAccountInfo() async {
        guard let settings = settings, !settings.telegraphAccessToken.isEmpty else {
            showError(message: "No Telegraph account configured")
            return
        }
        
        do {
            let account = try await TelegraphService.shared.editAccountInfo(
                accessToken: settings.telegraphAccessToken,
                shortName: settings.telegraphShortName.isEmpty ? nil : settings.telegraphShortName,
                authorName: settings.telegraphAuthorName.isEmpty ? nil : settings.telegraphAuthorName,
                authorUrl: settings.telegraphAuthorURL.isEmpty ? nil : settings.telegraphAuthorURL
            )
            
            accountInfo = account
            showSuccess(message: "Account updated")
            
        } catch {
            showError(message: "Failed to update account: \(error.localizedDescription)")
        }
    }
    
    func revokeAndRegenerateToken() async {
        guard let settings = settings, !settings.telegraphAccessToken.isEmpty else {
            showError(message: "No valid token to regenerate. Please create a new account.")
            return
        }
        
        do {
            let account = try await TelegraphService.shared.revokeAccessToken(
                accessToken: settings.telegraphAccessToken
            )
            
            if let newToken = account.accessToken {
                try KeychainService.shared.update(
                    key: KeychainService.Keys.telegraphAccessToken,
                    value: newToken
                )
                settings.telegraphAccessToken = newToken
                saveContext()
                
                showSuccess(message: "Access token regenerated")
            }
            
        } catch let error as TelegraphError {
            // If token is invalid, clear the account and prompt user to create new one
            if case .apiError(let message) = error, message.contains("ACCESS_TOKEN_INVALID") {
                resetAccount()
                showError(message: "Token is invalid. Account has been reset. Please create a new account.")
            } else {
                showError(message: "Failed to regenerate token: \(error.localizedDescription)")
            }
        } catch {
            showError(message: "Failed to regenerate token: \(error.localizedDescription)")
        }
    }
    
    func resetAccount() {
        guard let settings = settings else { return }
        
        // Clear Keychain
        try? KeychainService.shared.delete(key: KeychainService.Keys.telegraphAccessToken)
        
        // Clear settings
        settings.telegraphAccessToken = ""
        settings.telegraphShortName = ""
        settings.telegraphAuthorName = ""
        settings.telegraphAuthorURL = ""
        settings.telegraphConfigPath = ""
        settings.telegraphConfigUrl = ""
        settings.telegraphConfigTitle = ""
        settings.telegraphConfigUpdatedAt = nil
        
        accountInfo = nil
        saveContext()
    }
    
    // MARK: - AI Models
    
    private func loadAIModels() {
        guard let modelContext = modelContext else { return }
        
        let descriptor = FetchDescriptor<AIModelConfig>(
            sortBy: [SortDescriptor(\.createdAt)]
        )
        
        do {
            aiModels = try modelContext.fetch(descriptor)
        } catch {
            print("Failed to load AI models: \(error)")
        }
    }


    // MARK: - Folder Sync (Telegraph)

    func pushFolderConfig(silent: Bool = false) async {
        guard let settings = settings, !settings.telegraphAccessToken.isEmpty else {
            if !silent {
                showError(message: "No Telegraph account configured")
            }
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let config = try buildFolderConfig()
            let configText = try encodeFolderConfig(config)
            let content: [TelegraphNode] = [
                .element(TelegraphNodeElement(tag: "pre", children: [.text(configText)]))
            ]

            let pageRef = try await resolveOrCreateConfigPage(
                accessToken: settings.telegraphAccessToken,
                content: content
            )

            settings.telegraphConfigPath = pageRef.path
            settings.telegraphConfigUrl = pageRef.url
            settings.telegraphConfigTitle = pageRef.title
            settings.telegraphConfigUpdatedAt = config.updatedAt
            saveContext()

            NotificationCenter.default.post(name: .folderConfigDidChange, object: nil)
            if !silent {
                showSuccess(message: "Folder config pushed to Telegraph")
            }
        } catch {
            if !silent {
                showError(message: "Folder sync failed: \(error.localizedDescription)")
            } else {
                print("Folder sync failed: \(error)")
            }
        }
    }

    func pullFolderConfig() async {
        guard let settings = settings, !settings.telegraphAccessToken.isEmpty else {
            showError(message: "No Telegraph account configured")
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let pageRef = try await resolveConfigPage(accessToken: settings.telegraphAccessToken)
            guard let pageRef else {
                showError(message: "No folder config page found. Run Push first.")
                return
            }

            let page = try await TelegraphService.shared.getPage(
                path: pageRef.path,
                returnContent: true
            )

            guard let contentNodes = page.content,
                  let configText = extractConfigText(from: contentNodes) else {
                showError(message: "Config page content is empty")
                return
            }

            let config = try decodeFolderConfig(configText)
            if let localUpdated = settings.telegraphConfigUpdatedAt,
               config.updatedAt < localUpdated {
                showError(message: "Remote config is older than local. Use Push to overwrite remote.")
                return
            }
            try applyFolderConfig(config)

            settings.telegraphConfigPath = pageRef.path
            settings.telegraphConfigUrl = pageRef.url
            settings.telegraphConfigTitle = pageRef.title
            settings.telegraphConfigUpdatedAt = config.updatedAt
            saveContext()

            NotificationCenter.default.post(name: .folderConfigDidChange, object: nil)
            showSuccess(message: "Folder config pulled from Telegraph")
        } catch {
            showError(message: "Folder sync failed: \(error.localizedDescription)")
        }
    }

    func regenerateFolderConfigPage() async {
        guard let settings = settings, !settings.telegraphAccessToken.isEmpty else {
            showError(message: "No Telegraph account configured")
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let config = try buildFolderConfig()
            let configText = try encodeFolderConfig(config)
            let content: [TelegraphNode] = [
                .element(TelegraphNodeElement(tag: "pre", children: [.text(configText)]))
            ]

            let title = generateConfigTitle()
            let page = try await TelegraphService.shared.createPage(
                accessToken: settings.telegraphAccessToken,
                title: title,
                content: content
            )

            settings.telegraphConfigPath = page.path
            settings.telegraphConfigUrl = page.url
            settings.telegraphConfigTitle = title
            settings.telegraphConfigUpdatedAt = config.updatedAt
            saveContext()

            NotificationCenter.default.post(name: .folderConfigDidChange, object: nil)
            showSuccess(message: "Config page regenerated")
        } catch {
            showError(message: "Failed to regenerate config page: \(error.localizedDescription)")
        }
    }

    func copyFolderConfigUrl() {
        guard let url = settings?.telegraphConfigUrl, !url.isEmpty else {
            showError(message: "No config URL available")
            return
        }
        NSPasteboard.copyString(url)
        showSuccess(message: "Config URL copied")
    }
    
    func addAIModel(name: String, modelId: String, apiKey: String, baseURL: String) {
        guard let modelContext = modelContext else { return }
        
        let model = AIModelConfig(
            name: name,
            modelIdentifier: modelId,
            apiKey: apiKey,
            baseURL: baseURL,
            isDefault: aiModels.isEmpty
        )
        
        // Store API key in Keychain
        do {
            try KeychainService.shared.save(
                key: KeychainService.Keys.aiAPIKey(for: model.id),
                value: apiKey
            )
        } catch {
            print("Failed to save API key to Keychain: \(error)")
        }
        
        modelContext.insert(model)
        aiModels.append(model)
        saveContext()
        
        showSuccess(message: "AI model added")
    }
    
    func updateAIModel(_ model: AIModelConfig) {
        // Update API key in Keychain
        if !model.apiKey.isEmpty {
            do {
                try KeychainService.shared.update(
                    key: KeychainService.Keys.aiAPIKey(for: model.id),
                    value: model.apiKey
                )
            } catch {
                print("Failed to update API key: \(error)")
            }
        }
        
        saveContext()
        showSuccess(message: "AI model updated")
    }
    
    func deleteAIModel(_ model: AIModelConfig) {
        guard let modelContext = modelContext else { return }
        
        // Remove API key from Keychain
        try? KeychainService.shared.delete(
            key: KeychainService.Keys.aiAPIKey(for: model.id)
        )
        
        modelContext.delete(model)
        aiModels.removeAll { $0.id == model.id }
        saveContext()
    }
    
    func setDefaultAIModel(_ model: AIModelConfig) {
        for m in aiModels {
            m.isDefault = (m.id == model.id)
        }
        saveContext()
    }
    
    // MARK: - Private Methods
    
    private func saveContext() {
        guard let modelContext = modelContext else { return }
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to save context: \(error)")
        }
    }


    private func buildFolderConfig() throws -> FolderSyncConfig {
        guard let modelContext = modelContext else {
            throw TelegraphError.notConfigured
        }

        let folderDescriptor = FetchDescriptor<ArticleFolder>(
            sortBy: [
                SortDescriptor(\.sortOrder, order: .forward),
                SortDescriptor(\.name, order: .forward)
            ]
        )
        let folders = try modelContext.fetch(folderDescriptor)

        let articleDescriptor = FetchDescriptor<Article>()
        let articles = try modelContext.fetch(articleDescriptor)

        let folderSnapshots = folders.map {
            FolderSyncFolder(
                id: $0.id,
                name: $0.name,
                icon: normalizedIcon($0.icon),
                order: $0.sortOrder
            )
        }
        let assignments = articles.compactMap { article -> FolderSyncAssignment? in
            guard let path = article.telegraphPath, !path.isEmpty else { return nil }
            guard let folderId = article.folder?.id else { return nil }
            return FolderSyncAssignment(articleKey: path, folderId: folderId)
        }

        return FolderSyncConfig(
            version: 1,
            updatedAt: Date(),
            folders: folderSnapshots,
            assignments: assignments
        )
    }

    private func encodeFolderConfig(_ config: FolderSyncConfig) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(config)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private func decodeFolderConfig(_ text: String) throws -> FolderSyncConfig {
        let data = Data(text.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(FolderSyncConfig.self, from: data)
    }

    private func extractConfigText(from nodes: [TelegraphNode]) -> String? {
        for node in nodes {
            switch node {
            case .text(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            case .element(let element):
                if element.tag == "pre" || element.tag == "code" {
                    if let text = extractText(from: element.children) {
                        return text
                    }
                }
                if let text = extractText(from: element.children) {
                    return text
                }
            }
        }
        return nil
    }

    private func extractText(from nodes: [TelegraphNode]?) -> String? {
        guard let nodes else { return nil }
        var result = ""
        for node in nodes {
            switch node {
            case .text(let text):
                result += text
            case .element(let element):
                if let childText = extractText(from: element.children) {
                    result += childText
                }
            }
        }
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func resolveOrCreateConfigPage(
        accessToken: String,
        content: [TelegraphNode]
    ) async throws -> TelegraphConfigPageRef {
        if let existing = try await resolveConfigPage(accessToken: accessToken) {
            let page = try await TelegraphService.shared.editPage(
                accessToken: accessToken,
                path: existing.path,
                title: existing.title,
                content: content
            )
            return TelegraphConfigPageRef(path: page.path, url: page.url, title: existing.title)
        }

        let title = generateConfigTitle()
        let page = try await TelegraphService.shared.createPage(
            accessToken: accessToken,
            title: title,
            content: content
        )
        return TelegraphConfigPageRef(path: page.path, url: page.url, title: title)
    }

    private func resolveConfigPage(accessToken: String) async throws -> TelegraphConfigPageRef? {
        if let settings = settings,
           !settings.telegraphConfigPath.isEmpty {
            if !settings.telegraphConfigTitle.isEmpty {
                return TelegraphConfigPageRef(
                    path: settings.telegraphConfigPath,
                    url: settings.telegraphConfigUrl,
                    title: settings.telegraphConfigTitle
                )
            }

            let page = try await TelegraphService.shared.getPage(
                path: settings.telegraphConfigPath,
                returnContent: false
            )
            return TelegraphConfigPageRef(
                path: page.path,
                url: page.url,
                title: page.title
            )
        }

        if let discovered = try await locateConfigPage(accessToken: accessToken) {
            return discovered
        }

        return nil
    }

    private func ensureFolderConfigPageIfNeeded() async {
        guard let settings = settings, !settings.telegraphAccessToken.isEmpty else {
            return
        }

        if !settings.telegraphConfigPath.isEmpty {
            return
        }

        do {
            if let existing = try await resolveConfigPage(accessToken: settings.telegraphAccessToken) {
                settings.telegraphConfigPath = existing.path
                settings.telegraphConfigUrl = existing.url
                settings.telegraphConfigTitle = existing.title
                saveContext()
                return
            }

            let config = try buildFolderConfig()
            let configText = try encodeFolderConfig(config)
            let content: [TelegraphNode] = [
                .element(TelegraphNodeElement(tag: "pre", children: [.text(configText)]))
            ]

            let title = generateConfigTitle()
            let page = try await TelegraphService.shared.createPage(
                accessToken: settings.telegraphAccessToken,
                title: title,
                content: content
            )

            settings.telegraphConfigPath = page.path
            settings.telegraphConfigUrl = page.url
            settings.telegraphConfigTitle = title
            settings.telegraphConfigUpdatedAt = config.updatedAt
            saveContext()
        } catch {
            print("Failed to ensure config page: \(error)")
        }
    }

    private func locateConfigPage(accessToken: String) async throws -> TelegraphConfigPageRef? {
        let list = try await TelegraphService.shared.getPageList(
            accessToken: accessToken,
            limit: 200
        )

        if let page = list.pages.first(where: { $0.title.hasPrefix(configTitlePrefix) }) {
            return TelegraphConfigPageRef(path: page.path, url: page.url, title: page.title)
        }

        return nil
    }

    private func generateConfigTitle() -> String {
        "\(configTitlePrefix)\(randomToken(length: 24))"
    }

    private func randomToken(length: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        if status != errSecSuccess {
            return UUID().uuidString.replacingOccurrences(of: "-", with: "")
        }

        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func applyFolderConfig(_ config: FolderSyncConfig) throws {
        guard let modelContext = modelContext else {
            throw TelegraphError.notConfigured
        }

        let folderDescriptor = FetchDescriptor<ArticleFolder>()
        let existingFolders = try modelContext.fetch(folderDescriptor)

        var folderMap: [UUID: ArticleFolder] = [:]
        for (index, folderSnapshot) in config.folders.enumerated() {
            let order = folderSnapshot.order ?? index
            if let existing = existingFolders.first(where: { $0.id == folderSnapshot.id }) {
                existing.name = folderSnapshot.name
                existing.icon = folderSnapshot.icon ?? ""
                existing.sortOrder = order
                existing.updatedAt = Date()
                folderMap[existing.id] = existing
            } else {
                let folder = ArticleFolder(
                    id: folderSnapshot.id,
                    name: folderSnapshot.name,
                    icon: folderSnapshot.icon ?? "",
                    sortOrder: order
                )
                modelContext.insert(folder)
                folderMap[folder.id] = folder
            }
        }

        let assignments = Dictionary(uniqueKeysWithValues: config.assignments.map {
            ($0.articleKey, $0.folderId)
        })

        let articleDescriptor = FetchDescriptor<Article>()
        let articles = try modelContext.fetch(articleDescriptor)
        for article in articles {
            guard let path = article.telegraphPath, !path.isEmpty else { continue }
            if let folderId = assignments[path] {
                article.folder = folderMap[folderId]
            } else {
                article.folder = nil
            }
        }

        saveContext()
    }

    private func normalizedIcon(_ icon: String) -> String? {
        let trimmed = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return nil
        }
        return String(trimmed.prefix(1))
    }
    
    private func showError(message: String) {
        errorMessage = message
        showError = true
    }
    
    private func showSuccess(message: String) {
        successMessage = message
        showSuccess = true
    }

    private func applyUserConfig(_ config: UserConfig) throws {
        guard let modelContext = modelContext else { return }

        if settings == nil {
            let newSettings = AppSettings()
            modelContext.insert(newSettings)
            settings = newSettings
        }

        if let settings {
            settings.telegraphAccessToken = config.settings.telegraphAccessToken
            settings.telegraphShortName = config.settings.telegraphShortName
            settings.telegraphAuthorName = config.settings.telegraphAuthorName
            settings.telegraphAuthorURL = config.settings.telegraphAuthorURL
            settings.telegramBotToken = config.settings.telegramBotToken
            settings.telegraphConfigPath = config.settings.telegraphConfigPath
            settings.telegraphConfigUrl = config.settings.telegraphConfigUrl
            settings.telegraphConfigTitle = config.settings.telegraphConfigTitle
            settings.telegraphConfigUpdatedAt = config.settings.telegraphConfigUpdatedAt
            settings.appLanguageCode = config.settings.appLanguageCode ?? AppSettings.defaultLanguageCode
            settings.editorFontSize = config.settings.editorFontSize
            settings.showPreview = config.settings.showPreview
            settings.autoSave = config.settings.autoSave
            settings.autoSaveInterval = config.settings.autoSaveInterval

            if settings.telegraphAccessToken.isEmpty {
                try? KeychainService.shared.delete(key: KeychainService.Keys.telegraphAccessToken)
            } else {
                try? KeychainService.shared.save(
                    key: KeychainService.Keys.telegraphAccessToken,
                    value: settings.telegraphAccessToken
                )
            }
        }

        let existingModels = aiModels
        for model in existingModels {
            try? KeychainService.shared.delete(
                key: KeychainService.Keys.aiAPIKey(for: model.id)
            )
            modelContext.delete(model)
        }
        aiModels.removeAll()

        var importedModels: [AIModelConfig] = []
        for snapshot in config.aiModels {
            let model = AIModelConfig(
                id: snapshot.id,
                name: snapshot.name,
                modelIdentifier: snapshot.modelIdentifier,
                apiKey: snapshot.apiKey,
                baseURL: snapshot.baseURL,
                isDefault: snapshot.isDefault,
                createdAt: snapshot.createdAt
            )
            modelContext.insert(model)
            importedModels.append(model)

            if !snapshot.apiKey.isEmpty {
                try? KeychainService.shared.save(
                    key: KeychainService.Keys.aiAPIKey(for: model.id),
                    value: snapshot.apiKey
                )
            }
        }

        if importedModels.allSatisfy({ !$0.isDefault }), let first = importedModels.first {
            first.isDefault = true
        }

        aiModels = importedModels
        saveContext()
    }
}

private struct UserConfig: Codable {
    let version: Int
    let exportedAt: Date
    let settings: UserSettingsSnapshot
    let aiModels: [AIModelSnapshot]
}

private struct UserSettingsSnapshot: Codable {
    let telegraphAccessToken: String
    let telegraphShortName: String
    let telegraphAuthorName: String
    let telegraphAuthorURL: String
    let telegramBotToken: String
    let telegraphConfigPath: String
    let telegraphConfigUrl: String
    let telegraphConfigTitle: String
    let telegraphConfigUpdatedAt: Date?
    let appLanguageCode: String?
    let editorFontSize: Int
    let showPreview: Bool
    let autoSave: Bool
    let autoSaveInterval: Int

    init(from settings: AppSettings) {
        telegraphAccessToken = settings.telegraphAccessToken
        telegraphShortName = settings.telegraphShortName
        telegraphAuthorName = settings.telegraphAuthorName
        telegraphAuthorURL = settings.telegraphAuthorURL
        telegramBotToken = settings.telegramBotToken
        telegraphConfigPath = settings.telegraphConfigPath
        telegraphConfigUrl = settings.telegraphConfigUrl
        telegraphConfigTitle = settings.telegraphConfigTitle
        telegraphConfigUpdatedAt = settings.telegraphConfigUpdatedAt
        appLanguageCode = settings.appLanguageCode
        editorFontSize = settings.editorFontSize
        showPreview = settings.showPreview
        autoSave = settings.autoSave
        autoSaveInterval = settings.autoSaveInterval
    }
}

private struct AIModelSnapshot: Codable {
    let id: UUID
    let name: String
    let modelIdentifier: String
    let apiKey: String
    let baseURL: String
    let isDefault: Bool
    let createdAt: Date

    init(from model: AIModelConfig) {
        id = model.id
        name = model.name
        modelIdentifier = model.modelIdentifier
        apiKey = model.apiKey
        baseURL = model.baseURL
        isDefault = model.isDefault
        createdAt = model.createdAt
    }
}

private let configTitlePrefix = "TB_CFG_"

private struct TelegraphConfigPageRef {
    let path: String
    let url: String
    let title: String
}

private struct FolderSyncConfig: Codable {
    let version: Int
    let updatedAt: Date
    let folders: [FolderSyncFolder]
    let assignments: [FolderSyncAssignment]
}

private struct FolderSyncFolder: Codable {
    let id: UUID
    let name: String
    let icon: String?
    let order: Int?
}

private struct FolderSyncAssignment: Codable {
    let articleKey: String
    let folderId: UUID
}
