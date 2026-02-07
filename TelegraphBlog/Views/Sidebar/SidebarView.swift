//
//  SidebarView.swift
//  TelegraphBlog
//
//  Sidebar with article list
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SidebarView: View {
    @Bindable var viewModel: ArticleViewModel
    let unlockedArticleIds: Set<UUID>

    @State private var showFolderSheet = false
    @State private var folderSheetMode: FolderSheetMode = .create
    @State private var folderName = ""
    @State private var folderIcon = ""
    @State private var editingFolder: ArticleFolder?
    @State private var draggingFolderId: UUID?
    @State private var isDraggingOverFolderEnd = false
    @State private var selectedArticleIds: Set<UUID> = []
    @State private var hoveredCheckboxArticleId: UUID?
    @State private var hoveredArticleId: UUID?
    @State private var suppressNextRowTapArticleId: UUID?
    @State private var showBatchDeleteConfirmation = false
    @State private var isPerformingBatchAction = false
    @State private var isListLeftEdgeHovered = false
    @State private var isSelectionToolbarHovered = false
    @State private var pendingToolbarHideWorkItem: DispatchWorkItem?
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Articles")
                    .font(.headline)
                
                Spacer()
                
                Button(action: { viewModel.createNewArticle() }) {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help(Text("New Article"))
                
                Menu {
                    Button("Sync from Telegraph") {
                        Task {
                            await viewModel.syncFromTelegraph()
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .buttonStyle(.borderless)
                .menuStyle(.borderlessButton)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            // Search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search articles...", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                
                if !viewModel.searchText.isEmpty {
                    Button(action: { viewModel.searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.secondary.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            Divider()

            // Folder + Article List (single scroll)
            List {
                Section {
                    FolderListItem(
                        name: LocalizationManager.shared.localizedString("All Articles"),
                        count: viewModel.allArticlesCount,
                        systemImage: "tray.full",
                        icon: nil,
                        showsHandle: false
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        viewModel.selectedFolderId = nil
                    }
                    .listRowBackground(rowBackground(isSelected: viewModel.selectedFolderId == nil))

                    ForEach(viewModel.folders) { folder in
                        FolderListItem(
                            name: folder.displayName,
                            count: viewModel.folderCounts[folder.id] ?? 0,
                            systemImage: "folder",
                            icon: folder.displayIcon,
                            showsHandle: true
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewModel.selectedFolderId = folder.id
                        }
                        .listRowBackground(rowBackground(isSelected: viewModel.selectedFolderId == folder.id))
                        .onDrag {
                            draggingFolderId = folder.id
                            return NSItemProvider(object: folder.id.uuidString as NSString)
                        }
                        .onDrop(
                            of: [UTType.text],
                            delegate: FolderDropDelegate(
                                item: folder,
                                viewModel: viewModel,
                                draggingFolderId: $draggingFolderId
                            )
                        )
                        .contextMenu {
                            Button("Rename") {
                                startRenameFolder(folder)
                            }

                            Button("Delete", role: .destructive) {
                                viewModel.deleteFolder(folder)
                            }
                        }
                    }

                    FolderDropZone(isTargeted: $isDraggingOverFolderEnd) {
                        guard let draggingFolderId,
                              let fromIndex = viewModel.folders.firstIndex(where: { $0.id == draggingFolderId }) else {
                            return
                        }
                        viewModel.moveFolder(from: IndexSet(integer: fromIndex), to: viewModel.folders.count)
                        self.draggingFolderId = nil
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    HStack {
                        Text("Folders")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Spacer()

                        Button(action: startCreateFolder) {
                            Image(systemName: "folder.badge.plus")
                        }
                        .buttonStyle(.borderless)
                        .help(Text("New Folder"))
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                }

                Section {
                    SidebarDividerRow()
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                Section {
                    if viewModel.filteredArticles.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "doc.text")
                                .font(.largeTitle)
                                .foregroundStyle(.tertiary)

                            if viewModel.searchText.isEmpty {
                                if viewModel.selectedFolderId != nil {
                                    Text("No articles in this folder")
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("No articles yet")
                                        .foregroundStyle(.secondary)
                                }

                                Button("Create Article") {
                                    viewModel.createNewArticle()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            } else {
                                Text("No matching articles")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(viewModel.filteredArticles) { article in
                            ArticleListItem(
                                article: article,
                                isLocked: article.hasEncryptedContent
                                    && !unlockedArticleIds.contains(article.id),
                                isCheckboxVisible: isMultiSelecting
                                    || isListLeftEdgeHovered
                                    || hoveredArticleId == article.id
                                    || selectedArticleIds.contains(article.id)
                                    || hoveredCheckboxArticleId == article.id,
                                isChecked: selectedArticleIds.contains(article.id),
                                onLeftEdgeHoverChanged: { isHovering in
                                    DispatchQueue.main.async {
                                        guard !isMultiSelecting else { return }
                                        if isHovering {
                                            hoveredCheckboxArticleId = article.id
                                        } else if hoveredCheckboxArticleId == article.id {
                                            hoveredCheckboxArticleId = nil
                                        }
                                    }
                                },
                                onToggleCheckbox: {
                                    suppressNextRowTapArticleId = article.id
                                    toggleArticleSelection(article.id)
                                }
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if suppressNextRowTapArticleId == article.id {
                                    suppressNextRowTapArticleId = nil
                                    return
                                }

                                if isMultiSelecting {
                                    toggleArticleSelection(article.id)
                                    return
                                }

                                viewModel.normalizeEncryptionState(for: article)
                                viewModel.selectedArticle = article
                            }
                            .onHover { hovering in
                                DispatchQueue.main.async {
                                    guard !isMultiSelecting else { return }
                                    if hovering {
                                        hoveredArticleId = article.id
                                    } else if hoveredArticleId == article.id {
                                        hoveredArticleId = nil
                                    }
                                }
                            }
                            .listRowBackground(
                                rowBackground(isSelected: viewModel.selectedArticle?.id == article.id)
                            )
                            .contextMenu {
                                Button("Open") {
                                    viewModel.normalizeEncryptionState(for: article)
                                    viewModel.selectedArticle = article
                                }
                                
                                Divider()

                                let isLocked = article.hasEncryptedContent
                                    && !unlockedArticleIds.contains(article.id)

                                if article.hasEncryptedContent {
                                    Button("Unlock") {
                                        NotificationCenter.default.post(
                                            name: .encryptionRequest,
                                            object: nil,
                                            userInfo: [
                                                "articleId": article.id,
                                                "action": "unlock"
                                            ]
                                        )
                                    }

                                    if !isLocked {
                                        Button("Lock") {
                                            NotificationCenter.default.post(
                                                name: .encryptionRequest,
                                                object: nil,
                                                userInfo: [
                                                    "articleId": article.id,
                                                    "action": "lock"
                                                ]
                                            )
                                        }
                                    }

                                    Button("Decrypt") {
                                        NotificationCenter.default.post(
                                            name: .encryptionRequest,
                                            object: nil,
                                            userInfo: [
                                                "articleId": article.id,
                                                "action": "decrypt"
                                            ]
                                        )
                                    }
                                } else {
                                    Button("Encrypt") {
                                        NotificationCenter.default.post(
                                            name: .encryptionRequest,
                                            object: nil,
                                            userInfo: [
                                                "articleId": article.id,
                                                "action": "encrypt"
                                            ]
                                        )
                                    }
                                }
                                
                                Divider()
                                
                                if article.isPublished {
                                    Button("Copy Link") {
                                        viewModel.copyShareLink(article)
                                    }
                                    .disabled(isLocked)
                                }
                                
                                Button("Duplicate") {
                                    // TODO: Implement duplicate
                                }
                                .disabled(isLocked)

                                Menu("Move to Folder") {
                                    Button("No Folder") {
                                        viewModel.moveArticle(article, to: nil)
                                    }

                                    if !viewModel.folders.isEmpty {
                                        Divider()

                                        ForEach(viewModel.folders) { folder in
                                            let isCurrent = article.folder?.id == folder.id
                                            let label = folderLabel(folder)
                                            Button {
                                                viewModel.moveArticle(article, to: folder)
                                            } label: {
                                                if isCurrent {
                                                    Label(label, systemImage: "checkmark")
                                                } else {
                                                    Text(label)
                                                }
                                            }
                                        }
                                    }
                                }
                                .disabled(isLocked)
                                
                                Divider()
                                
                                Button("Delete", role: .destructive) {
                                    Task {
                                        await viewModel.deleteArticle(article)
                                    }
                                }
                                .disabled(isLocked)
                            }
                        }
                        .onDelete { offsets in
                            Task {
                                await viewModel.deleteArticles(at: offsets)
                            }
                        }
                    }
                }

                if viewModel.isLoading {
                    HStack {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("Loading...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.sidebar)
            .onChange(of: viewModel.filteredArticles.map(\.id)) { _, visibleIds in
                pruneArticleSelection(visibleIds: visibleIds)
            }
            .overlay(alignment: .leading) {
                Color.black.opacity(0.001)
                    .frame(width: 30)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        DispatchQueue.main.async {
                            handleLeftEdgeHoverChanged(hovering)
                        }
                    }
            }

            if isSelectionToolbarVisible {
                HStack(spacing: 10) {
                    Toggle(isOn: selectAllBinding) {
                        Text("Select All")
                            .font(.caption)
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .disabled(viewModel.filteredArticles.isEmpty || isPerformingBatchAction)

                    (Text("\(selectedArticleIds.count)") + Text(" selected"))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if hasLockedSelection {
                        Text("Unlock the article first")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }

                    Spacer()

                    Menu {
                        Button("No Folder") {
                            moveSelectedArticles(to: nil)
                        }

                        if !viewModel.folders.isEmpty {
                            Divider()

                            ForEach(viewModel.folders) { folder in
                                let label = folderLabel(folder)
                                Button(label) {
                                    moveSelectedArticles(to: folder)
                                }
                            }
                        }
                    } label: {
                        Label("Move to Folder", systemImage: "folder")
                    }
                    .disabled(isBatchActionDisabled)

                    Button(role: .destructive) {
                        showBatchDeleteConfirmation = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .disabled(isBatchActionDisabled)

                    Button("Cancel") {
                        clearSelection()
                    }
                    .disabled(isPerformingBatchAction)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.08))
                .onHover { hovering in
                    DispatchQueue.main.async {
                        handleSelectionToolbarHoverChanged(hovering)
                    }
                }
            }
            
            // Footer
            if viewModel.isLoading {
                HStack {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Loading...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            }
        }
        .frame(minWidth: 240, idealWidth: 280, maxWidth: 320, maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showFolderSheet) {
            FolderNameSheet(
                mode: folderSheetMode,
                name: $folderName,
                icon: $folderIcon,
                onCancel: { showFolderSheet = false },
                onSubmit: { name in
                    switch folderSheetMode {
                    case .create:
                        viewModel.createFolder(name: name, icon: folderIcon)
                    case .rename:
                        if let editingFolder {
                            viewModel.renameFolder(editingFolder, to: name, icon: folderIcon)
                        }
                    }
                    showFolderSheet = false
                }
            )
        }
        .confirmationDialog(
            "Delete Selected Articles",
            isPresented: $showBatchDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task {
                    await deleteSelectedArticles()
                }
            }
            .disabled(isBatchActionDisabled)

            Button("Cancel", role: .cancel) {}
        } message: {
            Text(batchDeleteMessage)
        }
        .onDisappear {
            pendingToolbarHideWorkItem?.cancel()
            pendingToolbarHideWorkItem = nil
        }
    }

    private func startCreateFolder() {
        folderSheetMode = .create
        folderName = ""
        folderIcon = ""
        editingFolder = nil
        showFolderSheet = true
    }

    private func startRenameFolder(_ folder: ArticleFolder) {
        folderSheetMode = .rename
        folderName = folder.displayName
        folderIcon = folder.displayIcon ?? ""
        editingFolder = folder
        showFolderSheet = true
    }

    private func folderLabel(_ folder: ArticleFolder) -> String {
        if let icon = folder.displayIcon {
            return "\(icon) \(folder.displayName)"
        }
        return folder.displayName
    }

    private func rowBackground(isSelected: Bool) -> Color {
        isSelected ? Color.accentColor.opacity(0.12) : Color.clear
    }

    private var isMultiSelecting: Bool {
        !selectedArticleIds.isEmpty
    }

    private var isSelectionToolbarVisible: Bool {
        isMultiSelecting
            || (!viewModel.filteredArticles.isEmpty
                && (isListLeftEdgeHovered || isSelectionToolbarHovered))
    }

    private var visibleArticleIds: Set<UUID> {
        Set(viewModel.filteredArticles.map(\.id))
    }

    private var isAllVisibleSelected: Bool {
        let visibleIds = visibleArticleIds
        return !visibleIds.isEmpty && selectedArticleIds.isSuperset(of: visibleIds)
    }

    private var selectAllBinding: Binding<Bool> {
        Binding(
            get: { isAllVisibleSelected },
            set: { shouldSelectAll in
                if shouldSelectAll {
                    selectAllVisibleArticles()
                } else {
                    clearSelection(keepListEdgeHover: true)
                }
            }
        )
    }

    private var selectedArticles: [Article] {
        viewModel.articles.filter { selectedArticleIds.contains($0.id) }
    }

    private var hasLockedSelection: Bool {
        selectedArticles.contains { article in
            article.hasEncryptedContent && !unlockedArticleIds.contains(article.id)
        }
    }

    private var isBatchActionDisabled: Bool {
        isPerformingBatchAction || selectedArticleIds.isEmpty || hasLockedSelection
    }

    private var batchDeleteMessage: String {
        let format = LocalizationManager.shared.localizedString(
            "Are you sure you want to delete %d selected article(s)? This cannot be undone."
        )
        return String(
            format: format,
            locale: Locale(identifier: LocalizationManager.shared.languageCode),
            selectedArticleIds.count
        )
    }

    private func toggleArticleSelection(_ articleId: UUID) {
        if selectedArticleIds.contains(articleId) {
            selectedArticleIds.remove(articleId)
        } else {
            selectedArticleIds.insert(articleId)
        }

        if selectedArticleIds.isEmpty {
            hoveredCheckboxArticleId = nil
            hoveredArticleId = nil
            isListLeftEdgeHovered = false
        }
    }

    private func moveSelectedArticles(to folder: ArticleFolder?) {
        guard !isBatchActionDisabled else { return }
        isPerformingBatchAction = true
        let ids = selectedArticleIds
        viewModel.moveArticles(with: ids, to: folder)
        clearSelection()
        isPerformingBatchAction = false
    }

    private func deleteSelectedArticles() async {
        guard !isBatchActionDisabled else { return }
        isPerformingBatchAction = true
        let ids = selectedArticleIds
        await viewModel.deleteArticles(with: ids)
        clearSelection()
        isPerformingBatchAction = false
    }

    private func selectAllVisibleArticles() {
        let ids = visibleArticleIds
        guard !ids.isEmpty else { return }
        selectedArticleIds = ids
        hoveredCheckboxArticleId = nil
        hoveredArticleId = nil
        suppressNextRowTapArticleId = nil
    }

    private func clearSelection(keepListEdgeHover: Bool = false) {
        pendingToolbarHideWorkItem?.cancel()
        selectedArticleIds.removeAll()
        hoveredCheckboxArticleId = nil
        hoveredArticleId = nil
        suppressNextRowTapArticleId = nil
        isSelectionToolbarHovered = false
        if !keepListEdgeHover {
            isListLeftEdgeHovered = false
        }
    }

    private func handleLeftEdgeHoverChanged(_ hovering: Bool) {
        guard !isMultiSelecting else { return }
        if hovering {
            pendingToolbarHideWorkItem?.cancel()
            isListLeftEdgeHovered = true
            return
        }
        scheduleToolbarHideIfNeeded()
    }

    private func handleSelectionToolbarHoverChanged(_ hovering: Bool) {
        guard !isMultiSelecting else { return }
        isSelectionToolbarHovered = hovering
        if hovering {
            pendingToolbarHideWorkItem?.cancel()
            isListLeftEdgeHovered = true
            return
        }
        scheduleToolbarHideIfNeeded()
    }

    private func scheduleToolbarHideIfNeeded() {
        pendingToolbarHideWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            if isMultiSelecting || isSelectionToolbarHovered {
                return
            }
            isListLeftEdgeHovered = false
            hoveredCheckboxArticleId = nil
        }
        pendingToolbarHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
    }

    private func pruneArticleSelection(visibleIds: [UUID]) {
        let visibleSet = Set(visibleIds)
        selectedArticleIds = selectedArticleIds.intersection(visibleSet)

        if let hoveredCheckboxArticleId, !visibleSet.contains(hoveredCheckboxArticleId) {
            self.hoveredCheckboxArticleId = nil
        }
        if let hoveredArticleId, !visibleSet.contains(hoveredArticleId) {
            self.hoveredArticleId = nil
        }
        if let suppressNextRowTapArticleId, !visibleSet.contains(suppressNextRowTapArticleId) {
            self.suppressNextRowTapArticleId = nil
        }
    }
}

enum FolderSheetMode {
    case create
    case rename

    var titleKey: LocalizedStringKey {
        switch self {
        case .create:
            return "New Folder"
        case .rename:
            return "Rename Folder"
        }
    }

    var actionTitleKey: LocalizedStringKey {
        switch self {
        case .create:
            return "Create"
        case .rename:
            return "Save"
        }
    }
}

struct FolderNameSheet: View {
    let mode: FolderSheetMode
    @Binding var name: String
    @Binding var icon: String
    let onCancel: () -> Void
    let onSubmit: (String) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(mode.titleKey)
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 8) {
                TextField("Folder Name", text: $name)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 8) {
                    TextField("Emoji", text: $icon)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .onChange(of: icon) { _, newValue in
                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            icon = trimmed.isEmpty ? "" : String(trimmed.prefix(1))
                        }

                    Button("Pick Emoji") {
                        NSApp.orderFrontCharacterPalette(nil)
                    }
                    .buttonStyle(.bordered)

                    Text("Optional")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()
                }
            }

            HStack {
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.bordered)

                Button(mode.actionTitleKey) {
                    onSubmit(name)
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 320)
    }
}

private struct FolderDropDelegate: DropDelegate {
    let item: ArticleFolder
    let viewModel: ArticleViewModel
    @Binding var draggingFolderId: UUID?

    func dropEntered(info: DropInfo) {
        guard let draggingFolderId,
              draggingFolderId != item.id,
              let fromIndex = viewModel.folders.firstIndex(where: { $0.id == draggingFolderId }),
              let toIndex = viewModel.folders.firstIndex(where: { $0.id == item.id }) else {
            return
        }

        if viewModel.folders[toIndex].id != draggingFolderId {
            let destination = toIndex > fromIndex ? toIndex + 1 : toIndex
            viewModel.previewMoveFolder(from: IndexSet(integer: fromIndex), to: destination)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingFolderId = nil
        viewModel.persistFolderOrder()
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal {
        DropProposal(operation: .move)
    }
}

private struct FolderDropZone: View {
    @Binding var isTargeted: Bool
    let onDropToEnd: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            if isTargeted {
                Rectangle()
                    .fill(Color.accentColor.opacity(0.6))
                    .frame(height: 2)
                    .padding(.leading, 36)
            }
        }
        .frame(height: 10)
        .onDrop(of: [UTType.text], isTargeted: $isTargeted) { _ in
            onDropToEnd()
            return true
        }
    }
}

private struct SidebarDividerRow: View {
    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(maxWidth: .infinity)
            .frame(height: 1)
    }
}

// MARK: - Article List Item

struct FolderListItem: View {
    let name: String
    let count: Int
    let systemImage: String
    let icon: String?
    let showsHandle: Bool

    var body: some View {
        HStack(spacing: 8) {
            if showsHandle {
                Image(systemName: "line.3.horizontal")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(width: 14, alignment: .leading)
            } else {
                Color.clear
                    .frame(width: 14)
            }

            if let icon, !icon.isEmpty {
                Text(icon)
                    .font(.system(size: 16))
                    .frame(width: 24, alignment: .center)
                    .fixedSize(horizontal: true, vertical: true)
            } else {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .center)
            }

            Text(name)
                .font(.subheadline)
                .lineLimit(1)

            Spacer()

            Text("\(count)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct ArticleListItem: View {
    let article: Article
    let isLocked: Bool
    let isCheckboxVisible: Bool
    let isChecked: Bool
    let onLeftEdgeHoverChanged: (Bool) -> Void
    let onToggleCheckbox: () -> Void
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ZStack {
                Color.black.opacity(0.001)

                Button(action: onToggleCheckbox) {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(isChecked ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .opacity(isCheckboxVisible ? 1 : 0)
                .allowsHitTesting(isCheckboxVisible)
                .scaleEffect(isCheckboxVisible ? 1 : 0.85)
            }
            .frame(width: 28, height: 18, alignment: .leading)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.18), value: isCheckboxVisible)
            .onHover(perform: onLeftEdgeHoverChanged)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Group {
                        if article.title.isEmpty {
                            Text("Untitled")
                        } else {
                            Text(article.title)
                        }
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                    Spacer()

                    if article.hasEncryptedContent {
                        Image(systemName: isLocked ? "lock.fill" : "lock.open")
                            .font(.caption2)
                            .foregroundColor(isLocked ? .secondary : .accentColor)
                    }

                    StatusBadge(status: article.status)
                }

                HStack {
                    Text(article.updatedAt.relativeFormatted)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if article.isPublished && article.views > 0 {
                        Text("•")
                            .foregroundStyle(.secondary)

                        Label("\(article.views)", systemImage: "eye")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if article.hasEncryptedContent {
                    Text("Encrypted")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                } else if !article.content.isEmpty {
                    Text(article.content.truncated(to: 60))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Status Badge

struct StatusBadge: View {
    let status: ArticleStatus
    
    var body: some View {
        Text(status.titleKey)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(backgroundColor)
            .foregroundStyle(foregroundColor)
            .cornerRadius(4)
    }
    
    private var backgroundColor: Color {
        switch status {
        case .published:
            return .green.opacity(0.2)
        case .modified:
            return .orange.opacity(0.2)
        case .draft:
            return .gray.opacity(0.2)
        }
    }
    
    private var foregroundColor: Color {
        switch status {
        case .published:
            return .green
        case .modified:
            return .orange
        case .draft:
            return .gray
        }
    }
}

private extension ArticleStatus {
    var titleKey: LocalizedStringKey {
        switch self {
        case .draft:
            return "Draft"
        case .modified:
            return "Modified"
        case .published:
            return "Published"
        }
    }
}

#Preview {
    SidebarView(viewModel: ArticleViewModel(), unlockedArticleIds: [])
        .frame(width: 280)
}
