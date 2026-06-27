import SwiftUI

func L(_ key: String, locale: Locale? = nil) -> String {
    let bundle = Bundle.module
    if let locale {
        let localeId = locale.identifier
        for localization in bundle.localizations {
            if localization.lowercased() == localeId.lowercased()
                || localeId.lowercased().hasPrefix(localization.lowercased())
                || localization.lowercased().hasPrefix(localeId.lowercased()) {
                if let lprojPath = bundle.path(forResource: localization, ofType: "lproj"),
                   let lprojBundle = Bundle(path: lprojPath) {
                    let result = lprojBundle.localizedString(forKey: key, value: nil, table: "Localizable")
                    if result != key { return result }
                }
            }
        }
    }
    return bundle.localizedString(forKey: key, value: key, table: "Localizable")
}

struct LocalizedText: View {
    let key: String
    @Environment(\.locale) var locale

    init(_ key: String) {
        self.key = key
    }

    var body: some View {
        Text(L(key, locale: locale))
    }
}
