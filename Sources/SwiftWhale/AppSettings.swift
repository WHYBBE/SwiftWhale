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

    static var defaultTerminal: String {
        get { UserDefaults.standard.string(forKey: "defaultTerminal") ?? "Terminal" }
        set { UserDefaults.standard.set(newValue, forKey: "defaultTerminal") }
    }

    static var defaultTerminalPath: String {
        get { UserDefaults.standard.string(forKey: "defaultTerminalPath") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "defaultTerminalPath") }
    }

    struct DefaultExecConfig: Codable {
        var command: String
        var asRoot: Bool
        var user: String
        var workdir: String
        var envVars: String
    }

    static var defaultExecConfig: DefaultExecConfig {
        get {
            if let data = UserDefaults.standard.data(forKey: "defaultExecConfig"),
               let config = try? JSONDecoder().decode(DefaultExecConfig.self, from: data) {
                return config
            }
            return DefaultExecConfig(command: "", asRoot: false, user: "", workdir: "", envVars: "")
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: "defaultExecConfig")
            }
        }
    }

    static func defaultShellCommand() -> String {
        ""
    }

    struct TerminalApp: Identifiable, Hashable {
        let name: String
        let path: String
        var id: String { path }
    }

    static func scanTerminalApps() -> [TerminalApp] {
        let topDirs = ["/Applications", "/System/Applications",
                    NSHomeDirectory() + "/Applications"]
        let knownBundleIds: Set<String> = [
            "com.apple.Terminal",
            "com.googlecode.iterm2",
            "com.todesktop.230313mzl4w4u92",  // Warp
            "com.neovide.neovide",
            "com.mitchellh.ghostty",
            "io.alacritty",
            "com.github.wez.wezterm",
            "org.kitty",
            "com.exafunction.windsurf",
        ]
        var results: [TerminalApp] = []
        var seen = Set<String>()

        var dirs: [String] = []
        for dir in topDirs {
            dirs.append(dir)
            if let subItems = try? FileManager.default.contentsOfDirectory(atPath: dir) {
                for sub in subItems {
                    let subPath = dir + "/" + sub
                    var isDir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: subPath, isDirectory: &isDir), isDir.boolValue {
                        dirs.append(subPath)
                    }
                }
            }
        }

        for dir in dirs {
            let fm = FileManager.default
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let appPath = dir + "/" + item
                let bundleURL = URL(fileURLWithPath: appPath)
                guard let bundle = Bundle(url: bundleURL) else { continue }
                let bundleId = bundle.bundleIdentifier ?? ""
                let name = (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? item.replacingOccurrences(of: ".app", with: "")

                let isTerminal = knownBundleIds.contains(bundleId)
                    || name.lowercased().contains("terminal")
                    || name.lowercased().contains("iterm")
                    || name.lowercased().contains("warp")
                    || name.lowercased().contains("ghostty")
                    || name.lowercased().contains("alacritty")
                    || name.lowercased().contains("wezterm")
                    || name.lowercased().contains("kitty")

                if isTerminal && !seen.contains(bundleId) {
                    seen.insert(bundleId)
                    results.append(TerminalApp(name: name, path: appPath))
                }
            }
        }
        return results.sorted(by: { $0.name < $1.name })
    }

    static func openInTerminal(command: String, keepOpen: Bool = false) -> (success: Bool, error: String?) {
        let fullCommand = keepOpen ? command + "; exec \(ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/sh") -li" : command
        let terminalName = defaultTerminal
        let terminalPath = defaultTerminalPath

        let appName: String
        let bundleId: String
        if !terminalPath.isEmpty {
            if let bundle = Bundle(path: terminalPath) {
                appName = (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? terminalName
                bundleId = bundle.bundleIdentifier ?? ""
            } else {
                return (false, "Terminal not found at: \(terminalPath)")
            }
        } else {
            appName = terminalName
            bundleId = ""
        }

        let escapedCmd = fullCommand.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let lowerName = appName.lowercased()

        if appName == "iTerm" || appName == "iTerm2" {
            let appleScript = """
            tell application "\(appName)"
                activate
                tell current window
                    create tab with default profile
                    tell current session of current tab
                        write text "\(escapedCmd)"
                    end tell
                end tell
            end tell
            """
            return runAppleScript(appleScript)
        } else if appName == "Terminal" {
            let appleScript = """
            tell application "Terminal"
                activate
                do script "\(escapedCmd)"
            end tell
            """
            return runAppleScript(appleScript)
        } else if lowerName.contains("kitty") {
            return runCLITerminal(executable: "kitty", appPath: terminalPath, command: fullCommand)
        } else if lowerName.contains("alacritty") {
            return runCLITerminal(executable: "alacritty", appPath: terminalPath, command: fullCommand)
        } else if lowerName.contains("wezterm") {
            return runCLITerminal(executable: "wezterm", appPath: terminalPath, command: fullCommand)
        } else if lowerName.contains("ghostty") || lowerName.contains("warp") {
            let appleScript = """
            tell application "\(appName)"
                activate
            end tell
            """
            let r = runAppleScript(appleScript)
            if !r.success { return r }
            Thread.sleep(forTimeInterval: 0.5)
            let keystrokeScript = """
            tell application "System Events"
                keystroke "\(escapedCmd)"
                key code 36
            end tell
            """
            return runAppleScript(keystrokeScript)
        } else {
            let appleScript = """
            tell application "\(appName)"
                activate
                do script "\(escapedCmd)"
            end tell
            """
            return runAppleScript(appleScript)
        }
    }

    private static func runAppleScript(_ source: String) -> (success: Bool, error: String?) {
        guard let script = NSAppleScript(source: source) else {
            return (false, "Failed to create AppleScript")
        }
        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)
        if let error = errorInfo {
            let msg = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            return (false, msg)
        }
        return (true, nil)
    }

    private static func runCLITerminal(executable: String, appPath: String, command: String) -> (success: Bool, error: String?) {
        var cliPath: String? = nil
        if !appPath.isEmpty {
            let execName = executable
            let candidate = appPath + "/Contents/MacOS/" + execName
            if FileManager.default.fileExists(atPath: candidate) {
                cliPath = candidate
            }
        }
        if cliPath == nil {
            let which = Process()
            which.executableURL = URL(filePath: "/usr/bin/which")
            which.arguments = [executable]
            let pipe = Pipe()
            which.standardOutput = pipe
            try? which.run()
            which.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let output, !output.isEmpty { cliPath = output }
        }
        guard let cliPath else {
            return (false, "\(executable) CLI not found")
        }

        let process = Process()
        process.executableURL = URL(filePath: cliPath)
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/sh"
        if executable == "kitty" {
            process.arguments = [shell, "-l", "-i", "-c", command]
        } else if executable == "alacritty" {
            process.arguments = ["-e", shell, "-l", "-i", "-c", command]
        } else if executable == "wezterm" {
            process.arguments = ["start", "--", shell, "-l", "-i", "-c", command]
        } else {
            process.arguments = ["-e", shell, "-l", "-i", "-c", command]
        }
        do {
            try process.run()
            return (true, nil)
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
