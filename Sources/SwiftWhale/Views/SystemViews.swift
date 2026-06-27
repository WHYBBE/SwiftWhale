import SwiftUI

struct SystemView: View {
    let appState: AppState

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
        GroupBox("System Health") {
            if let health = appState.health {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("App Root", value: health.appRoot)
                    LabeledContent("Install Root", value: health.installRoot)
                    if let logRoot = health.logRoot {
                        LabeledContent("Log Root", value: logRoot)
                    }
                    LabeledContent("API Version", value: health.apiServerVersion)
                    LabeledContent("Commit", value: health.apiServerCommit)
                    LabeledContent("Build", value: health.apiServerBuild)
                    LabeledContent("App Name", value: health.apiServerAppName)
                }
            } else {
                Text("No health data available")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var diskUsageSection: some View {
        GroupBox("Disk Usage") {
            if let df = appState.diskUsage {
                VStack(alignment: .leading, spacing: 8) {
                    diskUsageRow("Images", usage: df.images)
                    diskUsageRow("Containers", usage: df.containers)
                    diskUsageRow("Volumes", usage: df.volumes)
                }
            } else {
                Text("No disk usage data available")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func diskUsageRow(_ label: String, usage: ResourceUsage) -> some View {
        HStack {
            Text(label)
                .frame(width: 100, alignment: .leading)
            Text("\(usage.total) total")
            Text("\(usage.active) active")
            Text(ByteCountFormatter.string(fromByteCount: Int64(usage.sizeInBytes), countStyle: .file))
            Text("Reclaimable: \(ByteCountFormatter.string(fromByteCount: Int64(usage.reclaimable), countStyle: .file))")
                .foregroundStyle(.orange)
        }
        .font(.caption)
    }

    @ViewBuilder
    private var servicesControlSection: some View {
        GroupBox("Services Control") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    if appState.servicesRunning {
                        Label("Running", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("Stopped", systemImage: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    }

                    Button("Start Services") {
                        Task {
                            try? await runCLICommand(["container", "system", "start"])
                            try? await Task.sleep(for: .seconds(5))
                            await refreshAll()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(appState.servicesRunning)

                    Button("Stop Services") {
                        Task {
                            isStopping = true
                            try? await runCLICommand(["container", "system", "stop"])
                            try? await Task.sleep(for: .seconds(3))
                            appState.servicesRunning = false
                            appState.health = nil
                            appState.diskUsage = nil
                            isStopping = false
                        }
                    }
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
        GroupBox("Kernel") {
            VStack(alignment: .leading, spacing: 8) {
                Button("Show Default Kernel") {
                    Task {
                        do {
                            let kernel = try await appState.services.getDefaultKernel()
                            errorMessage = "Kernel: \(kernel.path) (\(kernel.platform.os)/\(kernel.platform.arch))"
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }

                Button("Install Recommended Kernel") {
                    Task {
                        try? await runCLICommand(["container", "system", "kernel", "set", "--recommended"])
                        try? await Task.sleep(for: .seconds(2))
                    }
                }
                .buttonStyle(.bordered)

                if let msg = errorMessage {
                    Text(msg).font(.caption)
                }
            }
        }
    }

    @ViewBuilder
    private var dnsSection: some View {
        GroupBox("DNS Domains") {
            VStack(alignment: .leading, spacing: 8) {
                Button("List DNS Domains") {
                    Task {
                        try? await runCLICommand(["container", "system", "dns", "list"])
                    }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var logsSection: some View {
        GroupBox("System Logs") {
            VStack(alignment: .leading, spacing: 8) {
                Button("View System Logs") {
                    Task {
                        try? await runCLICommand(["container", "system", "logs"])
                    }
                }
                .buttonStyle(.bordered)
            }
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

    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            GroupBox("BuildKit Builder") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label(appState.builderStatus.rawValue, systemImage: appState.builderStatus == .running ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(appState.builderStatus == .running ? .green : .secondary)

                        Spacer()

                        if appState.builderStatus != .running {
                            Button("Start Builder") {
                                Task {
                                    try? await runCLICommand(["container", "builder", "start"])
                                    try? await Task.sleep(for: .seconds(5))
                                    appState.builderStatus = await appState.services.getBuilderStatus()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        if appState.builderStatus == .running {
                            Button("Stop Builder") {
                                Task {
                                    do {
                                        try await appState.services.stopBuilder()
                                        appState.builderStatus = await appState.services.getBuilderStatus()
                                    } catch { errorMessage = error.localizedDescription }
                                }
                            }
                            .buttonStyle(.bordered)
                        }

                        Button("Delete Builder") {
                            Task {
                                do {
                                    try await appState.services.deleteBuilder(force: appState.builderStatus == .running)
                                    appState.builderStatus = await appState.services.getBuilderStatus()
                                } catch { errorMessage = error.localizedDescription }
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)

                        Button("Refresh") {
                            Task {
                                appState.builderStatus = await appState.services.getBuilderStatus()
                            }
                        }
                        .buttonStyle(.bordered)
                    }

                    if let err = errorMessage {
                        Text(err).foregroundStyle(.red).font(.caption)
                    }
                }
            }

            GroupBox("Build Image") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Use `container build` in Terminal to build images from Dockerfiles.")
                        .foregroundStyle(.secondary)

                    Button("Open Build Guide") {
                        Task {
                            try? await runCLICommand(["container", "build", "--help"])
                        }
                    }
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

    @State private var hostname = ""
    @State private var username = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            GroupBox("Registry Logins") {
                if appState.registryLogins.isEmpty {
                    Text("No registry logins found")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(appState.registryLogins) { login in
                        HStack {
                            Text(login.hostname)
                            Text(login.username)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Logout") {
                                Task {
                                    try? await runCLICommand(["container", "registry", "logout", login.hostname])
                                    await loadLogins()
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                        }
                    }
                }
            }

            GroupBox("Login to Registry") {
                Form {
                    TextField("Registry Hostname", text: $hostname, prompt: Text("e.g. docker.io"))
                    TextField("Username", text: $username)
                }
                .formStyle(.grouped)

                HStack {
                    Button("Login") {
                        Task {
                            try? await runCLICommand(["container", "registry", "login", "-u", username, hostname])
                            await loadLogins()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(hostname.isEmpty || username.isEmpty)

                    Button("Refresh Logins") {
                        Task { await loadLogins() }
                    }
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
    let appState: AppState

    @State private var autoRefresh = true
    @State private var refreshInterval: Double = 5

    var body: some View {
        Form {
            Toggle("Auto Refresh", isOn: $autoRefresh)
            Slider(value: $refreshInterval, in: 1...30, step: 1) {
                Text("Refresh Interval: \(Int(refreshInterval))s")
            }
        }
        .padding()
        .frame(width: 300)
    }
}
