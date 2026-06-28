import SwiftUI

struct ContainerListView: View {
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    var body: some View {
        VStack {
            Table(filteredContainers, selection: $appState.selectedContainerId) {
                TableColumn("\(L("col.id", locale: locale))") { c in
                    Text(c.id)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(c.id)
                }
                .width(min: 160)

                TableColumn("\(L("col.image", locale: locale))") { c in
                    Text(c.configuration.image.reference)
                }
                .width(min: 150)

                TableColumn("\(L("col.os", locale: locale))") { c in
                    Text(c.configuration.platform.os)
                }
                .width(min: 50)

                TableColumn("\(L("col.arch", locale: locale))") { c in
                    Text(c.configuration.platform.arch)
                }
                .width(min: 50)

                TableColumn("\(L("col.state", locale: locale))") { c in
                    HStack {
                        StatusDot(status: c.status)
                        LocalizedText(c.status.localizationKey)
                    }
                }
                .width(min: 80)

                TableColumn("\(L("col.ip", locale: locale))") { c in
                    Text(c.networks.first?.ipv4Address ?? "-")
                }
                .width(min: 100)

                TableColumn("\(L("col.cpus", locale: locale))") { c in
                    Text("\(c.configuration.resources.cpus)")
                }
                .width(min: 40)

                TableColumn("\(L("col.memory", locale: locale))") { c in
                    Text(ByteCountFormatter.string(fromByteCount: Int64(c.configuration.resources.memoryInBytes), countStyle: .memory))
                }
                .width(min: 70)

                TableColumn("\(L("col.started", locale: locale))") { c in
                    if let date = c.startedDate {
                        Text(date, style: .relative)
                    } else {
                        Text("-")
                    }
                }
                .width(min: 80)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedContainerId,
               let container = appState.containers.first(where: { $0.id == selectedId }) {
                ContainerDetailView(container: container, appState: appState)
                    .id(container.id)
            }
        }
        .searchable(text: $appState.searchText, prompt: L("search.containers", locale: locale))
    }

    private var filteredContainers: [ContainerSnapshot] {
        if appState.searchText.isEmpty {
            return appState.containers
        }
        return appState.containers.filter { c in
            c.id.localizedCaseInsensitiveContains(appState.searchText) ||
            c.configuration.image.reference.localizedCaseInsensitiveContains(appState.searchText)
        }
    }
}

struct StatusDot: View {
    let status: RuntimeStatus

    private var color: Color {
        switch status {
        case .running: .green
        case .stopped: .gray
        case .stopping: .orange
        case .unknown: .red
        }
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
    }
}

struct ContainerDetailView: View {
    let container: ContainerSnapshot
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    @State private var errorMessage: String?
    @State private var isLoading = false
    @State private var loadingAction = ""

    private var statusColor: Color {
        switch container.status {
        case .running: .green
        case .stopped: .gray
        case .stopping: .orange
        case .unknown: .red
        }
    }

    private var statusBgColor: Color {
        switch container.status {
        case .running: .green.opacity(0.2)
        case .stopped: .gray.opacity(0.2)
        case .stopping: .orange.opacity(0.2)
        case .unknown: .red.opacity(0.2)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(container.configuration.image.reference)
                    .font(.headline)
                Spacer()
                Text(L(container.status.localizationKey, locale: locale))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(statusBgColor)
                    .clipShape(Capsule())
                    .font(.caption.bold())
                    .foregroundStyle(statusColor)
            }

            HStack(spacing: 16) {
                LabeledContent(L("col.id", locale: locale), value: container.id)
                LabeledContent(L("col.os", locale: locale), value: container.configuration.platform.os)
                LabeledContent(L("col.arch", locale: locale), value: container.configuration.platform.arch)
                LabeledContent(L("col.cpus", locale: locale), value: "\(container.configuration.resources.cpus)")
                LabeledContent(L("col.memory", locale: locale), value: ByteCountFormatter.string(fromByteCount: Int64(container.configuration.resources.memoryInBytes), countStyle: .memory))
            }

            if !container.networks.isEmpty {
                VStack(alignment: .leading) {
                    Text(L("container.networks", locale: locale))
                        .font(.subheadline.bold())
                    ForEach(container.networks, id: \.network) { net in
                        HStack {
                            Text(net.network)
                            if let ip = net.ipv4Address { Text(ip) }
                            if let host = net.hostname { Text(host) }
                        }
                        .font(.caption)
                    }
                }
            }

            if !container.configuration.labels.isEmpty {
                VStack(alignment: .leading) {
                    Text(L("container.labels", locale: locale))
                        .font(.subheadline.bold())
                    ForEach(container.configuration.labels.sorted(by: { $0.key < $1.key }), id: \.key) { kv in
                        Text("\(kv.key): \(kv.value)")
                            .font(.caption)
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                if container.status == .stopped {
                    Button { Task { await startContainer() } } label: { LocalizedText("container.start") }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLoading)
                }

                if container.status == .running {
                    Button { Task { await stopContainer() } } label: { LocalizedText("container.stop") }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)

                    Button { Task { await killContainer() } } label: { LocalizedText("container.kill") }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .disabled(isLoading)

                    Button { appState.selectedContainerId = container.id; appState.showExecContainer = true } label: { LocalizedText("container.exec") }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)

                    Button { quickConnect() } label: { LocalizedText("container.quick_connect") }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLoading)

                    Button { Task { await getStats() } } label: { LocalizedText("container.stats") }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)

