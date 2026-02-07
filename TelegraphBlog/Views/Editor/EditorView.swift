//
//  EditorView.swift
//  TelegraphBlog
//
//  Main editor view with markdown editing and preview
//

import SwiftUI

struct EditorView: View {
    let article: Article
    @Bindable var viewModel: EditorViewModel
    @Bindable var aiViewModel: AIAssistantViewModel
    @Binding var showAIPanel: Bool
    
    let onPublish: () -> Void
    let onDelete: () -> Void
    let onShare: () -> Void
    let onToggleEncryption: (Bool, Bool) -> Void
    
    @State private var showDeleteConfirmation = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            EditorToolbar(
                viewModel: viewModel,
                isPublished: article.isPublished,
                hasURL: article.telegraphURL != nil,
                isEncrypted: viewModel.hasEncryptedContent,
                isLocked: viewModel.isContentLocked,
                onPublish: onPublish,
                onShare: onShare,
                onDelete: { showDeleteConfirmation = true },
                onToggleEncryption: onToggleEncryption,
                onUploadImage: {
                    Task {
                        if let url = await viewModel.uploadImage() {
                            viewModel.insertImage(url: url)
                        }
                    }
                },
                onUploadVideo: {
                    Task {
                        if let url = await viewModel.uploadVideo() {
                            viewModel.insertVideo(url: url)
                        }
                    }
                }
            )
            
            Divider()
            
            // Title
            TextField("Article Title", text: $viewModel.title)
                .textFieldStyle(.plain)
                .font(.title)
                .fontWeight(.bold)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 8)
                .disabled(viewModel.isContentLocked)
            
            Divider()
                .padding(.horizontal, 24)
            
            // Editor Content
            Group {
                if viewModel.showPreview {
                    if viewModel.isContentLocked {
                        GeometryReader { proxy in
                            let halfWidth = proxy.size.width / 2

                            HStack(spacing: 0) {
                                MarkdownEditorView(
                                    content: $viewModel.content,
                                    selectedText: $viewModel.selectedText,
                                    selectedRange: $viewModel.selectedRange,
                                    showAIPanel: $showAIPanel,
                                    isEditable: Binding(
                                        get: { !viewModel.isContentLocked },
                                        set: { _ in }
                                    ),
                                    isLocked: Binding(
                                        get: { viewModel.isContentLocked },
                                        set: { _ in }
                                    )
                                )
                                .frame(width: halfWidth)
                                .frame(maxHeight: .infinity)

                                Divider()

                                MarkdownPreviewView(content: viewModel.content)
                                    .frame(width: halfWidth)
                                    .frame(maxHeight: .infinity)
                            }
                        }
                    } else {
                        HSplitView {
                            MarkdownEditorView(
                                content: $viewModel.content,
                                selectedText: $viewModel.selectedText,
                                selectedRange: $viewModel.selectedRange,
                                showAIPanel: $showAIPanel,
                                isEditable: Binding(
                                    get: { !viewModel.isContentLocked },
                                    set: { _ in }
                                ),
                                isLocked: Binding(
                                    get: { viewModel.isContentLocked },
                                    set: { _ in }
                                )
                            )
                            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)

                            MarkdownPreviewView(content: viewModel.content)
                                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                } else {
                    MarkdownEditorView(
                        content: $viewModel.content,
                        selectedText: $viewModel.selectedText,
                        selectedRange: $viewModel.selectedRange,
                        showAIPanel: $showAIPanel,
                        isEditable: Binding(
                            get: { !viewModel.isContentLocked },
                            set: { _ in }
                        ),
                        isLocked: Binding(
                            get: { viewModel.isContentLocked },
                            set: { _ in }
                        )
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .allowsHitTesting(!viewModel.isContentLocked)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if viewModel.isContentLocked {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text("Encrypted content")
                            .font(.headline)
                        Text("Click the lock button to unlock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .background(.thinMaterial)
                    .cornerRadius(12)
                }
            }
            
            // Status Bar
            HStack {
                Text("\(viewModel.wordCount)") + Text(" words")
                Text("•")
                Text("\(viewModel.readingTime)") + Text(" min read")
                
                Spacer()
                
                if viewModel.hasUnsavedChanges {
                    Label("Unsaved changes", systemImage: "circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                
                Toggle("Preview", isOn: $viewModel.showPreview)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(viewModel.isContentLocked)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.secondary.opacity(0.05))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showAIPanel) {
            AIAssistantPanel(
                viewModel: aiViewModel,
                content: viewModel.selectedText.isEmpty ? viewModel.content : viewModel.selectedText,
                onInsert: { text in
                    viewModel.insertText(text)
                    showAIPanel = false
                }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiFunction)) { notification in
            if viewModel.isContentLocked { return }
            guard let function = notification.object as? AIFunction else { return }
            aiViewModel.selectedFunction = function
            aiViewModel.clear()
            showAIPanel = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiAssistantOpen)) { _ in
            if viewModel.isContentLocked { return }
            aiViewModel.clear()
            showAIPanel = true
        }
        .confirmationDialog(
            "Delete Article",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to delete this article? This cannot be undone.")
        }
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(viewModel.errorMessage ?? "Unknown error"))
        }
        .overlay {
            if viewModel.isUploading {
                UploadProgressOverlay(progress: viewModel.uploadProgress)
            }
        }
    }
}

