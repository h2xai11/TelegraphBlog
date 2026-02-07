//
//  ContentView.swift
//  TelegraphBlog
//
//  Main content view with sidebar and editor
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    
    @State private var articleViewModel = ArticleViewModel()
    @State private var editorViewModel = EditorViewModel()
    @State private var aiViewModel = AIAssistantViewModel()
    
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var showAIPanel: Bool = false
    @State private var showImportSheet: Bool = false
    @State private var showExportSheet: Bool = false
    @State private var showEncryptionSheet: Bool = false
    @State private var encryptionAction: EncryptionAction = .encrypt
    @State private var encryptionError: String?
    
    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                viewModel: articleViewModel,
                unlockedArticleIds: editorViewModel.unlockedArticleIds
            )
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 320)
        } detail: {
            if let article = articleViewModel.selectedArticle {
                EditorView(
                    article: article,
                    viewModel: editorViewModel,
                    aiViewModel: aiViewModel,
                    showAIPanel: $showAIPanel,
                    onPublish: {
                        Task {
                            await articleViewModel.publishArticle(article)
                        }
                    },
                    onDelete: {
                        Task {
                            await articleViewModel.deleteArticle(article)
                        }
                    },
                    onShare: {
                        articleViewModel.copyShareLink(article)
                    },
                    onToggleEncryption: { isEncrypted, isLocked in
                        editorViewModel.ensureCurrentArticle(article)

                        if !article.hasEncryptedContent,
                           let payload = EncryptionService.parsePayload(article.content) {
                            article.encryptedContent = payload
                            article.encryptionSalt = EncryptionService.extractSalt(from: payload)
                            article.isEncrypted = true
                            article.content = ""
                            articleViewModel.saveArticle(article)
                        }

                        if isEncrypted {
                            if isLocked {
                                encryptionAction = .unlock
                                encryptionError = nil
                                showEncryptionSheet = true
                            } else {
                                editorViewModel.lockCurrentArticle()
                                if article.isPublished {
                                    Task {
                                        await articleViewModel.publishArticle(article)
                                    }
                                }
                            }
                        } else {
                            encryptionAction = .encrypt
                            encryptionError = nil
                            showEncryptionSheet = true
                        }
                    }
                )
            } else {
                EmptyEditorView {
                    articleViewModel.createNewArticle()
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            articleViewModel.configure(modelContext: modelContext)
            editorViewModel.configure(article: nil) { article in
                articleViewModel.saveArticle(article)
            }
            aiViewModel.configure(modelContext: modelContext)
        }
        .onChange(of: articleViewModel.selectedArticle) { _, newValue in
            editorViewModel.updateArticle(newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: .newArticle)) { _ in
            articleViewModel.createNewArticle()
        }
        .onReceive(NotificationCenter.default.publisher(for: .saveArticle)) { _ in
            editorViewModel.saveCurrentArticle()
        }
        .onReceive(NotificationCenter.default.publisher(for: .importArticles)) { _ in
            showImportSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .exportArticles)) { _ in
            showExportSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .folderConfigDidChange)) { _ in
            articleViewModel.fetchFolders()
            articleViewModel.fetchArticles()
        }
        .onReceive(NotificationCenter.default.publisher(for: .encryptionRequest)) { notification in
            guard let actionRaw = notification.userInfo?["action"] as? String else {
                return
            }

            if actionRaw == "lock" {
                guard let articleId = notification.userInfo?["articleId"] as? UUID,
                      let article = articleViewModel.articles.first(where: { $0.id == articleId }) else {
                    return
                }
                articleViewModel.selectedArticle = article
                editorViewModel.ensureCurrentArticle(article)
                editorViewModel.lockCurrentArticle()
                if article.isPublished {
                    Task {
                        await articleViewModel.publishArticle(article)
                    }
                }
                return
            }

            guard let action = EncryptionAction(rawValue: actionRaw) else {
                return
            }
            if let articleId = notification.userInfo?["articleId"] as? UUID,
               let article = articleViewModel.articles.first(where: { $0.id == articleId }) {
                articleViewModel.selectedArticle = article
            }
            encryptionAction = action
            encryptionError = nil
            showEncryptionSheet = true
        }
        .sheet(isPresented: $showImportSheet) {
            ImportView(viewModel: articleViewModel)
        }
        .sheet(isPresented: $showExportSheet) {
            ExportView(articles: articleViewModel.articles)
        }
        .sheet(isPresented: $showEncryptionSheet) {
            EncryptionPasswordSheet(
                action: encryptionAction,
                errorMessage: encryptionError,
                onSubmit: { password, confirm in
                    let error: String?
                    switch encryptionAction {
                    case .encrypt:
                        error = editorViewModel.encryptCurrentArticle(password: password, confirm: confirm)
                    case .unlock:
                        error = editorViewModel.unlockCurrentArticle(password: password)
                    case .decrypt:
                        error = editorViewModel.decryptCurrentArticle(password: password)
                    }

                    if let error {
                        encryptionError = error
                    } else {
                        showEncryptionSheet = false

                        if encryptionAction != .unlock,
                           let article = articleViewModel.selectedArticle,
                           article.isPublished {
                            Task {
                                await articleViewModel.publishArticle(article)
                            }
                        }
                    }
                },
                onCancel: {
                    showEncryptionSheet = false
                }
            )
        }
        .alert("Error", isPresented: $articleViewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(articleViewModel.errorMessage ?? "Unknown error"))
        }
        .alert("Success", isPresented: $articleViewModel.showSuccess) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(articleViewModel.successMessage ?? "Operation completed"))
        }
    }
}