                    Button { Task { await getLogs() } } label: { LocalizedText("container.logs") }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                }

                Button { Task { await deleteContainer() } } label: { LocalizedText("common.delete") }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .disabled(isLoading)
            }

            if isLoading {
                ProgressView(loadingAction)
            }

            if let stats = appState.containerStats, stats.id == container.id {
                Divider()
                Text(L("container.resource_usage", locale: locale))
                    .font(.subheadline.bold())
                HStack(spacing: 16) {
                    if let mem = stats.memoryUsageBytes, let lim = stats.memoryLimitBytes {
                        LabeledContent(L("col.memory", locale: locale), value: "\(ByteCountFormatter.string(fromByteCount: Int64(mem), countStyle: .memory)) / \(ByteCountFormatter.string(fromByteCount: Int64(lim), countStyle: .memory))")
                    }
                    if let cpu = stats.cpuUsageUsec {
                        LabeledContent(L("container.cpu", locale: locale), value: "\(cpu / 1000) ms")
                    }
                    if let rx = stats.networkRxBytes {
                        LabeledContent(L("container.net_rx", locale: locale), value: ByteCountFormatter.string(fromByteCount: Int64(rx), countStyle: .file))
                    }
                    if let tx = stats.networkTxBytes {
                        LabeledContent(L("container.net_tx", locale: locale), value: ByteCountFormatter.string(fromByteCount: Int64(tx), countStyle: .file))
                    }
                    if let procs = stats.numProcesses {
                        LabeledContent(L("container.processes", locale: locale), value: "\(procs)")
                    }
                }
            }

            if !appState.logsContent.isEmpty {
                Divider()
                Text(L("container.logs", locale: locale))
                    .font(.subheadline.bold())
                ScrollView {
                    Text(appState.logsContent)
                        .font(.caption)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
    }

    func startContainer() async {
        isLoading = true
        loadingAction = L("container.start", locale: locale)
        errorMessage = nil
        do {
            try await appState.services.startContainer(id: container.id)
            appState.containers = try await appState.services.listContainers()
            appState.toast = ToastMessage(text: L("toast.container.started", locale: locale), icon: "play.circle.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func stopContainer() async {
        isLoading = true
        loadingAction = L("container.stop", locale: locale)
        errorMessage = nil
        do {
            try await appState.services.stopContainer(id: container.id)
            appState.containers = try await appState.services.listContainers()
            appState.toast = ToastMessage(text: L("toast.container.stopped", locale: locale), icon: "stop.circle.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func killContainer() async {
        isLoading = true
        loadingAction = L("container.kill", locale: locale)
        errorMessage = nil
        do {
            try await appState.services.killContainer(id: container.id)
            appState.containers = try await appState.services.listContainers()
            appState.toast = ToastMessage(text: L("toast.container.killed", locale: locale), icon: "xmark.octagon.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func deleteContainer() async {
        isLoading = true
        loadingAction = L("common.delete", locale: locale)
        errorMessage = nil
        do {
            try await appState.services.deleteContainer(id: container.id, force: container.status == .running)
            appState.containers = try await appState.services.listContainers()
            appState.selectedContainerId = nil
            appState.toast = ToastMessage(text: L("toast.container.deleted", locale: locale), icon: "trash.circle.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func getStats() async {
        do {
            appState.containerStats = try await appState.services.getContainerStats(id: container.id)
        } catch { errorMessage = error.localizedDescription }
    }

    func getLogs() async {
        do {
            appState.logsContent = try await appState.services.getContainerLogs(id: container.id)
        } catch { errorMessage = error.localizedDescription }
    }

    func quickConnect() {
        let config = AppSettings.defaultExecConfig
        var full = "container exec -it"
        if config.asRoot { full += " -u 0:0" }
        else if !config.user.isEmpty { full += " -u \(config.user)" }
        if !config.workdir.isEmpty { full += " -w \(config.workdir)" }
        for env in config.envVars.split(separator: ",") {
            let t = env.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { full += " -e \(t)" }
        }
        full += " \(container.id)"
        if !config.command.isEmpty { full += " \(config.command)" }
        let result = AppSettings.openInTerminal(command: full)
        if !result.success { errorMessage = result.error }
    }
}

struct CreateContainerView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var name = ""
    @State private var image = "alpine"
    @State private var command = ""
    @State private var cpus = 4
    @State private var memoryMB = 1024
    @State private var network = "default"
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LocalizedText("container.create")
                .font(.headline)

            Form {
                TextField(L("container.name_optional", locale: locale), text: $name)
                TextField(L("col.image", locale: locale), text: $image)
                TextField(L("container.command_optional", locale: locale), text: $command, prompt: Text(L("container.default_from_image", locale: locale)))

                Stepper {
                    Text("\(L("container.cpus_label", locale: locale)): \(cpus)")
                } onIncrement: { cpus += 1 } onDecrement: { cpus = max(1, cpus - 1) }

                Stepper {
                    Text("\(L("container.memory_label", locale: locale)): \(memoryMB)")
                } onIncrement: { memoryMB += 128; memoryMB = min(65536, memoryMB) } onDecrement: { memoryMB -= 128; memoryMB = max(64, memoryMB) }

                TextField(L("container.network_field", locale: locale), text: $network, prompt: Text(L("container.default", locale: locale)))
            }
            .formStyle(.grouped)

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await createContainer() } } label: { LocalizedText("container.create_btn") }
                    .buttonStyle(.borderedProminent)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 500)
    }

    func createContainer() async {
        do {
            let id = name.isEmpty ? UUID().uuidString.lowercased() : name
            let process = ProcessConfiguration(
                executable: command.isEmpty ? "/bin/sh" : command,
                arguments: command.isEmpty ? [] : [command],
                environment: [],
                terminal: true
            )
            let config = ContainerConfiguration(
                id: id,
                image: ImageDescription(reference: image, descriptor: DescriptorInfo(digest: "", mediaType: "")),
                initProcess: process,
                networks: [AttachmentConfiguration(network: network)],
                resources: ResourceConfig(cpus: cpus, memoryInBytes: UInt64(memoryMB) * 1024 * 1024)
            )
            let kernel = try await appState.services.getDefaultKernel()
            try await appState.services.createContainer(config: config, kernel: kernel, initImage: nil)
            appState.containers = try await appState.services.listContainers()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RunContainerView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var name = ""
    @State private var image = "alpine"
    @State private var command = ""
    @State private var cpus = 4
    @State private var memoryMB = 1024
    @State private var network = "default"
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LocalizedText("container.run")
                .font(.headline)

            Form {
                TextField(L("container.name_optional", locale: locale), text: $name)
                TextField(L("col.image", locale: locale), text: $image)
                TextField(L("container.command_optional", locale: locale), text: $command, prompt: Text(L("container.interactive_shell", locale: locale)))

                Stepper {
                    Text("\(L("container.cpus_label", locale: locale)): \(cpus)")
                } onIncrement: { cpus += 1 } onDecrement: { cpus = max(1, cpus - 1) }

                Stepper {
                    Text("\(L("container.memory_label", locale: locale)): \(memoryMB)")
                } onIncrement: { memoryMB += 128; memoryMB = min(65536, memoryMB) } onDecrement: { memoryMB -= 128; memoryMB = max(64, memoryMB) }

                TextField(L("container.network_field", locale: locale), text: $network, prompt: Text(L("container.default", locale: locale)))
            }
            .formStyle(.grouped)

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await runContainer() } } label: { LocalizedText("container.run_btn") }
                    .buttonStyle(.borderedProminent)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 500)
    }

    func runContainer() async {
        do {
            let id = name.isEmpty ? UUID().uuidString.lowercased() : name
            let process = ProcessConfiguration(
                executable: command.isEmpty ? "/bin/sh" : command,
                arguments: command.isEmpty ? [] : [command],
                environment: [],
                terminal: true
            )
            let config = ContainerConfiguration(
                id: id,
                image: ImageDescription(reference: image, descriptor: DescriptorInfo(digest: "", mediaType: "")),
                initProcess: process,
                networks: [AttachmentConfiguration(network: network)],
                resources: ResourceConfig(cpus: cpus, memoryInBytes: UInt64(memoryMB) * 1024 * 1024)
            )
            let kernel = try await appState.services.getDefaultKernel()
            try await appState.services.createContainer(config: config, kernel: kernel, initImage: nil)
            try await appState.services.startContainer(id: id)
            appState.containers = try await appState.services.listContainers()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ExecContainerView: View {
    let appState: AppState
    let containerId: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var command = ""
    @State private var asRoot = false
    @State private var user = ""
    @State private var workdir = ""
    @State private var envVars = ""
    @State private var errorMessage: String?
    @State private var savedFeedback = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(L("container.exec_in", locale: locale)) \(containerId.truncated(12))")
                .font(.headline)

            Form {
                TextField(L("container.command", locale: locale), text: $command, prompt: Text("/bin/sh, /bin/bash, ..."))

                Toggle("Root", isOn: $asRoot)
                    .disabled(!user.isEmpty)

                TextField("User (name|uid[:gid])", text: $user, prompt: Text("e.g. root, 0:0"))
                    .disabled(asRoot)

                TextField("Working directory", text: $workdir, prompt: Text("e.g. /tmp"))

                TextField("Environment (KEY=VAL, ...)", text: $envVars, prompt: Text("e.g. FOO=bar,BAR=baz"))
            }
            .formStyle(.grouped)

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Spacer()
                Button { resetDefault() } label: { LocalizedText("container.reset_default") }
                    .buttonStyle(.bordered)
                Button { saveAsDefault() } label: { LocalizedText("container.save_as_default") }
                    .buttonStyle(.bordered)
                Button { openInTerminal() } label: { LocalizedText("container.attach") }
                    .buttonStyle(.borderedProminent)
            }

            if savedFeedback {
                Text(L("container.save_as_default", locale: locale) + " ✓")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 500)
        .onAppear { loadDefault() }
    }

    func loadDefault() {
        let config = AppSettings.defaultExecConfig
        if !config.command.isEmpty { command = config.command }
        asRoot = config.asRoot
        user = config.user
        workdir = config.workdir
        envVars = config.envVars
    }

    func saveAsDefault() {
        AppSettings.defaultExecConfig = AppSettings.DefaultExecConfig(
            command: command, asRoot: asRoot, user: user, workdir: workdir, envVars: envVars
        )
        savedFeedback = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { savedFeedback = false }
    }

    func resetDefault() {
        AppSettings.defaultExecConfig = AppSettings.DefaultExecConfig(
            command: "", asRoot: false, user: "", workdir: "", envVars: ""
        )
        command = ""
        asRoot = false
        user = ""
        workdir = ""
        envVars = ""
        savedFeedback = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { savedFeedback = false }
    }

    func openInTerminal() {
        var cmd = "container exec -it"
        if asRoot { cmd += " -u 0:0" }
        else if !user.trimmingCharacters(in: .whitespaces).isEmpty {
            cmd += " -u \(user.trimmingCharacters(in: .whitespaces))"
        }
        if !workdir.trimmingCharacters(in: .whitespaces).isEmpty {
            cmd += " -w \(workdir.trimmingCharacters(in: .whitespaces))"
        }
        for env in envVars.split(separator: ",") {
            let trimmed = env.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { cmd += " -e \(trimmed)" }
        }
        cmd += " \(containerId)"
        let trimmedCmd = command.trimmingCharacters(in: .whitespaces)
        if !trimmedCmd.isEmpty { cmd += " \(trimmedCmd)" }

        let result = AppSettings.openInTerminal(command: cmd)
        if result.success {
            dismiss()
        } else {
            errorMessage = result.error
        }
    }
}

extension String {
    func truncated(_ length: Int) -> String {
        if self.count <= length { return self }
        return String(self.prefix(length))
    }
}