// MARK: - Upload Progress Overlay

struct UploadProgressOverlay: View {
    let progress: Double
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
            
            VStack(spacing: 16) {
                ProgressView(value: progress)
                    .progressViewStyle(.circular)
                
                Text("Uploading...")
                    .font(.headline)
                
                Text("\(Int(progress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

// MARK: - Editor Toolbar

struct EditorToolbar: View {
    @Bindable var viewModel: EditorViewModel
    let isPublished: Bool
    let hasURL: Bool
    let isEncrypted: Bool
    let isLocked: Bool
    
    let onPublish: () -> Void
    let onShare: () -> Void
    let onDelete: () -> Void
    let onToggleEncryption: (Bool, Bool) -> Void
    let onUploadImage: () -> Void
    let onUploadVideo: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Formatting buttons
            Group {
                Button(action: viewModel.applyBold) {
                    Image(systemName: "bold")
                }
                .help(Text("Bold (⌘B)"))
                
                Button(action: viewModel.applyItalic) {
                    Image(systemName: "italic")
                }
                .help(Text("Italic (⌘I)"))
                
                Button(action: viewModel.applyCode) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                }
                .help(Text("Code"))
                
                Button(action: viewModel.applyStrikethrough) {
                    Image(systemName: "strikethrough")
                }
                .help(Text("Strikethrough"))
            }
            .buttonStyle(.borderless)
            .disabled(isLocked)
            
            Divider()
                .frame(height: 20)
            
            // Structure buttons
            Group {
                Menu {
                    Button("Heading 1") { viewModel.insertHeading(level: 1) }
                    Button("Heading 2") { viewModel.insertHeading(level: 2) }
                    Button("Heading 3") { viewModel.insertHeading(level: 3) }
                    Button("Heading 4") { viewModel.insertHeading(level: 4) }
                } label: {
                    Image(systemName: "textformat.size")
                }
                .menuStyle(.borderlessButton)
                
                Button(action: viewModel.insertBulletList) {
                    Image(systemName: "list.bullet")
                }
                .help(Text("Bullet List"))
                
                Button(action: viewModel.insertNumberedList) {
                    Image(systemName: "list.number")
                }
                .help(Text("Numbered List"))
                
                Button(action: viewModel.insertQuote) {
                    Image(systemName: "text.quote")
                }
                .help(Text("Quote"))
                
                Button(action: viewModel.insertCodeBlock) {
                    Image(systemName: "curlybraces")
                }
                .help(Text("Code Block"))
            }
            .buttonStyle(.borderless)
            .disabled(isLocked)
            
            Divider()
                .frame(height: 20)
            
            // Media buttons
            Group {
                Button(action: onUploadImage) {
                    Image(systemName: "photo")
                }
                .help(Text("Upload Image"))
                
                Button(action: onUploadVideo) {
                    Image(systemName: "video")
                }
                .help(Text("Upload Video"))

                Button(action: viewModel.openEmojiPicker) {
                    Image(systemName: "face.smiling")
                }
                .help(Text("Emoji"))
            }
            .buttonStyle(.borderless)
            .disabled(isLocked)
            
            Spacer()
            
            // Action buttons
            if hasURL {
                Button(action: onShare) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .disabled(isLocked)
            }
            
            Button(action: {
                viewModel.saveCurrentArticle()
                onPublish()
            }) {
                Label(isPublished ? "Update" : "Publish", systemImage: "paperplane.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.hasContent || isLocked)

            Button(action: {
                onToggleEncryption(isEncrypted, isLocked)
            }) {
                Image(systemName: isEncrypted ? (isLocked ? "lock.fill" : "lock.open") : "lock.open")
                    .foregroundColor(isLocked ? .primary : .accentColor)
            }
            .buttonStyle(.bordered)
            .help(Text(isEncrypted ? (isLocked ? "Unlock" : "Lock") : "Encrypt this article"))
            
            Menu {
                Button("Delete Article", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .disabled(isLocked)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

#Preview {
    EditorView(
        article: Article(title: "Test", content: "Hello world"),
        viewModel: EditorViewModel(),
        aiViewModel: AIAssistantViewModel(),
        showAIPanel: .constant(false),
        onPublish: {},
        onDelete: {},
        onShare: {},
        onToggleEncryption: { _, _ in }
    )
}
