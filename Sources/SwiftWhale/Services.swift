import Foundation

struct ToastMessage: Identifiable {
    let id = UUID()
    var text: String
    var icon: String
    var color: ToastColor
}

enum ToastColor {
    case success, error

    var swiftUIColor: String {
        switch self {
        case .success: "green"
        case .error: "red"
        }
    }
}

@MainActor
@Observable
class AppState {
    var selectedSection: NavigationSection = .containers
    var servicesRunning = true
    var health: SystemHealth?
    var errorMessage: String?
    var isRefreshing = false

    var containers: [ContainerSnapshot] = []
    var selectedContainerId: String?
    var containerStats: ContainerStats?

    var images: [ImageDescription] = []
    var selectedImageId: String?

    var networks: [NetworkResource] = []
    var selectedNetworkId: String?

    var volumes: [VolumeResource] = []
    var selectedVolumeId: String?

    var machines: [MachineSnapshot] = []
    var defaultMachineId: String?
    var selectedMachineId: String?

    var diskUsage: DiskUsageStats?

    var builderStatus: RuntimeStatus = .unknown

    var registryLogins: [RegistryLoginInfo] = []

    var showCreateContainer = false
    var showCreateNetwork = false
    var showCreateVolume = false
    var showCreateMachine = false
    var showPullImage = false
    var showRunContainer = false
    var showExecContainer = false
    var showLogsViewer = false
    var showStatsViewer = false

    var logsContent: String = ""

    var searchText = ""

    var toast: ToastMessage?

    let services = Services()

    struct RegistryLoginInfo: Identifiable {
        let id = UUID()
        var hostname: String
        var username: String
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        errorMessage = nil

        do {
            let health = try await services.checkHealth()
            self.health = health
            self.servicesRunning = true
        } catch {
            self.servicesRunning = false
            self.errorMessage = error.localizedDescription
            isRefreshing = false
            return
        }

        do {
            self.containers = try await services.listContainers()
            NSLog("SwiftWhale containers count: \(self.containers.count)")
        } catch {
            NSLog("SwiftWhale list containers error: \(error)")
            self.errorMessage = error.localizedDescription
        }

        do {
            self.images = try await services.listImages()
            NSLog("SwiftWhale images count: \(self.images.count)")
        } catch {
            NSLog("SwiftWhale list images error: \(error)")
            self.errorMessage = error.localizedDescription
        }

        do {
            self.networks = try await services.listNetworks()
            NSLog("SwiftWhale networks count: \(self.networks.count)")
        } catch { NSLog("SwiftWhale networks error: \(error)") }

        do {
            self.volumes = try await services.listVolumes()
            NSLog("SwiftWhale volumes count: \(self.volumes.count)")
        } catch { NSLog("SwiftWhale volumes error: \(error)") }

        do {
            self.machines = try await services.listMachines()
            NSLog("SwiftWhale machines count: \(self.machines.count)")
        } catch { NSLog("SwiftWhale machines error: \(error)") }

        do {
            self.defaultMachineId = try await services.getDefaultMachine()
        } catch {}

        do {
            self.builderStatus = await services.getBuilderStatus()
        } catch {}

        do {
            self.diskUsage = try await services.getDiskUsage()
        } catch {}

        isRefreshing = false
    }
}

enum NavigationSection: String, CaseIterable, Identifiable {
    case containers = "Containers"
    case machines = "Machines"
    case images = "Images"
    case networks = "Networks"
    case volumes = "Volumes"
    case builder = "Builder"
    case registry = "Registry"
    case system = "System"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .containers: "section.containers"
        case .images: "section.images"
        case .networks: "section.networks"
        case .volumes: "section.volumes"
        case .machines: "section.machines"
        case .builder: "section.builder"
        case .registry: "section.registry"
        case .system: "section.system"
        }
    }

    var iconName: String {
        switch self {
        case .containers: "cube.box"
        case .images: "photo.stack"
        case .networks: "network"
        case .volumes: "externaldrive"
        case .machines: "desktopcomputer"
        case .builder: "hammer"
        case .registry: "lock.shield"
        case .system: "gearshape"
        }
    }
}

@MainActor
@Observable
class Services {
    static let shared = Services()

    let apiClient = XPCClient(service: "com.apple.container.apiserver")
    let imageClient = XPCClient(service: "com.apple.container.core.container-core-images")
    let machineClient = XPCClient(service: "com.apple.container.core.machine-apiserver")

