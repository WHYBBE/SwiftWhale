import SwiftUI

struct MachineListView: View {
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    var body: some View {
        VStack {
            Table(appState.machines, selection: $appState.selectedMachineId) {
                TableColumn("\(L("col.name", locale: locale))") { m in
                    HStack {
                        Text(m.id)
                        if m.id == appState.defaultMachineId {
                            Image(systemName: "star.fill")
                                .foregroundStyle(.yellow)
                                .font(.caption)
                        }
                    }
                }.width(min: 120)

                TableColumn("\(L("col.image", locale: locale))") { m in
                    Text(m.configuration.image.reference)
                }.width(min: 150)

                TableColumn("\(L("col.state", locale: locale))") { m in
                    HStack {
                        StatusDot(status: m.status)
                        LocalizedText(m.status.localizationKey)
                    }
                }.width(min: 80)

                TableColumn("\(L("col.ip", locale: locale))") { m in
                    Text(m.ipAddress ?? "-")
                }.width(min: 100)

                TableColumn("\(L("col.cpus", locale: locale))") { m in
                    Text("\(m.bootConfig.cpus)")
                }.width(min: 40)

                TableColumn("\(L("col.memory", locale: locale))") { m in
                    Text(m.bootConfig.memory)
                }.width(min: 70)

                TableColumn("\(L("col.dns", locale: locale))") { m in
                    Text(m.configuration.dnsName)
                }.width(min: 120)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedMachineId,
               let machine = appState.machines.first(where: { $0.id == selectedId }) {
                MachineDetailView(machine: machine, appState: appState)
                    .id(machine.id)
            }
        }
    }
}

struct MachineDetailView: View {
    let machine: MachineSnapshot
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    @State private var errorMessage: String?
    @State private var isBooting = false
    @State private var isLoading = false
    @State private var loadingAction = ""
    @State private var showEditConfig = false
    @State private var showTerminal = false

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
                LabeledContent(L("machine.image", locale: locale), value: machine.configuration.image.reference)
                LabeledContent(L("col.os", locale: locale), value: machine.configuration.platform.os)
                LabeledContent(L("machine.status", locale: locale), value: L(machine.status.localizationKey, locale: locale))
            }

            HStack(spacing: 16) {
                LabeledContent(L("col.cpus", locale: locale), value: "\(machine.bootConfig.cpus)")
                LabeledContent(L("col.memory", locale: locale), value: machine.bootConfig.memory)
                if let ip = machine.ipAddress { LabeledContent(L("col.ip", locale: locale), value: ip) }
                LabeledContent(L("col.dns", locale: locale), value: machine.configuration.dnsName)
                LabeledContent(L("machine.initialized", locale: locale), value: machine.initialized ? L("common.yes", locale: locale) : L("common.no", locale: locale))
            }

            LabeledContent(L("machine.user", locale: locale), value: "\(machine.configuration.userSetup.username) (\(machine.configuration.userSetup.uid):\(machine.configuration.userSetup.gid))")
            LabeledContent(L("machine.home_mount", locale: locale), value: machine.bootConfig.homeMount)

            Divider()

