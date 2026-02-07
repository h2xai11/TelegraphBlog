//
//  LocalizationManager.swift
//  TelegraphBlog
//
//  Lightweight localization helper for non-SwiftUI contexts
//

import Foundation

final class LocalizationManager {
    static let shared = LocalizationManager()

    private var bundle: Bundle

    var languageCode: String = AppSettings.defaultLanguageCode {
        didSet {
            bundle = Self.bundle(for: languageCode)
        }
    }

    private init() {
        bundle = Self.bundle(for: languageCode)
    }

    func localizedString(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    func localizedString(_ key: String, _ arguments: CVarArg...) -> String {
        let format = localizedString(key)
        return String(format: format, locale: Locale(identifier: languageCode), arguments: arguments)
    }

    private static func bundle(for languageCode: String) -> Bundle {
        guard let path = Bundle.main.path(forResource: languageCode, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return .main
        }
        return bundle
    }
}
