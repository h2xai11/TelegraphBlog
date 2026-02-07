//
//  EditorViewModel.swift
//  TelegraphBlog
//
//  ViewModel for the article editor
//

import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CryptoKit

@MainActor
@Observable
final class EditorViewModel {
    // MARK: - Properties
    
    var title: String = ""
    var content: String = ""
    var selectedText: String = ""
    var selectedRange: NSRange?
    var showPreview: Bool = true
    var isUploading: Bool = false
    var uploadProgress: Double = 0
    var errorMessage: String?
    var showError: Bool = false
    
    private var lastSavedContent: String = ""
    
    private var currentArticle: Article?
    private var autoSaveTimer: Timer?
    private var onSave: ((Article) -> Void)?
    private var unlockedKeys: [UUID: SymmetricKey] = [:]
    
    // MARK: - Computed Properties
    
    var wordCount: Int {
        content.wordCount
    }
    
    var readingTime: Int {
        content.readingTime
    }

    var isContentLocked: Bool {
        guard let article = currentArticle else { return false }
        return article.hasEncryptedContent && unlockedKeys[article.id] == nil
    }

    var hasEncryptedContent: Bool {
        currentArticle?.hasEncryptedContent ?? false
    }

    var unlockedArticleIds: Set<UUID> {
        Set(unlockedKeys.keys)
    }
    
    var hasUnsavedChanges: Bool {
        guard let article = currentArticle else { return false }
        if article.hasEncryptedContent {
            return article.title != title || lastSavedContent != content
        }
        return article.title != title || article.content != content
    }