            HStack(spacing: 8) {
                if machine.status == .stopped {
                    Button { Task { await bootMachine() } } label: { LocalizedText("machine.boot") }
                        .buttonStyle(.borderedProminent)
                        .disabled(isBooting || isLoading)
                }

                if machine.status == .running {
                    Button { Task { await stopMachine() } } label: { LocalizedText("container.stop") }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                }

                Button { Task { await deleteMachine() } } label: { LocalizedText("common.delete") }
                    .buttonStyle(.bordered).tint(.red)
                    .disabled(isLoading)

                if machine.id != appState.defaultMachineId {
                    Button { Task { await setDefault() } } label: { LocalizedText("machine.set_default") }
                        .buttonStyle(.bordered)
                        .disabled(isLoading)
                }

                Button { showEditConfig = true } label: { LocalizedText("machine.edit_config") }
                    .buttonStyle(.bordered)
                    .disabled(isLoading)

                Button { showTerminal = true } label: { LocalizedText("container.attach") }
                    .buttonStyle(.bordered)
                    .disabled(isLoading)

                Button { quickConnect() } label: { LocalizedText("container.quick_connect") }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoading)
            }

        if isBooting { ProgressView(L("machine.checking_image", locale: locale)) }
        if isLoading { ProgressView(loadingAction) }

        if let err = errorMessage {
            Text(err).foregroundStyle(.red).font(.caption)
        }
    }.padding()
        .sheet(isPresented: $showEditConfig) {
            MachineEditConfigView(machine: machine, appState: appState)
        }
        .sheet(isPresented: $showTerminal) {
            MachineTerminalView(machine: machine)
        }
    }

    func bootMachine() async {
        isBooting = true
        errorMessage = nil
        let hasInit = try? await checkImageHasSbinInit(machine.configuration.image.reference)
        isBooting = false
        if hasInit != true {
            errorMessage = String(format: L("machine.no_sbin_init", locale: locale), machine.configuration.image.reference)
            appState.toast = ToastMessage(text: errorMessage!, icon: "exclamationmark.triangle.fill", color: .error)
            return
        }
        isLoading = true
        loadingAction = L("machine.boot", locale: locale)
        do {
            try await appState.services.bootMachine(id: machine.id)
            appState.machines = try await appState.services.listMachines()
            appState.toast = ToastMessage(text: L("toast.machine.booted", locale: locale), icon: "play.circle.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func checkImageHasSbinInit(_ imageRef: String) async throws -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "run", "--rm", imageRef, "/bin/sh", "-c", "test -f /sbin/init"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    func stopMachine() async {
        isLoading = true
        loadingAction = L("container.stop", locale: locale)
        errorMessage = nil
        do {
            try await appState.services.stopMachine(id: machine.id)
            appState.machines = try await appState.services.listMachines()
            appState.toast = ToastMessage(text: L("toast.machine.stopped", locale: locale), icon: "stop.circle.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func deleteMachine() async {
        isLoading = true
        loadingAction = L("common.delete", locale: locale)
        errorMessage = nil
        do {
            try await appState.services.deleteMachine(id: machine.id)
            appState.machines = try await appState.services.listMachines()
            appState.selectedMachineId = nil
            appState.toast = ToastMessage(text: L("toast.machine.deleted", locale: locale), icon: "trash.circle.fill", color: .success)
        } catch {
            errorMessage = error.localizedDescription
            appState.toast = ToastMessage(text: error.localizedDescription, icon: "xmark.circle.fill", color: .error)
        }
        isLoading = false
    }

    func setDefault() async {
        do {
            try await appState.services.setDefaultMachine(id: machine.id)
            appState.defaultMachineId = try await appState.services.getDefaultMachine()
        } catch { errorMessage = error.localizedDescription }
    }

    func quickConnect() {
        let config = AppSettings.defaultExecConfig
        var full = "container machine run -n \(machine.id) -i -t"
        if config.asRoot { full += " --root" }
        else if !config.user.isEmpty { full += " -u \(config.user)" }
        if !config.workdir.isEmpty { full += " -w \(config.workdir)" }
        for env in config.envVars.split(separator: ",") {
            let t = env.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { full += " -e \(t)" }
        }
        if !config.command.isEmpty { full += " -- \(config.command)" }
        let result = AppSettings.openInTerminal(command: full)
        if !result.success { errorMessage = result.error }
    }
}

struct MachineEditConfigView: View {
    let machine: MachineSnapshot
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var cpus: Int
    @State private var memory: String
    @State private var homeMount: String
    @State private var virtualization: Bool
    @State private var kernel: String
    @State private var errorMessage: String?
    @State private var isLoading = false

    init(machine: MachineSnapshot, appState: AppState) {
        self.machine = machine
        self.appState = appState
        _cpus = State(initialValue: machine.bootConfig.cpus)
        _memory = State(initialValue: machine.bootConfig.memory)
        _homeMount = State(initialValue: machine.bootConfig.homeMount)
        _virtualization = State(initialValue: machine.bootConfig.virtualization)
        _kernel = State(initialValue: machine.bootConfig.kernelPath ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(L("machine.edit_config", locale: locale)) — \(machine.id)")
                .font(.headline)

            Form {
                Stepper {
                    Text("\(L("col.cpus", locale: locale)): \(cpus)")
                } onIncrement: { cpus += 1 } onDecrement: { cpus = max(1, cpus - 1) }

                TextField(L("col.memory", locale: locale), text: $memory, prompt: Text("e.g. 8G, 2G"))

                Picker(L("machine.home_mount", locale: locale), selection: $homeMount) {
                    Text("ro").tag("ro")
                    Text("rw").tag("rw")
                    Text("none").tag("none")
                }

                Toggle("Virtualization", isOn: $virtualization)

                TextField("Kernel path", text: $kernel, prompt: Text("custom kernel, empty = default"))
            }
            .formStyle(.grouped)

            if isLoading {
                ProgressView()
            }

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await apply() } } label: { LocalizedText("machine.apply") }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoading)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 500)
    }

    func apply() async {
        isLoading = true
        errorMessage = nil
        do {
            let origKernel = machine.bootConfig.kernelPath ?? ""
            try await appState.services.setMachineConfig(
                id: machine.id,
                cpus: cpus != machine.bootConfig.cpus ? cpus : nil,
                memory: memory != machine.bootConfig.memory ? memory : nil,
                homeMount: homeMount != machine.bootConfig.homeMount ? homeMount : nil,
                virtualization: virtualization != machine.bootConfig.virtualization ? virtualization : nil,
                kernel: kernel != origKernel ? kernel : nil
            )
            appState.machines = try await appState.services.listMachines()
            appState.toast = ToastMessage(text: L("machine.config_updated", locale: locale), icon: "gearshape.circle.fill", color: .success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct MachineTerminalView: View {
    let machine: MachineSnapshot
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
            Text("\(L("container.exec_in", locale: locale)) \(machine.id)")
                .font(.headline)

            Form {
                TextField(L("container.command", locale: locale), text: $command, prompt: Text("login shell"))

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
        var cmd = "container machine run -n \(machine.id) -i -t"
        if asRoot { cmd += " --root" }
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
        let exec = command.trimmingCharacters(in: .whitespaces)
        if !exec.isEmpty {
            cmd += " -- \(exec)"
        }

        let result = AppSettings.openInTerminal(command: cmd)
        if result.success {
            dismiss()
        } else {
            errorMessage = result.error
        }
    }
}

struct CreateMachineView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var name = ""
    @State private var image = "ubuntu:22.04"
    @State private var cpus = 4
    @State private var memoryMB = 1024
    @State private var homeMount = "ro"
    @State private var setDefault = true
    @State private var errorMessage: String?
    @State private var isCreating = false
    @State private var isChecking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LocalizedText("machine.create").font(.headline)

            Form {
                TextField(L("machine.name", locale: locale), text: $name, prompt: Text(L("machine.name_hint", locale: locale)))
                TextField(L("col.image", locale: locale), text: $image)

                Stepper {
                    Text("\(L("container.cpus_label", locale: locale)): \(cpus)")
                } onIncrement: { cpus += 1 } onDecrement: { cpus = max(1, cpus - 1) }

                Stepper {
                    Text("\(L("container.memory_label", locale: locale)): \(memoryMB)")
                } onIncrement: { memoryMB += 256; memoryMB = min(65536, memoryMB) } onDecrement: { memoryMB -= 256; memoryMB = max(256, memoryMB) }

                Picker(L("machine.home_mount", locale: locale), selection: $homeMount) {
                    Text(L("machine.read_only", locale: locale)).tag("ro")
                    Text(L("machine.read_write", locale: locale)).tag("rw")
                    Text(L("machine.none", locale: locale)).tag("none")
                }
                Toggle(L("machine.set_as_default", locale: locale), isOn: $setDefault)
            }.formStyle(.grouped)

            if isCreating { ProgressView(L("machine.creating", locale: locale)) }
            if isChecking { ProgressView(L("machine.checking_image", locale: locale)) }
            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await createMachine() } } label: { LocalizedText("machine.create_boot") }
                    .buttonStyle(.borderedProminent).disabled(isCreating)
            }

            if let err = errorMessage { Text(err).foregroundStyle(.red).font(.caption) }
        }.padding().frame(width: 500)
    }

    func createMachine() async {
        isCreating = true
        isChecking = true
        errorMessage = nil
        do {
            let machineId = name.isEmpty ? image.split(separator: ":").first?.split(separator: "/").last?.lowercased() ?? UUID().uuidString.lowercased() : name

            let hasInit = try await checkImageHasSbinInit(image)
            isChecking = false
            if !hasInit {
                errorMessage = String(format: L("machine.no_sbin_init", locale: locale), image)
                isCreating = false
                return
            }

            let config = MachineConfiguration(
                id: machineId,
                image: ImageDescription(reference: image, descriptor: DescriptorInfo(digest: "", mediaType: "")),
                platform: PlatformInfo.current,
                userSetup: UserSetup(username: NSUserName(), uid: getuid(), gid: getgid())
            )

            let bootConfig = MachineBootConfig(
                cpus: cpus,
                memory: "\(memoryMB)mb",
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

    func checkImageHasSbinInit(_ imageRef: String) async throws -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "run", "--rm", imageRef, "/bin/sh", "-c", "test -f /sbin/init"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
