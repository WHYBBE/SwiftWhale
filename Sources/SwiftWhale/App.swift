import SwiftUI

@main
struct SwiftWhaleApp: App {
    @State private var appState = AppState()
    @AppStorage("appTheme") private var theme: AppTheme = .system
    @AppStorage("appLanguage") private var language: AppLanguage = .system

    private var currentLocale: Locale {
        language.locale
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, currentLocale)
                .preferredColorScheme(theme.colorScheme)
                .onAppear {
                    NSApplication.shared.setActivationPolicy(.regular)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    AppSettings.applyTheme(theme)
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1100, height: 700)
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .appInfo) {
                Button("About SwiftWhale") {
                    AboutPanel.show()
                }
            }
        }

        Settings {
            SettingsView()
                .environment(\.locale, currentLocale)
        }
    }
}