    var hasContent: Bool {
        if let article = currentArticle, article.hasEncryptedContent {
            return article.encryptedContent != nil
        }
        return !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    // MARK: - Setup
    
    func configure(article: Article?, onSave: @escaping (Article) -> Void) {
        self.currentArticle = article
        self.onSave = onSave
        
        if let article = article {
            self.title = article.title
            loadContent(from: article)
        } else {
            self.title = ""
            self.content = ""
            lastSavedContent = ""
        }
        
        startAutoSave()
    }
    
    func updateArticle(_ article: Article?) {
        // Save current article first if there are changes
        if hasUnsavedChanges {
            saveCurrentArticle()
        }
        
        self.currentArticle = article

        if let article = article {
            self.title = article.title
            loadContent(from: article)
        } else {
            self.title = ""
            self.content = ""
            lastSavedContent = ""
        }
    }

    func ensureCurrentArticle(_ article: Article) {
        if currentArticle?.id == article.id {
            return
        }
        updateArticle(article)
    }
    
    // MARK: - Saving
    
    func saveCurrentArticle() {
        guard let article = currentArticle else { return }
        guard hasUnsavedChanges else { return }
        
        article.title = title

        if article.hasEncryptedContent {
            guard let key = unlockedKeys[article.id] else {
                return
            }
            guard let salt = article.encryptionSalt
                ?? EncryptionService.extractSalt(from: article.encryptedContent ?? Data()) else {
                return
            }
            do {
                let ciphertext = try EncryptionService.encrypt(plaintext: content, key: key)
                let payload = EncryptionService.buildPayload(salt: salt, ciphertext: ciphertext)
                article.encryptedContent = payload
                article.content = ""
                lastSavedContent = content
            } catch {
                showError(message: "Failed to encrypt: \(error.localizedDescription)")
                return
            }
        } else {
            article.content = content
            lastSavedContent = content
        }

        article.updatedAt = Date()
        
        onSave?(article)
    }
    
    private func startAutoSave() {
        autoSaveTimer?.invalidate()
        autoSaveTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.hasUnsavedChanges else { return }
                self.saveCurrentArticle()
            }
        }
    }
    
    // MARK: - Media Upload
    
    func uploadImage() async -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        
        guard panel.runModal() == .OK,
              let url = panel.url else {
            return nil
        }
        
        return await uploadFile(url: url)
    }
    
    func uploadVideo() async -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .video]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        
        guard panel.runModal() == .OK,
              let url = panel.url else {
            return nil
        }
        
        return await uploadFile(url: url)
    }
    
    private func uploadFile(url: URL) async -> String? {
        isUploading = true
        uploadProgress = 0

        let didStartAccessing = url.startAccessingSecurityScopedResource()
        
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
            isUploading = false
            uploadProgress = 0
        }
        
        do {
            let payload = try prepareUploadPayload(for: url)
            
            uploadProgress = 0.3
            
            let resultURL = try await CatboxService.shared.uploadFile(
                data: payload.data,
                filename: payload.filename,
                mimeType: payload.mimeType
            )
            
            uploadProgress = 1.0
            
            return resultURL
            
        } catch {
            showError(message: "Upload failed: \(error.localizedDescription)")
            return nil
        }
    }
    
    private func mimeType(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        
        switch ext {
        case "jpg", "jpeg":
            return "image/jpeg"
        case "png":
            return "image/png"
        case "gif":
            return "image/gif"
        case "webp":
            return "image/webp"
        case "mp4":
            return "video/mp4"
        case "mov":
            return "video/quicktime"
        case "webm":
            return "video/webm"
        default:
            return "application/octet-stream"
        }
    }
    
    // MARK: - Text Insertion
    
    func insertText(_ text: String) {
        if let range = selectedRange, isValid(range: range) {
            let nsContent = content as NSString
            content = nsContent.replacingCharacters(in: range, with: text)
        } else {
            content += text
        }
    }
    
    func insertImage(url: String, alt: String = "") {
        let markdown = "\n![\(alt)](\(url))\n"
        let original = content
        insertText(markdown)
        if !content.contains(url) {
            content = original + markdown
        }
    }
    
    func insertVideo(url: String) {
        // Telegraph uses iframe for videos
        let markdown = "\n[Video](\(url))\n"
        insertText(markdown)
    }
    
    func insertLink(title: String, url: String) {
        let markdown = "[\(title)](\(url))"
        insertText(markdown)
    }
    
    // MARK: - Formatting
    
    func applyBold() {
        wrapSelection(with: "**")
    }
    
    func applyItalic() {
        wrapSelection(with: "*")
    }
    
    func applyCode() {
        wrapSelection(with: "`")
    }
    
    func applyStrikethrough() {
        wrapSelection(with: "~~")
    }
    
    func insertHeading(level: Int) {
        let prefix = String(repeating: "#", count: level) + " "
        insertAtLineStart(prefix)
    }
    
    func insertBulletList() {
        insertAtLineStart("- ")
    }
    
    func insertNumberedList() {
        insertAtLineStart("1. ")
    }
    
    func insertQuote() {
        insertAtLineStart("> ")
    }
    
    func insertCodeBlock() {
        insertText("\n```\n\n```\n")
    }
    
    func insertHorizontalRule() {
        insertText("\n---\n")
    }

    func openEmojiPicker() {
        NSApp.orderFrontCharacterPalette(nil)
    }
    
    private func wrapSelection(with wrapper: String) {
        if !selectedText.isEmpty {
            let wrapped = "\(wrapper)\(selectedText)\(wrapper)"
            insertText(wrapped)
        } else {
            insertText("\(wrapper)\(wrapper)")
        }
    }
    
    private func insertAtLineStart(_ prefix: String) {
        if let range = selectedRange, isValid(range: range) {
            let nsContent = content as NSString
            // Find the start of the current line
            let lineRange = nsContent.lineRange(for: range)
            let lineContent = nsContent.substring(with: lineRange)
            let newLine = prefix + lineContent.trimmingCharacters(in: .newlines)
            content = nsContent.replacingCharacters(in: lineRange, with: newLine + "\n")
        } else {
            insertText("\n" + prefix)
        }
    }

    private func isValid(range: NSRange) -> Bool {
        let length = content.utf16.count
        return range.location >= 0 && range.length >= 0 && range.location + range.length <= length
    }
    
    // MARK: - Cleanup
    
    func cleanup() {
        autoSaveTimer?.invalidate()
        autoSaveTimer = nil
    }

    private func showError(message: String) {
        errorMessage = message
        showError = true
    }

    func encryptCurrentArticle(password: String, confirm: String) -> String? {
        guard let article = currentArticle else {
            return "No article selected"
        }
        guard !password.isEmpty else {
            return "Password cannot be empty"
        }
        guard password == confirm else {
            return "Passwords do not match"
        }
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Cannot encrypt empty content"
        }

        do {
            let salt = try EncryptionService.generateSalt()
            let key = EncryptionService.deriveKey(password: password, salt: salt)
            let ciphertext = try EncryptionService.encrypt(plaintext: content, key: key)
            let payload = EncryptionService.buildPayload(salt: salt, ciphertext: ciphertext)

            article.isEncrypted = true
            article.encryptionSalt = salt
            article.encryptedContent = payload
            article.content = ""
            article.updatedAt = Date()
            if article.isPublished {
                article.needsSync = true
            }

            unlockedKeys.removeValue(forKey: article.id)
            content = ""
            lastSavedContent = ""

            onSave?(article)
            return nil
        } catch {
            return "Failed to encrypt: \(error.localizedDescription)"
        }
    }

    func unlockCurrentArticle(password: String) -> String? {
        guard let article = currentArticle else {
            return "No article selected"
        }
        guard article.hasEncryptedContent else {
            return nil
        }
        guard let payload = article.encryptedContent else {
            return "Encrypted content is missing"
        }
        let storedSalt = article.encryptionSalt ?? EncryptionService.extractSalt(from: payload)
        guard let storedSalt else {
            return "Missing encryption salt"
        }

        do {
            let key = EncryptionService.deriveKey(password: password, salt: storedSalt)
            let plaintext = try EncryptionService.decryptPayload(payload, password: password)

            if article.encryptionSalt == nil {
                article.encryptionSalt = storedSalt
            }

            unlockedKeys[article.id] = key
            content = plaintext
            lastSavedContent = plaintext
            return nil
        } catch {
            return "Invalid password"
        }
    }

    func decryptCurrentArticle(password: String) -> String? {
        guard let article = currentArticle else {
            return "No article selected"
        }
        guard article.hasEncryptedContent else {
            return nil
        }
        guard let payload = article.encryptedContent else {
            return "Encrypted content is missing"
        }

        do {
            let plaintext = try EncryptionService.decryptPayload(payload, password: password)
            article.isEncrypted = false
            article.encryptedContent = nil
            article.encryptionSalt = nil
            article.content = plaintext
            article.updatedAt = Date()
            if article.isPublished {
                article.needsSync = true
            }

            unlockedKeys.removeValue(forKey: article.id)
            content = plaintext
            lastSavedContent = plaintext

            onSave?(article)
            return nil
        } catch {
            return "Invalid password"
        }
    }

    func lockCurrentArticle() {
        guard let article = currentArticle, article.hasEncryptedContent else { return }
        guard let key = unlockedKeys[article.id] else {
            showError(message: "Unlock the article first")
            return
        }
        guard let salt = article.encryptionSalt
            ?? EncryptionService.extractSalt(from: article.encryptedContent ?? Data()) else {
            showError(message: "Missing encryption salt")
            return
        }

        do {
            let ciphertext = try EncryptionService.encrypt(plaintext: content, key: key)
            let payload = EncryptionService.buildPayload(salt: salt, ciphertext: ciphertext)
            article.encryptedContent = payload
            article.content = ""
            article.updatedAt = Date()
            if article.isPublished {
                article.needsSync = true
            }

            unlockedKeys.removeValue(forKey: article.id)
            content = ""
            lastSavedContent = ""

            onSave?(article)
        } catch {
            showError(message: "Failed to lock: \(error.localizedDescription)")
        }
    }

    private func loadContent(from article: Article) {
        if article.encryptedContent != nil && !article.isEncrypted {
            article.isEncrypted = true
        }
        if article.hasEncryptedContent, let encrypted = article.encryptedContent {
            if let key = unlockedKeys[article.id],
               let ciphertext = EncryptionService.extractCiphertext(from: encrypted) {
                do {
                    let decrypted = try EncryptionService.decrypt(ciphertext: ciphertext, key: key)
                    content = decrypted
                    lastSavedContent = decrypted
                } catch {
                    content = ""
                    lastSavedContent = ""
                }
            } else {
                content = ""
                lastSavedContent = ""
            }
        } else {
            content = article.content
            lastSavedContent = article.content
        }
    }

    private struct UploadPayload {
        let data: Data
        let filename: String
        let mimeType: String
    }

    private func prepareUploadPayload(for url: URL) throws -> UploadPayload {
        guard url.isFileURL else {
            throw UploadError.unsupportedURL
        }

        let maxBytes = 20 * 1024 * 1024
        let ext = url.pathExtension.lowercased()
        let baseName = url.deletingPathExtension().lastPathComponent

        if isSupportedVideoExtension(ext) {
            let data = try Data(contentsOf: url)
            guard data.count <= maxBytes else {
                throw UploadError.fileTooLarge(maxBytes: maxBytes)
            }
            return UploadPayload(
                data: data,
                filename: sanitizeFilename("\(baseName).\(ext)"),
                mimeType: mimeType(for: url)
            )
        }

        if isSupportedImageExtension(ext) {
            let data = try Data(contentsOf: url)
            if data.count <= maxBytes {
                return UploadPayload(
                    data: data,
                    filename: sanitizeFilename("\(baseName).\(ext)"),
                    mimeType: mimeType(for: url)
                )
            }
            if let compressed = compressImageData(data: data, maxBytes: maxBytes) {
                return UploadPayload(
                    data: compressed,
                    filename: sanitizeFilename("\(baseName).jpg"),
                    mimeType: "image/jpeg"
                )
            }
            throw UploadError.fileTooLarge(maxBytes: maxBytes)
        }

        if isImageType(url) {
            guard let image = NSImage(contentsOf: url) else {
                throw UploadError.invalidImage
            }
            if let jpegData = jpegData(from: image, maxBytes: maxBytes) {
                return UploadPayload(
                    data: jpegData,
                    filename: sanitizeFilename("\(baseName).jpg"),
                    mimeType: "image/jpeg"
                )
            }
            throw UploadError.fileTooLarge(maxBytes: maxBytes)
        }

        throw UploadError.unsupportedFileType
    }

    private func isSupportedImageExtension(_ ext: String) -> Bool {
        ["jpg", "jpeg", "png", "gif"].contains(ext)
    }

    private func isSupportedVideoExtension(_ ext: String) -> Bool {
        ["mp4", "mov", "webm"].contains(ext)
    }

    private func isImageType(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }

    private func jpegData(from image: NSImage, maxBytes: Int) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else {
            return nil
        }

        var quality: CGFloat = 0.9
        while quality >= 0.4 {
            if let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality]),
               data.count <= maxBytes {
                return data
            }
            quality -= 0.1
        }

        return nil
    }

    private func compressImageData(data: Data, maxBytes: Int) -> Data? {
        guard let image = NSImage(data: data) else { return nil }
        return jpegData(from: image, maxBytes: maxBytes)
    }

    private func sanitizeFilename(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let cleaned = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let result = String(cleaned)
        return result.isEmpty ? "upload.jpg" : result
    }
}

private enum UploadError: LocalizedError {
    case unsupportedURL
    case unsupportedFileType
    case invalidImage
    case fileTooLarge(maxBytes: Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedURL:
            return "Unsupported file URL"
        case .unsupportedFileType:
            return "Unsupported file type. Use JPG, PNG, GIF, or MP4"
        case .invalidImage:
            return "Unable to read image data"
        case .fileTooLarge(let maxBytes):
            let maxMB = Double(maxBytes) / (1024 * 1024)
            return String(format: "File is too large (max %.0fMB)", maxMB)
        }
    }
}