    func checkHealth() async throws -> SystemHealth {
        let msg = XPCMessage(route: APIRoute.ping.rawValue)
        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }

        guard let appRoot = response.string(key: XPCKeys.appRoot.rawValue) else {
            throw XPCError.internalError("failed to decode appRoot in health check")
        }
        guard let installRoot = response.string(key: XPCKeys.installRoot.rawValue) else {
            throw XPCError.internalError("failed to decode installRoot in health check")
        }
        let logRoot = response.string(key: XPCKeys.logRoot.rawValue)
        guard let apiServerVersion = response.string(key: XPCKeys.apiServerVersion.rawValue) else {
            throw XPCError.internalError("failed to decode apiServerVersion in health check")
        }
        guard let apiServerCommit = response.string(key: XPCKeys.apiServerCommit.rawValue) else {
            throw XPCError.internalError("failed to decode apiServerCommit in health check")
        }
        guard let apiServerBuild = response.string(key: XPCKeys.apiServerBuild.rawValue) else {
            throw XPCError.internalError("failed to decode apiServerBuild in health check")
        }
        guard let apiServerAppName = response.string(key: XPCKeys.apiServerAppName.rawValue) else {
            throw XPCError.internalError("failed to decode apiServerAppName in health check")
        }
        return SystemHealth(
            appRoot: appRoot,
            installRoot: installRoot,
            logRoot: logRoot,
            apiServerVersion: apiServerVersion,
            apiServerCommit: apiServerCommit,
            apiServerBuild: apiServerBuild,
            apiServerAppName: apiServerAppName
        )
    }

    func listContainers(all: Bool = true) async throws -> [ContainerSnapshot] {
        let filters = all ? ContainerListFilters.all : ContainerListFilters(status: .running)
        let filtersWithoutMachines = filters.withoutMachines()
        let filterData = try JSONEncoder().encode(filtersWithoutMachines)

        let msg = XPCMessage(route: APIRoute.containerList.rawValue)
        msg.set(key: XPCKeys.listFilters.rawValue, value: filterData)

        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }

        let data = response.dataNoCopy(key: XPCKeys.containers.rawValue)
        guard let data else { return [] }
        do {
            return try JSONDecoder().decode([ContainerSnapshot].self, from: data)
        } catch {
            NSLog("SwiftWhale container decode error: \(error)")
            if let jsonString = String(data: data, encoding: .utf8) {
                NSLog("SwiftWhale container JSON FULL: \(jsonString)")
            }
            throw error
        }
    }

    func getContainer(id: String) async throws -> ContainerSnapshot {
        let filters = ContainerListFilters(ids: [id])
        let filterData = try JSONEncoder().encode(filters)

        let msg = XPCMessage(route: APIRoute.containerList.rawValue)
        msg.set(key: XPCKeys.listFilters.rawValue, value: filterData)

        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }

        let data = response.dataNoCopy(key: XPCKeys.containers.rawValue)
        guard let data else {
            throw XPCError.notFound("Container \(id) not found")
        }
        let containers = try JSONDecoder().decode([ContainerSnapshot].self, from: data)
        guard let c = containers.first else {
            throw XPCError.notFound("Container \(id) not found")
        }
        return c
    }

    func createContainer(config: ContainerConfiguration, kernel: KernelInfo, initImage: String?) async throws {
        let msg = XPCMessage(route: APIRoute.containerCreate.rawValue)
        let configData = try JSONEncoder().encode(config)
        let kernelData = try JSONEncoder().encode(kernel)
        let optionsData = try JSONEncoder().encode(ContainerCreateOptions(autoRemove: false))
        msg.set(key: XPCKeys.containerConfig.rawValue, value: configData)
        msg.set(key: XPCKeys.kernel.rawValue, value: kernelData)
        msg.set(key: XPCKeys.containerOptions.rawValue, value: optionsData)
        if let initImage {
            msg.set(key: XPCKeys.initImage.rawValue, value: initImage)
        }
        let response = try await apiClient.send(msg)
        if let err = response.error() { throw err }
    }

    func startContainer(id: String) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "start", id]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("start failed: \(output)")
        }
    }

    func stopContainer(id: String, timeout: Int32 = 5, signal: String? = nil) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        var args = ["container", "stop"]
        if let signal { args += ["--signal", signal] }
        args.append(id)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("stop failed: \(output)")
        }
    }

    func killContainer(id: String, signal: String = "KILL") async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "kill", id]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("kill failed: \(output)")
        }
    }

    func deleteContainer(id: String, force: Bool = false) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        var args = ["container", "rm"]
        if force { args.append("--force") }
        args.append(id)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("delete failed: \(output)")
        }
    }

    func getContainerStats(id: String) async throws -> ContainerStats {
        let msg = XPCMessage(route: APIRoute.containerStats.rawValue)
        msg.set(key: XPCKeys.id.rawValue, value: id)
        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.statistics.rawValue)
        guard let data else {
            throw XPCError.internalError("No stats data")
        }
        return try JSONDecoder().decode(ContainerStats.self, from: data)
    }

    func listImages() async throws -> [ImageDescription] {
        let msg = XPCMessage(route: ImageRoute.imageList.rawValue)
        let response = try await imageClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: "imageDescriptions")
        guard let data else { return [] }
        do {
            return try JSONDecoder().decode([ImageDescription].self, from: data)
        } catch {
            NSLog("SwiftWhale image decode error: \(error)")
            throw error
        }
    }

    func deleteImage(reference: String) async throws {
        let msg = XPCMessage(route: ImageRoute.imageDelete.rawValue)
        msg.set(key: "reference", value: reference)
        let response = try await imageClient.send(msg)
        if let err = response.error() { throw err }
    }

    func tagImage(source: String, target: String) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "image", "tag", source, target]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("tag failed: \(output)")
        }
    }

    func listNetworks() async throws -> [NetworkResource] {
        let msg = XPCMessage(route: APIRoute.networkList.rawValue)
        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.networkResources.rawValue)
        guard let data else { NSLog("SwiftWhale: no networkResources key in response"); return [] }
        do {
            return try JSONDecoder().decode([NetworkResource].self, from: data)
        } catch {
            NSLog("SwiftWhale network decode error: \(error)")
            NSLog("SwiftWhale network JSON: \(String(data: data, encoding: .utf8)?.prefix(1000) ?? "nil")")
            throw error
        }
    }

    func createNetwork(config: NetworkConfiguration) async throws -> NetworkResource {
        let msg = XPCMessage(route: APIRoute.networkCreate.rawValue)
        let configData = try JSONEncoder().encode(config)
        msg.set(key: XPCKeys.networkConfig.rawValue, value: configData)
        let response = try await apiClient.send(msg)
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.networkResource.rawValue)
        guard let data else {
            throw XPCError.internalError("No network resource in response")
        }
        return try JSONDecoder().decode(NetworkResource.self, from: data)
    }

    func deleteNetwork(id: String) async throws {
        let msg = XPCMessage(route: APIRoute.networkDelete.rawValue)
        msg.set(key: XPCKeys.networkId.rawValue, value: id)
        let response = try await apiClient.send(msg)
        if let err = response.error() { throw err }
    }

    func listVolumes() async throws -> [VolumeResource] {
        let msg = XPCMessage(route: APIRoute.volumeList.rawValue)
        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.volumes.rawValue)
        guard let data else { NSLog("SwiftWhale: no volumes key in response"); return [] }
        do {
            return try JSONDecoder().decode([VolumeResource].self, from: data)
        } catch {
            NSLog("SwiftWhale volume decode error: \(error)")
            NSLog("SwiftWhale volume JSON: \(String(data: data, encoding: .utf8)?.prefix(1000) ?? "nil")")
            throw error
        }
    }

    func createVolume(name: String, driver: String = "local", size: UInt64? = nil, labels: [String: String] = [:]) async throws -> VolumeConfiguration {
        let msg = XPCMessage(route: APIRoute.volumeCreate.rawValue)
        msg.set(key: XPCKeys.volumeName.rawValue, value: name)
        msg.set(key: XPCKeys.volumeDriver.rawValue, value: driver)
        if let size { msg.set(key: XPCKeys.volumeSize.rawValue, value: size) }
        let labelsData = try JSONEncoder().encode(labels)
        msg.set(key: XPCKeys.volumeLabels.rawValue, value: labelsData)
        let response = try await apiClient.send(msg)
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.volume.rawValue)
        guard let data else {
            throw XPCError.internalError("No volume data in response")
        }
        return try JSONDecoder().decode(VolumeConfiguration.self, from: data)
    }

    func deleteVolume(name: String) async throws {
        let msg = XPCMessage(route: APIRoute.volumeDelete.rawValue)
        msg.set(key: XPCKeys.volumeName.rawValue, value: name)
        let response = try await apiClient.send(msg)
        if let err = response.error() { throw err }
    }

    func listMachines() async throws -> [MachineSnapshot] {
        let msg = XPCMessage(route: MachineRoute.listMachine.rawValue)
        let response = try await machineClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: MachineKeys.machines.rawValue)
        guard let data else { NSLog("SwiftWhale: no machines key in response"); return [] }
        do {
            return try JSONDecoder().decode([MachineSnapshot].self, from: data)
        } catch {
            NSLog("SwiftWhale machine decode error: \(error)")
            NSLog("SwiftWhale machine JSON: \(String(data: data, encoding: .utf8)?.prefix(1000) ?? "nil")")
            throw error
        }
    }

    func getDefaultMachine() async throws -> String? {
        let msg = XPCMessage(route: MachineRoute.getDefault.rawValue)
        let response = try await machineClient.send(msg, responseTimeout: .seconds(10))
        return response.string(key: MachineKeys.id.rawValue)
    }

    func bootMachine(id: String) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "machine", "run", "-n", id, "-d", "/bin/true"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("boot failed: \(output)")
        }
    }

    func stopMachine(id: String) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "machine", "stop", id]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("stop failed: \(output)")
        }
    }

    func deleteMachine(id: String) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "machine", "rm", id]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw XPCError.routeError("delete failed: \(output)")
        }
    }

    func setDefaultMachine(id: String) async throws {
        let msg = XPCMessage(route: MachineRoute.setDefault.rawValue)
        msg.set(key: MachineKeys.id.rawValue, value: id)
        let response = try await machineClient.send(msg)
        if let err = response.error() { throw err }
    }

    func createMachine(configuration: MachineConfiguration, bootConfig: MachineBootConfig) async throws {
        let msg = XPCMessage(route: MachineRoute.createMachine.rawValue)
        let configData = try JSONEncoder().encode(configuration)
        let bootData = try JSONEncoder().encode(bootConfig)
        msg.set(key: MachineKeys.machineConfig.rawValue, value: configData)
        msg.set(key: MachineKeys.bootConfig.rawValue, value: bootData)
        let response = try await machineClient.send(msg, responseTimeout: .seconds(30))
        if let err = response.error() { throw err }
    }

    func inspectMachine(id: String) async throws -> MachineSnapshot {
        let msg = XPCMessage(route: MachineRoute.inspectMachine.rawValue)
        msg.set(key: MachineKeys.id.rawValue, value: id)
        let response = try await machineClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: MachineKeys.snapshot.rawValue)
        guard let data else {
            throw XPCError.internalError("No machine snapshot in response")
        }
        return try JSONDecoder().decode(MachineSnapshot.self, from: data)
    }

    func getDiskUsage() async throws -> DiskUsageStats {
        let msg = XPCMessage(route: APIRoute.systemDiskUsage.rawValue)
        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.diskUsageStats.rawValue)
        guard let data else {
            throw XPCError.internalError("No disk usage data")
        }
        return try JSONDecoder().decode(DiskUsageStats.self, from: data)
    }

    func getDefaultKernel() async throws -> KernelInfo {
        let msg = XPCMessage(route: APIRoute.getDefaultKernel.rawValue)
        let platformData = try JSONEncoder().encode(PlatformInfo.current)
        msg.set(key: XPCKeys.systemPlatform.rawValue, value: platformData)
        let response = try await apiClient.send(msg, responseTimeout: .seconds(10))
        if let err = response.error() { throw err }
        let data = response.dataNoCopy(key: XPCKeys.kernel.rawValue)
        guard let data else {
            throw XPCError.internalError("No kernel data")
        }
        return try JSONDecoder().decode(KernelInfo.self, from: data)
    }

    func getBuilderStatus() async -> RuntimeStatus {
        do {
            let c = try await getContainer(id: "buildkit")
            return c.status
        } catch {
            return .unknown
        }
    }

    func stopBuilder() async throws {
        try await stopContainer(id: "buildkit")
    }

    func deleteBuilder(force: Bool = false) async throws {
        try await deleteContainer(id: "buildkit", force: force)
    }

    func getContainerLogs(id: String) async throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "logs", id]
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
