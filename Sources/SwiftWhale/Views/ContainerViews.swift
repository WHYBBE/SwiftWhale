import SwiftUI

struct ContainerListView: View {
    @Bindable var appState: AppState
    var body: some View {
        VStack {
            Table(filteredContainers, selection: $appState.selectedContainerId) {
                TableColumn("ID") { c in
                    Text(c.id.truncated(12))
                        .help(c.id)
                }
                .width(min: 100)

                TableColumn("Image") { c in
                    Text(c.configuration.image.reference)
                }
                .width(min: 150)

                TableColumn("OS") { c in
                    Text(c.configuration.platform.os)
                }
                .width(min: 50)

                TableColumn("Arch") { c in
                    Text(c.configuration.platform.arch)
                }
                .width(min: 50)

                TableColumn("State") { c in
                    HStack {
                        StatusDot(status: c.status)
                        Text(c.status.rawValue)
                    }
                }
                .width(min: 80)

                TableColumn("IP") { c in
                    Text(c.networks.first?.ipv4Address ?? "-")
                }
                .width(min: 100)

                TableColumn("CPUs") { c in
                    Text("\(c.configuration.resources.cpus)")
                }
                .width(min: 40)

                TableColumn("Memory") { c in
                    Text(ByteCountFormatter.string(fromByteCount: Int64(c.configuration.resources.memoryInBytes), countStyle: .memory))
                }
                .width(min: 70)

                TableColumn("Started") { c in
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
            }
        }
        .searchable(text: $appState.searchText, prompt: "Search containers")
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
    @State private var errorMessage: String?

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
                Text(container.status.rawValue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(statusBgColor)
                    .clipShape(Capsule())
                    .font(.caption.bold())
                    .foregroundStyle(statusColor)
            }

            HStack(spacing: 16) {
                LabeledContent("ID", value: container.id)
                LabeledContent("OS", value: container.configuration.platform.os)
                LabeledContent("Arch", value: container.configuration.platform.arch)
                LabeledContent("CPUs", value: "\(container.configuration.resources.cpus)")
                LabeledContent("Memory", value: ByteCountFormatter.string(fromByteCount: Int64(container.configuration.resources.memoryInBytes), countStyle: .memory))
            }

            if !container.networks.isEmpty {
                VStack(alignment: .leading) {
                    Text("Networks")
                        .font(.subheadline.bold())
                    ForEach(container.networks, id: \.networkId) { net in
                        HStack {
                            Text(net.networkId)
                            if let ip = net.ipv4Address { Text(ip) }
                            if let host = net.hostname { Text(host) }
                        }
                        .font(.caption)
                    }
                }
            }

            if !container.configuration.labels.isEmpty {
                VStack(alignment: .leading) {
                    Text("Labels")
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
                    Button("Start") {
                        Task {
                            do {
                                try await appState.services.startContainer(id: container.id)
                                appState.containers = try await appState.services.listContainers()
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }

                if container.status == .running {
                    Button("Stop") {
                        Task {
                            do {
                                try await appState.services.stopContainer(id: container.id)
                                appState.containers = try await appState.services.listContainers()
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.bordered)

                    Button("Kill") {
                        Task {
                            do {
                                try await appState.services.killContainer(id: container.id)
                                appState.containers = try await appState.services.listContainers()
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)

                    Button("Exec") {
                        appState.selectedContainerId = container.id
                        appState.showExecContainer = true
                    }
                    .buttonStyle(.bordered)

                    Button("Stats") {
                        Task {
                            do {
                                appState.containerStats = try await appState.services.getContainerStats(id: container.id)
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.bordered)

                    Button("Logs") {
                        Task {
                            do {
                                appState.logsContent = try await appState.services.getContainerLogs(id: container.id)
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.bordered)
                }

                Button("Delete") {
                    Task {
                        do {
                            try await appState.services.deleteContainer(id: container.id, force: container.status == .running)
                            appState.containers = try await appState.services.listContainers()
                            appState.selectedContainerId = nil
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }

            if let stats = appState.containerStats, stats.id == container.id {
                Divider()
                Text("Resource Usage")
                    .font(.subheadline.bold())
                HStack(spacing: 16) {
                    if let mem = stats.memoryUsageBytes, let lim = stats.memoryLimitBytes {
                        LabeledContent("Memory", value: "\(ByteCountFormatter.string(fromByteCount: Int64(mem), countStyle: .memory)) / \(ByteCountFormatter.string(fromByteCount: Int64(lim), countStyle: .memory))")
                    }
                    if let cpu = stats.cpuUsageUsec {
                        LabeledContent("CPU", value: "\(cpu / 1000) ms")
                    }
                    if let rx = stats.networkRxBytes {
                        LabeledContent("Net Rx", value: ByteCountFormatter.string(fromByteCount: Int64(rx), countStyle: .file))
                    }
                    if let tx = stats.networkTxBytes {
                        LabeledContent("Net Tx", value: ByteCountFormatter.string(fromByteCount: Int64(tx), countStyle: .file))
                    }
                    if let procs = stats.numProcesses {
                        LabeledContent("Processes", value: "\(procs)")
                    }
                }
            }

            if !appState.logsContent.isEmpty {
                Divider()
                Text("Logs")
                    .font(.subheadline.bold())
                ScrollView {
                    Text(appState.logsContent)
                        .font(.caption)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
            }

            if let err = errorMessage {
                Text(err)
                    .foregroundStyle(.red)
                    .font(.caption)
            }
        }
        .padding()
    }
}

struct CreateContainerView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var image = "alpine"
    @State private var command = ""
    @State private var cpus = 4
    @State private var memoryMB = 1024
    @State private var network = "default"
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create Container")
                .font(.headline)

            Form {
                TextField("Name (optional)", text: $name)
                TextField("Image", text: $image)
                TextField("Command (optional)", text: $command, prompt: Text("Default from image"))

                Stepper("CPUs: \(cpus)", value: $cpus, in: 1...16)
                Stepper("Memory (MB): \(memoryMB)", value: $memoryMB, in: 64...65536, step: 128)

                TextField("Network", text: $network, prompt: Text("default"))
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") { dismiss() }
                Button("Create") {
                    Task { await createContainer() }
                }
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
    @State private var name = ""
    @State private var image = "alpine"
    @State private var command = ""
    @State private var cpus = 4
    @State private var memoryMB = 1024
    @State private var network = "default"
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Run Container")
                .font(.headline)

            Form {
                TextField("Name (optional)", text: $name)
                TextField("Image", text: $image)
                TextField("Command (optional)", text: $command, prompt: Text("Interactive shell"))

                Stepper("CPUs: \(cpus)", value: $cpus, in: 1...16)
                Stepper("Memory (MB): \(memoryMB)", value: $memoryMB, in: 64...65536, step: 128)

                TextField("Network", text: $network, prompt: Text("default"))
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") { dismiss() }
                Button("Run") {
                    Task { await runContainer() }
                }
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
    @State private var command = "/bin/sh"
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Execute in Container \(containerId.truncated(12))")
                .font(.headline)

            TextField("Command", text: $command)

            HStack {
                Button("Cancel") { dismiss() }
                Button("Execute") {
                    Task { await exec() }
                }
                .buttonStyle(.borderedProminent)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 400)
    }

    func exec() async {
        do {
            let processConfig = ProcessConfiguration(
                executable: command,
                arguments: [],
                environment: [],
                terminal: true
            )
            let processData = try JSONEncoder().encode(processConfig)
            let msg = XPCMessage(route: APIRoute.containerCreateProcess.rawValue)
            msg.set(key: XPCKeys.id.rawValue, value: containerId)
            msg.set(key: XPCKeys.processConfig.rawValue, value: processData)
            let response = try await appState.services.apiClient.send(msg)
            if let err = response.error() { throw err }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension String {
    func truncated(_ length: Int) -> String {
        if self.count <= length { return self }
        return String(self.prefix(length))
    }
}
