import SwiftUI

struct MachineListView: View {
    @Bindable var appState: AppState
    var body: some View {
        VStack {
            Table(appState.machines, selection: $appState.selectedMachineId) {
                TableColumn("Name") { m in
                    HStack {
                        Text(m.id)
                        if m.id == appState.defaultMachineId {
                            Image(systemName: "star.fill")
                                .foregroundStyle(.yellow)
                                .font(.caption)
                        }
                    }
                }.width(min: 120)

                TableColumn("Image") { m in
                    Text(m.configuration.image.reference)
                }.width(min: 150)

                TableColumn("State") { m in
                    HStack {
                        StatusDot(status: m.status)
                        Text(m.status.rawValue)
                    }
                }.width(min: 80)

                TableColumn("IP") { m in
                    Text(m.ipAddress ?? "-")
                }.width(min: 100)

                TableColumn("CPUs") { m in
                    Text("\(m.bootConfig.cpus)")
                }.width(min: 40)

                TableColumn("Memory") { m in
                    Text(ByteCountFormatter.string(fromByteCount: Int64(m.bootConfig.memoryInBytes), countStyle: .memory))
                }.width(min: 70)

                TableColumn("DNS") { m in
                    Text(m.configuration.dnsName)
                }.width(min: 120)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedMachineId,
               let machine = appState.machines.first(where: { $0.id == selectedId }) {
                MachineDetailView(machine: machine, appState: appState)
            }
        }
    }
}

struct MachineDetailView: View {
    let machine: MachineSnapshot
    @Bindable var appState: AppState
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(machine.id).font(.headline)
                Spacer()
                if machine.id == appState.defaultMachineId {
                    Image(systemName: "star.fill").foregroundStyle(.yellow)
                }
            }

            HStack(spacing: 16) {
                LabeledContent("Image", value: machine.configuration.image.reference)
                LabeledContent("OS", value: machine.configuration.platform.os)
                LabeledContent("Status", value: machine.status.rawValue)
            }

            HStack(spacing: 16) {
                LabeledContent("CPUs", value: "\(machine.bootConfig.cpus)")
                LabeledContent("Memory", value: ByteCountFormatter.string(fromByteCount: Int64(machine.bootConfig.memoryInBytes), countStyle: .memory))
                if let ip = machine.ipAddress { LabeledContent("IP", value: ip) }
                LabeledContent("DNS", value: machine.configuration.dnsName)
                LabeledContent("Initialized", value: machine.initialized ? "Yes" : "No")
            }

            LabeledContent("User", value: "\(machine.configuration.userSetup.username) (\(machine.configuration.userSetup.uid):\(machine.configuration.userSetup.gid))")
            LabeledContent("Home Mount", value: machine.bootConfig.homeMount)

            Divider()

            HStack(spacing: 8) {
                if machine.status == .stopped {
                    Button("Boot") {
                        Task {
                            do {
                                try await appState.services.bootMachine(id: machine.id)
                                appState.machines = try await appState.services.listMachines()
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }.buttonStyle(.borderedProminent)
                }

                if machine.status == .running {
                    Button("Stop") {
                        Task {
                            do {
                                try await appState.services.stopMachine(id: machine.id)
                                appState.machines = try await appState.services.listMachines()
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }.buttonStyle(.bordered)
                }

                Button("Delete") {
                    Task {
                        do {
                            try await appState.services.deleteMachine(id: machine.id)
                            appState.machines = try await appState.services.listMachines()
                            appState.selectedMachineId = nil
                        } catch { errorMessage = error.localizedDescription }
                    }
                }.buttonStyle(.bordered).tint(.red)

                if machine.id != appState.defaultMachineId {
                    Button("Set Default") {
                        Task {
                            do {
                                try await appState.services.setDefaultMachine(id: machine.id)
                                appState.defaultMachineId = try await appState.services.getDefaultMachine()
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }.buttonStyle(.bordered)
                }
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }.padding()
    }
}

struct CreateMachineView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var image = "ubuntu:22.04"
    @State private var cpus = 4
    @State private var memoryMB = 1024
    @State private var homeMount = "ro"
    @State private var setDefault = true
    @State private var errorMessage: String?
    @State private var isCreating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create Machine").font(.headline)

            Form {
                TextField("Name", text: $name, prompt: Text("Derived from image"))
                TextField("Image", text: $image)
                Stepper("CPUs: \(cpus)", value: $cpus, in: 1...16)
                Stepper("Memory (MB): \(memoryMB)", value: $memoryMB, in: 256...65536, step: 256)
                Picker("Home Mount", selection: $homeMount) {
                    Text("Read-only").tag("ro")
                    Text("Read-write").tag("rw")
                    Text("None").tag("none")
                }
                Toggle("Set as Default", isOn: $setDefault)
            }.formStyle(.grouped)

            if isCreating { ProgressView("Creating machine...") }

            HStack {
                Button("Cancel") { dismiss() }
                Button("Create & Boot") {
                    Task { await createMachine() }
                }.buttonStyle(.borderedProminent).disabled(isCreating)
            }

            if let err = errorMessage { Text(err).foregroundStyle(.red).font(.caption) }
        }.padding().frame(width: 500)
    }

    func createMachine() async {
        isCreating = true
        errorMessage = nil
        do {
            let machineId = name.isEmpty ? image.split(separator: ":").first?.split(separator: "/").last?.lowercased() ?? UUID().uuidString.lowercased() : name

            let config = MachineConfiguration(
                id: machineId,
                image: ImageDescription(reference: image, descriptor: DescriptorInfo(digest: "", mediaType: "")),
                platform: PlatformInfo.current,
                userSetup: UserSetup(username: NSUserName(), uid: getuid(), gid: getgid())
            )

            let bootConfig = MachineBootConfig(
                cpus: cpus,
                memoryInBytes: UInt64(memoryMB) * 1024 * 1024,
                homeMount: homeMount
            )

            try await appState.services.createMachine(configuration: config, bootConfig: bootConfig)

            if setDefault {
                try await appState.services.setDefaultMachine(id: machineId)
            }

            try await appState.services.bootMachine(id: machineId)

            appState.machines = try await appState.services.listMachines()
            appState.defaultMachineId = try await appState.services.getDefaultMachine()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isCreating = false
    }
}
