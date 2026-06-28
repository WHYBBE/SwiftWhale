import SwiftUI

struct SystemView: View {
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var kernelInfo: String?
    @State private var isStopping = false
    @State private var isStarting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                healthSection
                diskUsageSection
                servicesSection
                kernelSection
                logsSection
            }
            .padding()
        }
        .task { await showKernel() }
    }

    @ViewBuilder
    private var healthSection: some View {
        GroupBox(L("system.health", locale: locale)) {
            if let health = appState.health {
                VStack(alignment: .leading, spacing: 6) {
                    infoRow(L("system.app_name", locale: locale), health.apiServerAppName)
                    infoRow(L("system.api_version", locale: locale), health.apiServerVersion)
                    infoRow(L("system.commit", locale: locale), String(health.apiServerCommit.prefix(12)))
                    infoRow(L("system.build", locale: locale), health.apiServerBuild)
                    infoRow(L("system.app_root", locale: locale), health.appRoot)
                    infoRow(L("system.install_root", locale: locale), health.installRoot)
                    if let logRoot = health.logRoot {
                        infoRow(L("system.log_root", locale: locale), logRoot)
                    }
                }
                .padding(4)
            } else {
                LocalizedText("system.no_health")
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        let displayValue: String = {
            if let url = URL(string: value), url.isFileURL {
                return url.path.removingPercentEncoding ?? value
            }
            return value.removingPercentEncoding ?? value
        }()

        let openPath: String? = {
            if let url = URL(string: value), url.isFileURL {
                return url.path.removingPercentEncoding
            }
            if value.hasPrefix("/") {
                return value.removingPercentEncoding
            }
            return nil
        }()

        return HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(displayValue).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            if let openPath {
                Button {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: openPath)
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.bordered)
                .help("Open in Finder")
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
                .padding(4)
            } else {
                LocalizedText("system.no_disk")
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
        }
    }

    private func diskUsageRow(_ labelKey: String, usage: ResourceUsage) -> some View {
        HStack(spacing: 12) {
            Image(systemName: iconFor(labelKey))
                .foregroundStyle(.secondary)
                .frame(width: 20)
            Text(L(labelKey, locale: locale))
                .frame(width: 80, alignment: .leading)
            Text("\(usage.total)").foregroundStyle(.secondary)
            Text(ByteCountFormatter.string(fromByteCount: Int64(usage.sizeInBytes), countStyle: .file))
                .font(.system(.caption, design: .monospaced))
            Spacer()
            if usage.reclaimable > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.caption2)
                    Text(ByteCountFormatter.string(fromByteCount: Int64(usage.reclaimable), countStyle: .file))
                        .font(.system(.caption, design: .monospaced))
                }
                .foregroundStyle(.orange)
            }
        }
        .font(.callout)
    }

    private func iconFor(_ key: String) -> String {
        switch key {
        case "system.images": "photo.stack"
        case "system.containers": "cube.box"
        case "system.volumes": "externaldrive"
        default: "doc"
        }
    }

    @ViewBuilder
    private var servicesSection: some View {
        GroupBox(L("system.services_control", locale: locale)) {
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.servicesRunning ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                    Text(appState.servicesRunning ? L("status.running", locale: locale) : L("status.stopped", locale: locale))
                        .font(.callout)
                }

                Spacer()

                if !appState.servicesRunning {
                    Button { Task { await startServices() } } label: { LocalizedText("system.start_services") }
                        .buttonStyle(.borderedProminent)
                        .disabled(isStarting)
                }

                if appState.servicesRunning {
                    Button { Task { await stopServices() } } label: { LocalizedText("system.stop_services") }
                        .buttonStyle(.bordered)
                        .disabled(isStopping)
                }

                if isStarting || isStopping { ProgressView() }
            }
            .padding(4)
        }
    }

    @ViewBuilder
    private var kernelSection: some View {
        GroupBox(L("system.kernel", locale: locale)) {
            VStack(alignment: .leading, spacing: 8) {
                if let info = kernelInfo {
                    Text(info)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                } else {
                    Text("...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button { Task { await installKernel() } } label: { LocalizedText("system.install_kernel") }
                    .buttonStyle(.bordered)
            }
            .padding(4)
        }
    }

    @ViewBuilder
    private var logsSection: some View {
        GroupBox(L("system.logs", locale: locale)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("system.view_logs_hint", locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Button { openLogs(follow: true) } label: {
                        Label { Text("container system logs -f") } icon: { Image(systemName: "arrow.forward.circle") }
                    }
                    .buttonStyle(.bordered)

                    Button { openLogs(follow: false) } label: {
                        Label { Text("container system logs") } icon: { Image(systemName: "doc.text") }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(4)
        }
    }

    func openLogs(follow: Bool) {
        var cmd = "container system logs"
        if follow { cmd += " --follow" }
        let result = AppSettings.openInTerminal(command: cmd, keepOpen: !follow)
        if !result.success { kernelInfo = result.error }
    }

    func showKernel() async {
        do {
            let kernel = try await appState.services.getDefaultKernel()
            let displayPath = kernel.path.removingPercentEncoding ?? kernel.path
            kernelInfo = String(format: L("system.kernel_info", locale: locale),
                               displayPath, kernel.platform.os, kernel.platform.architecture)
        } catch {
            kernelInfo = error.localizedDescription
        }
    }

    func installKernel() async {
        try? await Self.runCLI(["container", "system", "kernel", "set", "--recommended"])
        try? await Task.sleep(for: .seconds(2))
        await showKernel()
    }

    func startServices() async {
        isStarting = true
        try? await Self.runCLI(["container", "system", "start"])
        try? await Task.sleep(for: .seconds(5))
        await refreshAll()
        isStarting = false
    }

    func stopServices() async {
        isStopping = true
        try? await Self.runCLI(["container", "system", "stop"])
        try? await Task.sleep(for: .seconds(3))
        appState.servicesRunning = false
        appState.health = nil
        appState.diskUsage = nil
        isStopping = false
    }

    func refreshAll() async {
        do {
            let health = try await appState.services.checkHealth()
            appState.health = health
            appState.servicesRunning = true
            appState.containers = try await appState.services.listContainers()
            appState.images = try await appState.services.listImages()
            appState.networks = try await appState.services.listNetworks()
            appState.volumes = try await appState.services.listVolumes()
            appState.machines = try await appState.services.listMachines()
            appState.diskUsage = try await appState.services.getDiskUsage()
        } catch {
            appState.servicesRunning = false
        }
    }

    static func runCLI(_ args: [String]) async throws {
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
    @State private var isLoading = false
    @State private var imageTag = ""
    @State private var contextPath = ""
    @State private var noCache = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                statusSection
                buildSection
            }
            .padding()
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        GroupBox(L("builder.title", locale: locale)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appState.builderStatus == .running ? Color.green : Color.gray)
                            .frame(width: 8, height: 8)
                        Text(L(appState.builderStatus.localizationKey, locale: locale))
                            .font(.callout)
                    }

                    Spacer()

                    if appState.builderStatus != .running {
                        Button { Task { await startBuilder() } } label: { LocalizedText("builder.start") }
                            .buttonStyle(.borderedProminent)
                            .disabled(isLoading)
                    }

                    if appState.builderStatus == .running {
                        Button { Task { await stopBuilder() } } label: { LocalizedText("builder.stop") }
                            .buttonStyle(.bordered)
                            .disabled(isLoading)
                    }

                    Button { Task { await deleteBuilder() } } label: { LocalizedText("builder.delete") }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .disabled(isLoading)
                }

                if isLoading { ProgressView() }

                if let err = errorMessage {
                    Text(err).foregroundStyle(.red).font(.caption)
                }
            }
            .padding(4)
        }
    }

    @ViewBuilder
    private var buildSection: some View {
        GroupBox(L("builder.build_image", locale: locale)) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("builder.build_hint", locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Form {
                    TextField(L("builder.tag_label", locale: locale), text: $imageTag, prompt: Text(L("builder.tag_hint", locale: locale)))

                    HStack {
                        TextField(L("builder.select_context", locale: locale), text: $contextPath, prompt: Text("/path/to/Dockerfile or dir"))
                            .textFieldStyle(.roundedBorder)
                        Button {
                            if let path = NSOpenPanel().selectedDir() {
                                contextPath = path
                                if imageTag.isEmpty {
                                    let isDir = (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeDirectory
                                    let dir = isDir ? path : (path as NSString).deletingLastPathComponent
                                    imageTag = "local/\((dir as NSString).lastPathComponent.lowercased()):latest"
                                }
                            }
                        } label: {
                            Image(systemName: "folder.badge.plus")
                        }
                        .buttonStyle(.bordered)
                    }

                    Toggle(L("builder.no_cache", locale: locale), isOn: $noCache)
                }
                .formStyle(.grouped)

                HStack(spacing: 8) {
                    Button {
                        AppSettings.openInTerminal(command: "container build --help", keepOpen: true)
                    } label: {
                        Label { LocalizedText("builder.open_guide") } icon: { Image(systemName: "book") }
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button {
                        openBuildTerminal()
                    } label: {
                        Label { LocalizedText("builder.build_btn") } icon: { Image(systemName: "hammer") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(contextPath.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(4)
        }
    }

    func openBuildTerminal() {
        let selectedPath = contextPath.trimmingCharacters(in: .whitespaces)
        let isDir = (try? FileManager.default.attributesOfItem(atPath: selectedPath)[.type] as? FileAttributeType) == .typeDirectory
        let contextDir: String
        let dockerfile: String?
        if isDir {
            contextDir = selectedPath
            dockerfile = nil
        } else {
            contextDir = (selectedPath as NSString).deletingLastPathComponent
            dockerfile = (selectedPath as NSString).lastPathComponent
        }
        var cmd = "cd \"\(contextDir)\" && container build"
        let tag = imageTag.trimmingCharacters(in: .whitespaces)
        if !tag.isEmpty { cmd += " -t \(tag)" }
        if let dockerfile { cmd += " -f \(dockerfile)" }
        if noCache { cmd += " --no-cache" }
        cmd += " ."
        let result = AppSettings.openInTerminal(command: cmd, keepOpen: true)
        if !result.success { errorMessage = result.error }
    }

    func startBuilder() async {
        isLoading = true
        errorMessage = nil
        try? await SystemView.runCLI(["container", "builder", "start"])
        try? await Task.sleep(for: .seconds(3))
        appState.builderStatus = await appState.services.getBuilderStatus()
        isLoading = false
    }

    func stopBuilder() async {
        isLoading = true
        errorMessage = nil
        do {
            try await appState.services.stopBuilder()
            appState.builderStatus = await appState.services.getBuilderStatus()
        } catch { errorMessage = error.localizedDescription }
        isLoading = false
    }

    func deleteBuilder() async {
        isLoading = true
        errorMessage = nil
        do {
            try await appState.services.deleteBuilder(force: appState.builderStatus == .running)
            appState.builderStatus = await appState.services.getBuilderStatus()
        } catch { errorMessage = error.localizedDescription }
        isLoading = false
    }
}

struct RegistryView: View {
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var hostname = ""
    @State private var username = ""
    @State private var errorMessage: String?
    @State private var isLoading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                loginsSection
                loginFormSection
            }
            .padding()
        }
        .task { await loadLogins() }
    }

    @ViewBuilder
    private var loginsSection: some View {
        GroupBox(L("registry.logins", locale: locale)) {
            VStack(alignment: .leading, spacing: 8) {
                if appState.registryLogins.isEmpty {
                    LocalizedText("registry.no_logins")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                } else {
                    ForEach(appState.registryLogins) { login in
                        HStack(spacing: 12) {
                            Image(systemName: "server.rack")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading) {
                                Text(login.hostname)
                                    .font(.callout)
                                Text(login.username)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button { Task { await logout(login.hostname) } } label: {
                                Image(systemName: "arrow.right.square")
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                            .help(L("registry.logout", locale: locale))
                        }
                        Divider()
                    }
                }

                HStack {
                    Spacer()
                    Button { Task { await loadLogins() } } label: {
                        Label { LocalizedText("registry.refresh_logins") } icon: { Image(systemName: "arrow.clockwise") }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isLoading)
                    if isLoading { ProgressView() }
                }
            }
            .padding(4)
        }
    }

    @ViewBuilder
    private var loginFormSection: some View {
        GroupBox(L("registry.login_to", locale: locale)) {
            VStack(alignment: .leading, spacing: 12) {
                Form {
                    TextField(L("registry.hostname", locale: locale), text: $hostname, prompt: Text(L("registry.hostname_hint", locale: locale)))
                    TextField(L("registry.username", locale: locale), text: $username)
                }
                .formStyle(.grouped)

                Text(L("registry.login_hint", locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button { Task { await login() } } label: { LocalizedText("registry.login_btn") }
                    .buttonStyle(.borderedProminent)
                    .disabled(hostname.trimmingCharacters(in: .whitespaces).isEmpty || username.trimmingCharacters(in: .whitespaces).isEmpty)

                if let err = errorMessage {
                    Text(err).foregroundStyle(.red).font(.caption)
                }
            }
            .padding(4)
        }
    }

    func loadLogins() async {
        isLoading = true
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
        isLoading = false
    }

    func login() async {
        let cmd = "container registry login -u \(username) \(hostname)"
        let result = AppSettings.openInTerminal(command: cmd)
        if !result.success {
            errorMessage = result.error
        }
    }

    func logout(_ host: String) async {
        try? await SystemView.runCLI(["container", "registry", "logout", host])
        await loadLogins()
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

extension NSOpenPanel {
    func selectedDir() -> String? {
        self.canChooseDirectories = true
        self.canChooseFiles = true
        self.allowsMultipleSelection = false
        self.prompt = "Build"
        self.message = "Select a Dockerfile/Containerfile or a build context directory"
        let response = self.runModal()
        if response == .OK {
            return self.url?.path
        }
        return nil
    }
}
