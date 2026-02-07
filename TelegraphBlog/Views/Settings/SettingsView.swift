//
//  SettingsView.swift
//  TelegraphBlog
//
//  Application settings view
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = SettingsViewModel()
    @State private var selectedTab = SettingsTab.account
    
    var body: some View {
        TabView(selection: $selectedTab) {
            AccountSettingsView(viewModel: viewModel)
                .tabItem {
                    Label("Account", systemImage: "person.circle")
                }
                .tag(SettingsTab.account)
            
            AISettingsView(viewModel: viewModel)
                .tabItem {
                    Label("AI Models", systemImage: "cpu")
                }
                .tag(SettingsTab.ai)
            
            EditorSettingsView(viewModel: viewModel)
                .tabItem {
                    Label("Editor", systemImage: "pencil")
                }
                .tag(SettingsTab.editor)
        }
        .frame(width: 550, height: 450)
        .onAppear {
            viewModel.configure(modelContext: modelContext)
        }
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(viewModel.errorMessage ?? "Unknown error"))
        }
        .alert("Success", isPresented: $viewModel.showSuccess) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(viewModel.successMessage ?? "Operation completed"))
        }
    }
}

enum SettingsTab {
    case account
    case ai
    case editor
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case chinese = "zh-Hans"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .english:
            return "English"
        case .chinese:
            return "中文"
        }
    }
}

// MARK: - Account Settings

