import SwiftUI
import AppKit

struct AboutView: View {
    @AppStorage("appLanguage") private var language: AppLanguage = .system
    @AppStorage("appTheme") private var theme: AppTheme = .system

    private var currentLocale: Locale { language.locale }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private let repoURL = URL(string: "https://github.com/WHYBBE/SwiftWhale")!
    private let licenseURL = URL(string: "https://github.com/WHYBBE/SwiftWhale/blob/main/LICENSE")!

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)

            Text("SwiftWhale")
                .font(.title)
                .fontWeight(.bold)

            Text("\(L("about.version", locale: currentLocale)) \(appVersion) (\(appBuild))")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(L("about.description", locale: currentLocale))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)

            Divider()
                .frame(maxWidth: 300)

            VStack(spacing: 10) {
                Link(destination: repoURL) {
                    Label("WHYBBE/SwiftWhale", systemImage: "globe")
                }
                Link(destination: licenseURL) {
                    Label("MIT", systemImage: "doc.text")
                }
            }

            Text("Copyright (c) 2026 0x574859")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(28)
        .frame(width: 380)
        .environment(\.locale, currentLocale)
        .preferredColorScheme(theme.colorScheme)
    }
}

enum AboutPanel {
    nonisolated(unsafe) private static var window: NSWindow?

    @MainActor
    static func show() {
        if let existing = window, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = AboutView()
        let hostingView = NSHostingView(rootView: rootView)
        let contentSize = hostingView.fittingSize
        let w = max(contentSize.width, 380)
        let h = max(contentSize.height, 360)

        let newWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: w, height: h),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newWindow.title = "About SwiftWhale"
        newWindow.titlebarAppearsTransparent = true
        newWindow.titleVisibility = .hidden
        newWindow.isMovableByWindowBackground = true
        newWindow.contentView = hostingView
        newWindow.center()
        newWindow.isReleasedWhenClosed = false
        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = newWindow
    }
}
