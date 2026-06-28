import SwiftUI

struct SystemView: View {
    let appState: AppState
    @Environment(\.locale) var locale

    @State private var errorMessage: String?
    @State private var isStopping = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                systemHealthSection
                diskUsageSection
                servicesControlSection
                kernelSection
                dnsSection
                logsSection
            }
            .padding()
        }
    }

    @ViewBuilder
    private var systemHealthSection: some View {
        GroupBox(L("system.health", locale: locale)) {
            if let health = appState.health {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent(L("system.app_root", locale: locale), value: health.appRoot)
                    LabeledContent(L("system.install_root", locale: locale), value: health.installRoot)
                    if let logRoot = health.logRoot {
                        LabeledContent(L("system.log_root", locale: locale), value: logRoot)
                    }
                    LabeledContent(L("system.api_version", locale: locale), value: health.apiServerVersion)
                    LabeledContent(L("system.commit", locale: locale), value: health.apiServerCommit)
                    LabeledContent(L("system.build", locale: locale), value: health.apiServerBuild)
                    LabeledContent(L("system.app_name", locale: locale), value: health.apiServerAppName)
                }
            } else {
                LocalizedText("system.no_health")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var diskUsageSection: some View {
        GroupBox(L("system.disk_usage", locale: locale)) {
            if let df = appState.diskUsage {
                VStack(alignment: .leading, spacing: 8) {
                    diskUsageRow("system.images", usage: df.images)
                    diskUsageRow("system.containers", usage: df.containers)
                    diskUsageRow("system.volumes", usage: df.volumes)
                }
            } else {
                LocalizedText("system.no_disk")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func diskUsageRow(_ labelKey: String, usage: ResourceUsage) -> some View {
        HStack {
            Text(L(labelKey, locale: locale))
                .frame(width: 100, alignment: .leading)
            Text(verbatim: "\(usage.total) ") + Text(L("system.total", locale: locale))
            Text(verbatim: "\(usage.active) ") + Text(L("system.active", locale: locale))
            Text(ByteCountFormatter.string(fromByteCount: Int64(usage.sizeInBytes), countStyle: .file))
            Text(L("system.reclaimable", locale: locale)) + Text(verbatim: ": ") + Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(usage.reclaimable), countStyle: .file))
                .foregroundStyle(.orange)
        }
        .font(.caption)
    }

    @ViewBuilder
    private var servicesControlSection: some View {
        GroupBox(L("system.services_control", locale: locale)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    if appState.servicesRunning {
                        Label { LocalizedText("status.running") } icon: { Image(systemName: "checkmark.circle.fill") }
                            .foregroundStyle(.green)
                    } else {
                        Label { LocalizedText("status.stopped") } icon: { Image(systemName: "xmark.circle.fill") }
                            .foregroundStyle(.red)
                    }

                    Button { Task { try? await runCLICommand(["container", "system", "start"]); try? await Task.sleep(for: .seconds(5)); await refreshAll() } } label: { LocalizedText("system.start_services") }
                        .buttonStyle(.borderedProminent)
                        .disabled(appState.servicesRunning)

                    Button { Task { isStopping = true; try? await runCLICommand(["container", "system", "stop"]); try? await Task.sleep(for: .seconds(3)); appState.servicesRunning = false; appState.health = nil; appState.diskUsage = nil; isStopping = false } } label: { LocalizedText("system.stop_services") }
                        .buttonStyle(.bordered)
                        .disabled(!appState.servicesRunning || isStopping)

                    if isStopping {
                        ProgressView()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var kernelSection: some View {
        GroupBox(L("system.kernel", locale: locale)) {
            VStack(alignment: .leading, spacing: 8) {
                Button { Task { await showKernel() } } label: { LocalizedText("system.show_kernel") }

                Button { Task { try? await runCLICommand(["container", "system", "kernel", "set", "--recommended"]); try? await Task.sleep(for: .seconds(2)) } } label: { LocalizedText("system.install_kernel") }
                    .buttonStyle(.bordered)

                if let msg = errorMessage {
                    Text(msg).font(.caption)
                }
            }
        }
    }

    @ViewBuilder
    private var dnsSection: some View {
        GroupBox(L("system.dns", locale: locale)) {
            VStack(alignment: .leading, spacing: 8) {
                Button { Task { try? await runCLICommand(["container", "system", "dns", "list"]) } } label: { LocalizedText("system.list_dns") }
                    .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var logsSection: some View {
        GroupBox(L("system.logs", locale: locale)) {
            VStack(alignment: .leading, spacing: 8) {
                Button { Task { try? await runCLICommand(["container", "system", "logs"]) } } label: { LocalizedText("system.view_logs") }
                    .buttonStyle(.bordered)
            }
        }
    }

    func showKernel() async {
        do {
            let kernel = try await appState.services.getDefaultKernel()
            errorMessage = "Kernel: \(kernel.path) (\(kernel.platform.os)/\(kernel.platform.architecture))"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshAll() async {
        do {
            let health = try await appState.services.checkHealth()
            appState.health = health
            appState.servicesRunning = true
            appState.errorMessage = nil
            appState.containers = try await appState.services.listContainers()
            appState.images = try await appState.services.listImages()
            appState.networks = try await appState.services.listNetworks()
            appState.volumes = try await appState.services.listVolumes()
            appState.machines = try await appState.services.listMachines()
            appState.diskUsage = try await appState.services.getDiskUsage()
        } catch {
            appState.servicesRunning = false
            appState.errorMessage = error.localizedDescription
        }
    }

    func runCLICommand(_ args: [String]) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = args
        try process.run()
        process.waitUntilExit()
    }
}

struct BuilderView: View {
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            GroupBox(L("builder.title", locale: locale)) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label { LocalizedText(appState.builderStatus.localizationKey) } icon: { Image(systemName: appState.builderStatus == .running ? "checkmark.circle.fill" : "xmark.circle") }
                            .foregroundStyle(appState.builderStatus == .running ? .green : .secondary)

                        Spacer()

                        if appState.builderStatus != .running {
                            Button { Task { try? await runCLICommand(["container", "builder", "start"]); try? await Task.sleep(for: .seconds(5)); appState.builderStatus = await appState.services.getBuilderStatus() } } label: { LocalizedText("builder.start") }
                                .buttonStyle(.borderedProminent)
                        }

                        if appState.builderStatus == .running {
                            Button { Task { do { try await appState.services.stopBuilder(); appState.builderStatus = await appState.services.getBuilderStatus() } catch { errorMessage = error.localizedDescription } } } label: { LocalizedText("builder.stop") }
                                .buttonStyle(.bordered)
                        }

                        Button { Task { do { try await appState.services.deleteBuilder(force: appState.builderStatus == .running); appState.builderStatus = await appState.services.getBuilderStatus() } catch { errorMessage = error.localizedDescription } } } label: { LocalizedText("builder.delete") }
                            .buttonStyle(.bordered)
                            .tint(.red)

                        Button { Task { appState.builderStatus = await appState.services.getBuilderStatus() } } label: { LocalizedText("common.refresh") }
                            .buttonStyle(.bordered)
                    }

                    if let err = errorMessage {
                        Text(err).foregroundStyle(.red).font(.caption)
                    }
                }
            }

            GroupBox(L("builder.build_image", locale: locale)) {
                VStack(alignment: .leading, spacing: 12) {
                    LocalizedText("builder.build_hint")
                        .foregroundStyle(.secondary)

                    Button { Task { try? await runCLICommand(["container", "build", "--help"]) } } label: { LocalizedText("builder.open_guide") }
                        .buttonStyle(.bordered)
                }
            }
        }
        .padding()
    }

    func runCLICommand(_ args: [String]) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = args
        try process.run()
        process.waitUntilExit()
    }
}

struct RegistryView: View {
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var hostname = ""
    @State private var username = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            GroupBox(L("registry.logins", locale: locale)) {
                if appState.registryLogins.isEmpty {
                    LocalizedText("registry.no_logins")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(appState.registryLogins) { login in
                        HStack {
                            Text(login.hostname)
                            Text(login.username)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button { Task { try? await runCLICommand(["container", "registry", "logout", login.hostname]); await loadLogins() } } label: { LocalizedText("registry.logout") }
                                .buttonStyle(.bordered)
                                .tint(.red)
                        }
                    }
                }
            }

            GroupBox(L("registry.login_to", locale: locale)) {
                Form {
                    TextField(L("registry.hostname", locale: locale), text: $hostname, prompt: Text(L("registry.hostname_hint", locale: locale)))
                    TextField(L("registry.username", locale: locale), text: $username)
                }
                .formStyle(.grouped)

                HStack {
                    Button { Task { try? await runCLICommand(["container", "registry", "login", "-u", username, hostname]); await loadLogins() } } label: { LocalizedText("registry.login_btn") }
                        .buttonStyle(.borderedProminent)
                        .disabled(hostname.isEmpty || username.isEmpty)

                    Button { Task { await loadLogins() } } label: { LocalizedText("registry.refresh_logins") }
                        .buttonStyle(.bordered)
                }
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .task { await loadLogins() }
    }

    func loadLogins() async {
        appState.registryLogins = []
        errorMessage = nil

        do {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(filePath: "/usr/bin/env")
            process.arguments = ["container", "registry", "list", "--format", "json"]
            process.standardOutput = pipe
            try process.run()
            process.waitUntilExit()

            if process.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let text = String(data: data, encoding: .utf8) {
                    let entries = text.split(separator: "\n").compactMap { line -> AppState.RegistryLoginInfo? in
                        if let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] {
                            return AppState.RegistryLoginInfo(
                                hostname: json["hostname"] as? String ?? "",
                                username: json["username"] as? String ?? ""
                            )
                        }
                        return nil
                    }
                    appState.registryLogins = entries
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func runCLICommand(_ args: [String]) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = args
        try process.run()
        process.waitUntilExit()
    }
}

struct SettingsView: View {
    @AppStorage("appTheme") private var theme: AppTheme = .system
    @AppStorage("appLanguage") private var language: AppLanguage = .system
    @Environment(\.locale) var locale

    var body: some View {
        TabView {
            GeneralSettingsTab(language: $language)
                .tabItem {
                    Label { LocalizedText("settings.general") } icon: { Image(systemName: "gearshape") }
                }

            AppearanceSettingsTab(theme: $theme)
                .tabItem {
                    Label { LocalizedText("settings.appearance") } icon: { Image(systemName: "paintbrush") }
                }

            TerminalSettingsTab()
                .tabItem {
                    Label { LocalizedText("settings.terminal") } icon: { Image(systemName: "terminal") }
                }
        }
        .frame(width: 500, height: 320)
    }
}

struct GeneralSettingsTab: View {
    @Binding var language: AppLanguage
    @Environment(\.locale) var locale

    var body: some View {
        Form {
            Picker(L("settings.language", locale: locale), selection: $language) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(L(lang.localizationKey, locale: locale)).tag(lang)
                }
            }
        }
        .padding()
        .formStyle(.grouped)
    }
}

struct AppearanceSettingsTab: View {
    @Binding var theme: AppTheme
    @Environment(\.locale) var locale

    var body: some View {
        Form {
            Picker(L("settings.theme", locale: locale), selection: $theme) {
                ForEach(AppTheme.allCases) { t in
                    Text(L(t.localizationKey, locale: locale)).tag(t)
                }
            }
            .onChange(of: theme) {
                AppSettings.applyTheme(theme)
            }

            LabeledContent(L("settings.preview", locale: locale)) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(theme.colorScheme == .dark ? Color.black : Color.white)
                    .frame(width: 120, height: 60)
                    .overlay {
                        Text(L(theme.localizationKey, locale: locale))
                            .foregroundStyle(theme.colorScheme == .dark ? .white : .black)
                            .font(.caption)
                    }
            }
        }
        .padding()
        .formStyle(.grouped)
    }
}

struct TerminalSettingsTab: View {
    @Environment(\.locale) var locale
    @State private var scannedTerminals: [AppSettings.TerminalApp] = []
    @State private var selectedPath: String
    @State private var manualPath: String

    init() {
        _selectedPath = State(initialValue: AppSettings.defaultTerminalPath)
        _manualPath = State(initialValue: AppSettings.defaultTerminalPath)
    }

    var body: some View {
        Form {
            Section(L("settings.scanned_terminals", locale: locale)) {
                if scannedTerminals.isEmpty {
                    Text("No terminals found")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                } else {
                    ForEach(scannedTerminals) { term in
                        HStack {
                            Image(systemName: "terminal")
                                .foregroundStyle(selectedPath == term.path ? Color.accentColor : Color.secondary)
                            VStack(alignment: .leading) {
                                Text(term.name)
                                Text(term.path)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selectedPath == term.path {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedPath = term.path
                            manualPath = term.path
                            AppSettings.defaultTerminalPath = term.path
                            AppSettings.defaultTerminal = term.name
                        }
                    }
                }

                Button { rescan() } label: {
                    Label { LocalizedText("settings.rescan") } icon: { Image(systemName: "arrow.clockwise") }
                }
            }

            Section(L("settings.manual_path", locale: locale)) {
                TextField(L("settings.terminal_path_hint", locale: locale), text: $manualPath)
                    .textFieldStyle(.roundedBorder)

                Button {
                    if !manualPath.trimmingCharacters(in: .whitespaces).isEmpty {
                        selectedPath = manualPath
                        AppSettings.defaultTerminalPath = manualPath
                        if let bundle = Bundle(path: manualPath) {
                            AppSettings.defaultTerminal = (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? "Terminal"
                        }
                    }
                } label: {
                    Text(L("machine.apply", locale: locale))
                }
                .disabled(manualPath.trimmingCharacters(in: .whitespaces).isEmpty)

                if !manualPath.isEmpty && selectedPath == manualPath {
                    Text(L("settings.terminal_default", locale: locale))
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
        }
        .padding()
        .formStyle(.grouped)
        .onAppear { rescan() }
    }

    func rescan() {
        scannedTerminals = AppSettings.scanTerminalApps()
        if selectedPath.isEmpty && !scannedTerminals.isEmpty {
            selectedPath = scannedTerminals[0].path
            manualPath = selectedPath
            AppSettings.defaultTerminalPath = selectedPath
            AppSettings.defaultTerminal = scannedTerminals[0].name
        }
    }
}