struct AccountSettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    
    @State private var shortName = ""
    @State private var authorName = ""
    @State private var authorURL = ""
    @State private var showCreateAccount = false

    var body: some View {
        Form {
            Section("Telegraph Account") {
                if let settings = viewModel.settings, settings.hasValidTelegraphAccount {
                    LabeledContent("Account Name") {
                        Text(settings.telegraphShortName)
                    }
                    
                    LabeledContent("Articles") {
                        Text("\(viewModel.accountInfo?.pageCount ?? 0)")
                    }
                    
                    TextField("Author Name", text: Binding(
                        get: { viewModel.settings?.telegraphAuthorName ?? "" },
                        set: { viewModel.settings?.telegraphAuthorName = $0 }
                    ))
                    
                    TextField("Author URL", text: Binding(
                        get: { viewModel.settings?.telegraphAuthorURL ?? "" },
                        set: { viewModel.settings?.telegraphAuthorURL = $0 }
                    ))
                    
                    HStack {
                        Button("Update Account") {
                            Task {
                                await viewModel.updateAccountInfo()
                            }
                        }
                        
                        Button("Regenerate Token") {
                            Task {
                                await viewModel.revokeAndRegenerateToken()
                            }
                        }
                        .foregroundStyle(.orange)
                    }
                } else {
                    Text("No Telegraph account configured")
                        .foregroundStyle(.secondary)
                    
                    Button("Create Account") {
                        showCreateAccount = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            
            Section("User Configuration") {
                HStack(spacing: 12) {
                    Button("Import Config") {
                        viewModel.importUserConfig()
                    }

                    Button("Export Config") {
                        viewModel.exportUserConfig()
                    }
                }

                Text("Config includes access tokens and API keys. Store it securely.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Folder Sync (Telegraph)") {
                if let url = viewModel.settings?.telegraphConfigUrl, !url.isEmpty {
                    LabeledContent("Config Page") {
                        Text(url)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                } else {
                    Text("No config page yet")
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Last Updated") {
                    if let updatedAt = viewModel.settings?.telegraphConfigUpdatedAt {
                        Text(updatedAt.fullFormatted)
                    } else {
                        Text("Never")
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 12) {
                    Button("Push Folders") {
                        Task {
                            await viewModel.pushFolderConfig()
                        }
                    }
                    .disabled(!(viewModel.settings?.hasValidTelegraphAccount ?? false))

                    Button("Pull Folders") {
                        Task {
                            await viewModel.pullFolderConfig()
                        }
                    }
                    .disabled(!(viewModel.settings?.hasValidTelegraphAccount ?? false))

                    Button("Copy Config URL") {
                        viewModel.copyFolderConfigUrl()
                    }
                    .disabled((viewModel.settings?.telegraphConfigUrl ?? "").isEmpty)

                    Button("Regenerate Config Page") {
                        Task {
                            await viewModel.regenerateFolderConfigPage()
                        }
                    }
                    .disabled(!(viewModel.settings?.hasValidTelegraphAccount ?? false))

                    if viewModel.isSyncing {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                Text("Conflict strategy: Pull applies only when remote is newer or equal; Push always overwrites remote.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("Only published articles are synced. Drafts stay local.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section {
                Button("Save Settings") {
                    viewModel.saveSettings()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
        .padding()
        .sheet(isPresented: $showCreateAccount) {
            CreateAccountSheet(viewModel: viewModel)
        }
        .task {
            await viewModel.loadAccountInfo()
        }
    }
}

// MARK: - Create Account Sheet

struct CreateAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: SettingsViewModel
    
    @State private var shortName = ""
    @State private var authorName = ""
    @State private var authorURL = ""
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Create Telegraph Account")
                .font(.title2)
                .fontWeight(.semibold)
            
            Form {
                TextField("Account Name", text: $shortName)
                    .help(Text("A name to help you remember this account (1-32 characters)"))
                
                TextField("Author Name (optional)", text: $authorName)
                    .help(Text("Default author name for your articles"))
                
                TextField("Author URL (optional)", text: $authorURL)
                    .help(Text("Link to your profile or website"))
            }
            .formStyle(.grouped)
            
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                
                Button("Create") {
                    Task {
                        await viewModel.createTelegraphAccount(
                            shortName: shortName,
                            authorName: authorName,
                            authorURL: authorURL
                        )
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(shortName.isEmpty || viewModel.isCreatingAccount)
            }
        }
        .padding(24)
        .frame(width: 400)
    }
}

// MARK: - AI Settings

struct AISettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    
    @State private var showAddModel = false
    @State private var editingModel: AIModelConfig?
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Configured AI Models")
                    .font(.headline)
                
                Spacer()
                
                Button(action: { showAddModel = true }) {
                    Label("Add Model", systemImage: "plus")
                }
            }
            .padding()
            
            Divider()
            
            if viewModel.aiModels.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "cpu")
                        .font(.system(size: 48))
                        .foregroundStyle(.tertiary)
                    
                    Text("No AI Models Configured")
                        .font(.headline)
                    
                    Text("Add an AI model to enable the AI writing assistant")
                        .foregroundStyle(.secondary)
                    
                    Button("Add Model") {
                        showAddModel = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(viewModel.aiModels) { model in
                        AIModelRow(
                            model: model,
                            isDefault: model.isDefault,
                            onSetDefault: {
                                viewModel.setDefaultAIModel(model)
                            },
                            onEdit: {
                                editingModel = model
                            },
                            onDelete: {
                                viewModel.deleteAIModel(model)
                            }
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showAddModel) {
            AIModelEditSheet(viewModel: viewModel, model: nil)
        }
        .sheet(item: $editingModel) { model in
            AIModelEditSheet(viewModel: viewModel, model: model)
        }
    }
}

// MARK: - AI Model Row

struct AIModelRow: View {
    let model: AIModelConfig
    let isDefault: Bool
    let onSetDefault: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(model.name)
                        .fontWeight(.medium)
                    
                    if isDefault {
                        Text("Default")
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.2))
                            .cornerRadius(4)
                    }
                }
                
                Text(model.modelIdentifier)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Text(model.baseURL)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            
            Spacer()
            
            HStack(spacing: 8) {
                if !isDefault {
                    Button("Set Default") {
                        onSetDefault()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.borderless)
                
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - AI Model Edit Sheet

struct AIModelEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: SettingsViewModel
    let model: AIModelConfig?
    
    @State private var name = ""
    @State private var modelId = ""
    @State private var apiKey = ""
    @State private var baseURL = "https://api.openai.com/v1"
    
    var isEditing: Bool { model != nil }
    
    var body: some View {
        VStack(spacing: 20) {
            Text(isEditing ? "Edit AI Model" : "Add AI Model")
                .font(.title2)
                .fontWeight(.semibold)
            
            Form {
                TextField("Display Name", text: $name)
                    .help(Text("A friendly name for this model (e.g., 'GPT-4')"))
                
                TextField("Model ID", text: $modelId)
                    .help(Text("The model identifier (e.g., 'gpt-4', 'claude-3-opus')"))
                
                SecureField("API Key", text: $apiKey)
                    .help(Text("Your API key for this service"))
                
                TextField("Base URL", text: $baseURL)
                    .help(Text("API endpoint (e.g., 'https://api.openai.com/v1')"))
                
                // Presets
                Section("Quick Presets") {
                    HStack {
                        Button("OpenAI") {
                            baseURL = "https://api.openai.com/v1"
                            if name.isEmpty { name = "OpenAI GPT" }
                            if modelId.isEmpty { modelId = "gpt-4" }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("Claude") {
                            baseURL = "https://api.anthropic.com/v1"
                            if name.isEmpty { name = "Claude" }
                            if modelId.isEmpty { modelId = "claude-3-opus-20240229" }
                        }
                        .buttonStyle(.bordered)
                        
                        Button("OpenRouter") {
                            baseURL = "https://openrouter.ai/api/v1"
                            if name.isEmpty { name = "OpenRouter" }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .formStyle(.grouped)
            
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                
                Button(isEditing ? "Update" : "Add") {
                    if let model = model {
                        model.name = name
                        model.modelIdentifier = modelId
                        model.apiKey = apiKey
                        model.baseURL = baseURL
                        viewModel.updateAIModel(model)
                    } else {
                        viewModel.addAIModel(
                            name: name,
                            modelId: modelId,
                            apiKey: apiKey,
                            baseURL: baseURL
                        )
                    }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.isEmpty || modelId.isEmpty || apiKey.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 450)
        .onAppear {
            if let model = model {
                name = model.name
                modelId = model.modelIdentifier
                apiKey = model.apiKey
                baseURL = model.baseURL
            }
        }
    }
}

// MARK: - Editor Settings

struct EditorSettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    
    var body: some View {
        Form {
            Section("Language") {
                Picker("App Language", selection: Binding(
                    get: { viewModel.settings?.appLanguageCode ?? AppSettings.defaultLanguageCode },
                    set: { viewModel.settings?.appLanguageCode = $0 }
                )) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language.rawValue)
                    }
                }
            }

            Section("Editor") {
                Picker("Font Size", selection: Binding(
                    get: { viewModel.settings?.editorFontSize ?? 14 },
                    set: { viewModel.settings?.editorFontSize = $0 }
                )) {
                    ForEach([12, 14, 16, 18, 20], id: \.self) { size in
                        Text("\(size)pt").tag(size)
                    }
                }
                
                Toggle("Show Preview by Default", isOn: Binding(
                    get: { viewModel.settings?.showPreview ?? true },
                    set: { viewModel.settings?.showPreview = $0 }
                ))
            }
            
            Section("Auto Save") {
                Toggle("Enable Auto Save", isOn: Binding(
                    get: { viewModel.settings?.autoSave ?? true },
                    set: { viewModel.settings?.autoSave = $0 }
                ))
                
                if viewModel.settings?.autoSave ?? true {
                    Picker("Save Interval", selection: Binding(
                        get: { viewModel.settings?.autoSaveInterval ?? 30 },
                        set: { viewModel.settings?.autoSaveInterval = $0 }
                    )) {
                        Text("15 seconds").tag(15)
                        Text("30 seconds").tag(30)
                        Text("1 minute").tag(60)
                        Text("2 minutes").tag(120)
                    }
                }
            }
            
            Section {
                Button("Save Settings") {
                    viewModel.saveSettings()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: [Article.self, ArticleFolder.self, AIModelConfig.self, AppSettings.self])
}
