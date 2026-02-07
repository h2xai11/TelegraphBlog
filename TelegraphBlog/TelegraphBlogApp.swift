//
//  TelegraphBlogApp.swift
//  TelegraphBlog
//
//  A macOS native blogging app using Telegraph API
//

import SwiftUI
import SwiftData
import AppKit

@main
struct TelegraphBlogApp: App {
    let modelContainer: ModelContainer
    let folderSyncCoordinator: FolderSyncCoordinator
    
    init() {
        do {
            let schema = Schema([
                Article.self,
                ArticleFolder.self,
                AIModelConfig.self,
                AppSettings.self
            ])
            let modelConfiguration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false
            )
            modelContainer = try ModelContainer(
                for: schema,
                configurations: [modelConfiguration]
            )
            folderSyncCoordinator = FolderSyncCoordinator(modelContainer: modelContainer)

            if let appIconPath = Bundle.main.path(forResource: "AppIcon", ofType: "icns"),
               let appIcon = NSImage(contentsOfFile: appIconPath) {
                NSApplication.shared.applicationIconImage = appIcon
            }
        } catch {
            fatalError("Could not initialize ModelContainer: \(error)")
        }
    }
    
    var body: some Scene {
        WindowGroup {
            LocalizedRootView {
                ContentView()
            }
            .modelContainer(modelContainer)
        }
        .windowStyle(.automatic)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Article") {
                    NotificationCenter.default.post(name: .newArticle, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(after: .newItem) {
                Button("Save") {
                    NotificationCenter.default.post(name: .saveArticle, object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)
                
                Divider()
                
                Button("Import Articles...") {
                    NotificationCenter.default.post(name: .importArticles, object: nil)
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                
                Button("Export Articles...") {
                    NotificationCenter.default.post(name: .exportArticles, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }
        
        Settings {
            LocalizedRootView {
                SettingsView()
            }
            .modelContainer(modelContainer)
        }
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let newArticle = Notification.Name("newArticle")
    static let saveArticle = Notification.Name("saveArticle")
    static let importArticles = Notification.Name("importArticles")
    static let exportArticles = Notification.Name("exportArticles")
    static let encryptionRequest = Notification.Name("encryptionRequest")
    static let folderConfigDidChange = Notification.Name("folderConfigDidChange")
    static let folderListDidChange = Notification.Name("folderListDidChange")
}
