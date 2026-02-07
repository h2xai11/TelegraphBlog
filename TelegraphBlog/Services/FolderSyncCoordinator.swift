//
//  FolderSyncCoordinator.swift
//  TelegraphBlog
//
//  Keeps folder config synced to Telegraph config page
//

import Foundation
import SwiftData

@MainActor
final class FolderSyncCoordinator {
    private let viewModel = SettingsViewModel()
    private var observer: Any?
    private var isSyncing = false
    private var needsSync = false
    private var pendingTask: Task<Void, Never>?
    private let debounceNanoseconds: UInt64 = 1_000_000_000

    init(modelContainer: ModelContainer) {
        viewModel.configure(modelContext: modelContainer.mainContext)

        observer = NotificationCenter.default.addObserver(
            forName: .folderListDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleSync()
            }
        }
    }

    private func scheduleSync() {
        if isSyncing {
            needsSync = true
            return
        }

        pendingTask?.cancel()
        pendingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.debounceNanoseconds)
            await self.pushNow()
        }
    }

    private func pushNow() async {
        isSyncing = true
        defer {
            isSyncing = false
            if needsSync {
                needsSync = false
                scheduleSync()
            }
        }

        await viewModel.pushFolderConfig(silent: true)
    }
}
