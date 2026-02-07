//
//  AppSettings.swift
//  TelegraphBlog
//
//  Application settings stored in SwiftData
//

import Foundation
import SwiftData

@Model
final class AppSettings {
    static let defaultLanguageCode = "en"
    var id: UUID
    
    // Telegraph Account
    var telegraphAccessToken: String
    var telegraphShortName: String
    var telegraphAuthorName: String
    var telegraphAuthorURL: String

    // Telegram Bot (unused)
    var telegramBotToken: String = ""
    
    // Folder Sync (Telegraph config page)
    var telegraphConfigPath: String = ""
    var telegraphConfigUrl: String = ""
    var telegraphConfigTitle: String = ""
    var telegraphConfigUpdatedAt: Date? = nil

    // App Language
    var appLanguageCode: String?
    
    // Editor Settings
    var editorFontSize: Int
    var showPreview: Bool
    var autoSave: Bool
    var autoSaveInterval: Int  // seconds
    
    init(
        id: UUID = UUID(),
        telegraphAccessToken: String = "",
        telegraphShortName: String = "",
        telegraphAuthorName: String = "",
        telegraphAuthorURL: String = "",
        telegramBotToken: String = "",
        telegraphConfigPath: String = "",
        telegraphConfigUrl: String = "",
        telegraphConfigTitle: String = "",
        telegraphConfigUpdatedAt: Date? = nil,
        appLanguageCode: String? = AppSettings.defaultLanguageCode,
        editorFontSize: Int = 14,
        showPreview: Bool = true,
        autoSave: Bool = true,
        autoSaveInterval: Int = 30
    ) {
        self.id = id
        self.telegraphAccessToken = telegraphAccessToken
        self.telegraphShortName = telegraphShortName
        self.telegraphAuthorName = telegraphAuthorName
        self.telegraphAuthorURL = telegraphAuthorURL
        self.telegramBotToken = telegramBotToken
        self.telegraphConfigPath = telegraphConfigPath
        self.telegraphConfigUrl = telegraphConfigUrl
        self.telegraphConfigTitle = telegraphConfigTitle
        self.telegraphConfigUpdatedAt = telegraphConfigUpdatedAt
        self.appLanguageCode = appLanguageCode
        self.editorFontSize = editorFontSize
        self.showPreview = showPreview
        self.autoSave = autoSave
        self.autoSaveInterval = autoSaveInterval
    }
    
    var hasValidTelegraphAccount: Bool {
        !telegraphAccessToken.isEmpty
    }
}