// MARK: - Empty Editor View

struct EmptyEditorView: View {
    let onCreate: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.text")
                .font(.system(size: 64))
                .foregroundStyle(.tertiary)
            
            Text("No Article Selected")
                .font(.title2)
                .foregroundStyle(.secondary)
            
            Text("Select an article from the sidebar or create a new one")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
            
            Button(action: onCreate) {
                Label("New Article", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("n", modifiers: .command)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum EncryptionAction: String {
    case encrypt
    case unlock
    case decrypt

    var titleKey: LocalizedStringKey {
        switch self {
        case .encrypt:
            return "Encrypt Article"
        case .unlock:
            return "Unlock Article"
        case .decrypt:
            return "Decrypt Article"
        }
    }

    var actionLabelKey: LocalizedStringKey {
        switch self {
        case .encrypt:
            return "Encrypt"
        case .unlock:
            return "Unlock"
        case .decrypt:
            return "Decrypt"
        }
    }

    var requiresConfirm: Bool {
        self == .encrypt
    }
}

struct EncryptionPasswordSheet: View {
    let action: EncryptionAction
    let errorMessage: String?
    let onSubmit: (String, String) -> Void
    let onCancel: () -> Void

    @State private var password = ""
    @State private var confirm = ""

    var body: some View {
        VStack(spacing: 16) {
            Text(action.titleKey)
                .font(.title2)
                .fontWeight(.semibold)

            SecureField("Password", text: $password)

            if action.requiresConfirm {
                SecureField("Confirm Password", text: $confirm)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.bordered)

                Button(action.actionLabelKey) {
                    onSubmit(password, confirm)
                }
                .buttonStyle(.borderedProminent)
                .disabled(password.isEmpty || (action.requiresConfirm && confirm.isEmpty))
            }
        }
        .padding(24)
        .frame(width: 360)
    }
}

// MARK: - Import View

struct ImportView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: ArticleViewModel
    
    @State private var isImporting = false
    @State private var importedCount = 0
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Import Articles")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("Import Markdown files or a ZIP archive containing Markdown files")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            HStack(spacing: 16) {
                Button("Import Markdown Files") {
                    importMarkdownFiles()
                }
                .buttonStyle(.bordered)
                
                Button("Import ZIP Archive") {
                    importZipFile()
                }
                .buttonStyle(.bordered)
            }
            
            if isImporting {
                ProgressView()
            }
            
