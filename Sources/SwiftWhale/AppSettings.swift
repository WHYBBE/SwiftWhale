import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var localizationKey: String {
        switch self {
        case .system: "theme.system"
        case .light: "theme.light"
        case .dark: "theme.dark"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    static func currentFromDefaults() -> AppTheme {
        AppTheme(rawValue: UserDefaults.standard.string(forKey: "appTheme") ?? "") ?? .system
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case en = "en"
    case zhHans = "zh-Hans"

    var id: String { rawValue }

    var localizationKey: String {
        switch self {
        case .system: "lang.system"
        case .en: "lang.en"
        case .zhHans: "lang.zh_hans"
        }
    }

    var localeIdentifier: String? {
        switch self {
        case .system: nil
        case .en: "en"
        case .zhHans: "zh-Hans"
        }
    }

    var locale: Locale {
        if let id = localeIdentifier {
            Locale(identifier: id)
        } else {
            Locale.current
        }
    }
}

@MainActor
struct AppSettings {
    static func applyTheme(_ theme: AppTheme) {
        NSApp.appearance = theme.nsAppearance
    }
}
