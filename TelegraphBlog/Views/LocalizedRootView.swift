//
//  LocalizedRootView.swift
//  TelegraphBlog
//
//  Applies app-selected locale to SwiftUI hierarchy
//

import SwiftUI
import SwiftData

struct LocalizedRootView<Content: View>: View {
    @Query private var settings: [AppSettings]
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.locale, Locale(identifier: currentLanguageCode))
            .onAppear {
                LocalizationManager.shared.languageCode = currentLanguageCode
            }
            .onChange(of: currentLanguageCode) { _, newValue in
                LocalizationManager.shared.languageCode = newValue
            }
    }

    private var currentLanguageCode: String {
        settings.first?.appLanguageCode ?? AppSettings.defaultLanguageCode
    }
}