            if importedCount > 0 {
                Text(LocalizationManager.shared.localizedString(
                    "Successfully imported %d article(s)",
                    importedCount
                ))
                    .foregroundStyle(.green)
            }
            
            if let error = errorMessage {
                Text(error)
                    .foregroundStyle(.red)
            }
            
            Button("Close") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(40)
        .frame(width: 400)
    }
    
    private func importMarkdownFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md")!]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        
        guard panel.runModal() == .OK else { return }
        
        isImporting = true
        importedCount = 0
        errorMessage = nil
        let urls = panel.urls
        
        Task.detached {
            var count = 0
            var errorText: String?

            for url in urls {
                do {
                    _ = try ImportExportService.shared.importFromMarkdown(url: url)
                    // Create article from imported data
                    // viewModel.createArticleFromImport(...)
                    count += 1
                } catch {
                    errorText = error.localizedDescription
                }
            }

            let countResult = count
            let errorResult = errorText
            await MainActor.run {
                importedCount = countResult
                errorMessage = errorResult
                isImporting = false
                viewModel.fetchArticles()
            }
        }
    }
    
    private func importZipFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        
        guard panel.runModal() == .OK, let url = panel.url else { return }
        
        isImporting = true
        importedCount = 0
        errorMessage = nil
        let fileURL = url
        
        Task.detached {
            var count = 0
            var errorText: String?

            do {
                let articles = try ImportExportService.shared.importFromZip(url: fileURL)
                count = articles.count
            } catch {
                errorText = error.localizedDescription
            }

            let countResult = count
            let errorResult = errorText
            await MainActor.run {
                importedCount = countResult
                errorMessage = errorResult
                isImporting = false
                viewModel.fetchArticles()
            }
        }
    }
}

// MARK: - Export View

struct ExportView: View {
    @Environment(\.dismiss) private var dismiss
    let articles: [Article]
    
    @State private var selectedArticles: Set<UUID> = []
    @State private var selectAll = false
    @State private var isExporting = false
    
    var body: some View {
        VStack(spacing: 16) {
            Text("Export Articles")
                .font(.title2)
                .fontWeight(.semibold)
            
            Toggle("Select All", isOn: $selectAll)
                .onChange(of: selectAll) { _, newValue in
                    if newValue {
                        selectedArticles = Set(articles.map { $0.id })
                    } else {
                        selectedArticles.removeAll()
                    }
                }
            
            List(articles, id: \.id, selection: $selectedArticles) { article in
                HStack {
                    Image(systemName: selectedArticles.contains(article.id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selectedArticles.contains(article.id) ? .blue : .secondary)
                    
                    VStack(alignment: .leading) {
                        Group {
                            if article.title.isEmpty {
                                Text("Untitled")
                            } else {
                                Text(article.title)
                            }
                        }
                        .fontWeight(.medium)
                        Text(article.updatedAt.shortFormatted)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if selectedArticles.contains(article.id) {
                        selectedArticles.remove(article.id)
                    } else {
                        selectedArticles.insert(article.id)
                    }
                }
            }
            .frame(height: 300)
            
            HStack {
                (Text("\(selectedArticles.count)") + Text(" selected"))
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                
                Button("Export as ZIP") {
                    exportArticles()
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedArticles.isEmpty || isExporting)
            }
        }
        .padding(24)
        .frame(width: 500, height: 500)
    }
    
    private func exportArticles() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "articles_export.zip"
        
        guard panel.runModal() == .OK, let url = panel.url else { return }
        
        isExporting = true
        
        let selectedList = articles.filter { selectedArticles.contains($0.id) }
        let destination = url
        
        Task.detached {
            do {
                try ImportExportService.shared.exportToZip(articles: selectedList, to: destination)
                await MainActor.run {
                    dismiss()
                }
            } catch {
                print("Export failed: \(error)")
            }

            await MainActor.run {
                isExporting = false
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Article.self, ArticleFolder.self, AIModelConfig.self, AppSettings.self])
}
