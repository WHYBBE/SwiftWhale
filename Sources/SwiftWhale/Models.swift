import Foundation

enum RuntimeStatus: String, Codable, CaseIterable, Sendable {
    case unknown, stopped, running, stopping

    var localizationKey: String {
        switch self {
        case .running: "status.running"
        case .stopped: "status.stopped"
        case .stopping: "status.stopping"
        case .unknown: "status.unknown"
        }
    }
}

struct ContainerSnapshot: Codable, Sendable, Identifiable {
    var configuration: ContainerConfiguration
    var status: RuntimeStatus
    var networks: [Attachment]
    var startedDate: Date?

    var id: String { configuration.id }
}

struct ContainerConfiguration: Codable, Sendable {
    var id: String
    var image: ImageDescription
    var initProcess: ProcessConfiguration
    var mounts: [FilesystemMount] = []
    var publishedPorts: [PublishPort] = []
    var publishedSockets: [PublishSocket] = []
    var labels: [String: String] = [:]
    var sysctls: [String: String] = [:]
    var networks: [AttachmentConfiguration] = []
    var dns: DNSConfiguration?
    var rosetta: Bool = false
    var platform: PlatformInfo = .current
    var resources: ResourceConfig = .init()
    var runtimeHandler: String = "container-runtime-linux"
    var virtualization: Bool = false
    var ssh: Bool = false
    var readOnly: Bool = false
    var useInit: Bool = false
    var capAdd: [String] = []
    var capDrop: [String] = []
    var shmSize: UInt64?
    var stopSignal: String?
    var creationDate: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, image, initProcess, mounts, publishedPorts, publishedSockets
        case labels, sysctls, networks, dns, rosetta, platform, resources
        case runtimeHandler, virtualization, ssh, readOnly, useInit
        case capAdd, capDrop, shmSize, stopSignal, creationDate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        image = try c.decode(ImageDescription.self, forKey: .image)
        initProcess = try c.decode(ProcessConfiguration.self, forKey: .initProcess)
        mounts = try c.decodeIfPresent([FilesystemMount].self, forKey: .mounts) ?? []
        publishedPorts = try c.decodeIfPresent([PublishPort].self, forKey: .publishedPorts) ?? []
        publishedSockets = try c.decodeIfPresent([PublishSocket].self, forKey: .publishedSockets) ?? []
        labels = try c.decodeIfPresent([String: String].self, forKey: .labels) ?? [:]
        sysctls = try c.decodeIfPresent([String: String].self, forKey: .sysctls) ?? [:]
        networks = try c.decodeIfPresent([AttachmentConfiguration].self, forKey: .networks) ?? []
        dns = try c.decodeIfPresent(DNSConfiguration.self, forKey: .dns)
        rosetta = try c.decodeIfPresent(Bool.self, forKey: .rosetta) ?? false
        platform = try c.decodeIfPresent(PlatformInfo.self, forKey: .platform) ?? .current
        resources = try c.decodeIfPresent(ResourceConfig.self, forKey: .resources) ?? .init()
        runtimeHandler = try c.decodeIfPresent(String.self, forKey: .runtimeHandler) ?? "container-runtime-linux"
        virtualization = try c.decodeIfPresent(Bool.self, forKey: .virtualization) ?? false
        ssh = try c.decodeIfPresent(Bool.self, forKey: .ssh) ?? false
        readOnly = try c.decodeIfPresent(Bool.self, forKey: .readOnly) ?? false
        useInit = try c.decodeIfPresent(Bool.self, forKey: .useInit) ?? false
        capAdd = try c.decodeIfPresent([String].self, forKey: .capAdd) ?? []
        capDrop = try c.decodeIfPresent([String].self, forKey: .capDrop) ?? []
        shmSize = try c.decodeIfPresent(UInt64.self, forKey: .shmSize)
        stopSignal = try c.decodeIfPresent(String.self, forKey: .stopSignal)
        creationDate = try c.decodeIfPresent(Date.self, forKey: .creationDate) ?? Date(timeIntervalSince1970: 0)
    }

    init(id: String, image: ImageDescription, initProcess: ProcessConfiguration, networks: [AttachmentConfiguration] = [], resources: ResourceConfig = .init()) {
        self.id = id
        self.image = image
        self.initProcess = initProcess
        self.networks = networks
        self.resources = resources
    }
}

struct ProcessConfiguration: Codable, Sendable {
    var executable: String
    var arguments: [String]
    var environment: [String]
    var workingDirectory: String = "/"
    var terminal: Bool = false
    var user: ProcessUser = .id(uid: 0, gid: 0)
    var supplementalGroups: [UInt32] = []
    var rlimits: [RlimitConfig] = []

    struct RlimitConfig: Codable, Sendable {
        var limit: String
        var soft: UInt64
        var hard: UInt64
    }

    init(executable: String, arguments: [String], environment: [String], workingDirectory: String = "/", terminal: Bool = false, user: ProcessUser = .id(uid: 0, gid: 0), supplementalGroups: [UInt32] = [], rlimits: [RlimitConfig] = []) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.workingDirectory = workingDirectory
        self.terminal = terminal
        self.user = user
        self.supplementalGroups = supplementalGroups
        self.rlimits = rlimits
    }
}

enum ProcessUser: Codable, Sendable, Equatable {
    case raw(userString: String)
    case id(uid: UInt32, gid: UInt32)

    enum CodingKeys: String, CodingKey { case raw, id, uid, gid }

    init(from decoder: Decoder) throws {
        if let str = try? decoder.singleValueContainer().decode(String.self) {
            self = .raw(userString: str)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if c.contains(.raw) {
            self = .raw(userString: try c.decode(String.self, forKey: .raw))
        } else if c.contains(.id) {
            let idContainer = try c.nestedContainer(keyedBy: CodingKeys.self, forKey: .id)
            self = .id(uid: try idContainer.decode(UInt32.self, forKey: .uid), gid: try idContainer.decode(UInt32.self, forKey: .gid))
        } else if c.contains(.uid) {
            self = .id(uid: try c.decode(UInt32.self, forKey: .uid), gid: try c.decode(UInt32.self, forKey: .gid))
        } else {
            self = .id(uid: 0, gid: 0)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .raw(let s): try c.encode(s, forKey: .raw)
        case .id(let uid, let gid): var idC = c.nestedContainer(keyedBy: CodingKeys.self, forKey: .id); try idC.encode(uid, forKey: .uid); try idC.encode(gid, forKey: .gid)
        }
    }
}

struct DNSConfiguration: Codable, Sendable {
    var nameservers: [String] = ["1.1.1.1"]
    var domain: String?
    var searchDomains: [String] = []
    var options: [String] = []
}

struct ResourceConfig: Codable, Sendable {
    var cpus: Int = 4
    var memoryInBytes: UInt64 = 1073741824
    var storage: UInt64?
    var cpuOverhead: Int = 1
}

struct PlatformInfo: Codable, Sendable {
    var os: String
    var arch: String
    var operatingSystem: String
    var architecture: String
    var variant: String?

    enum CodingKeys: String, CodingKey {
        case os, arch, operatingSystem, architecture, variant
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        os = try c.decode(String.self, forKey: .os)
        architecture = try c.decode(String.self, forKey: .architecture)
        arch = try c.decodeIfPresent(String.self, forKey: .arch) ?? architecture
        operatingSystem = try c.decodeIfPresent(String.self, forKey: .operatingSystem) ?? os
        variant = try c.decodeIfPresent(String.self, forKey: .variant)
    }

    static let current = PlatformInfo(
        os: "linux",
        arch: HostArch.current.rawValue,
        operatingSystem: "linux",
        architecture: HostArch.current.rawValue,
        variant: ""
    )

    init(os: String, arch: String, operatingSystem: String, architecture: String, variant: String?) {
        self.os = os
        self.arch = arch
        self.operatingSystem = operatingSystem
        self.architecture = architecture
        self.variant = variant
    }

    enum HostArch: String, Codable {
        case arm64 = "arm64"
        case amd64 = "amd64"

        static let current: HostArch = {
            #if arch(arm64)
            return .arm64
            #else
            return .amd64
            #endif
        }()
    }
}

struct DescriptorInfo: Codable, Sendable {
    var digest: String
    var mediaType: String
    var size: Int64?
    var annotations: [String: String]?
}

struct FilesystemMount: Codable, Sendable {
    var type: FSTypeValue
    var source: String
    var destination: String
    var options: [String] = []

    enum FSTypeValue: Codable, Sendable {
        case block(format: String, cache: String, sync: String)
        case volume(name: String, format: String, cache: String, sync: String)
        case virtiofs
        case tmpfs
        case unknown(String)

        enum CodingKeys: String, CodingKey { case type, format, cache, sync, name }

        init(from decoder: Decoder) throws {
            if let str = try? decoder.singleValueContainer().decode(String.self) {
                switch str {
                case "virtiofs": self = .virtiofs
                case "tmpfs": self = .tmpfs
                default: self = .unknown(str)
                }
                return
            }
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let rawType = try c.decode(String.self, forKey: .type)
            switch rawType {
            case "block":
                self = .block(format: try c.decode(String.self, forKey: .format), cache: try c.decodeIfPresent(String.self, forKey: .cache) ?? "on", sync: try c.decodeIfPresent(String.self, forKey: .sync) ?? "fsync")
            case "volume":
                self = .volume(name: try c.decode(String.self, forKey: .name), format: try c.decode(String.self, forKey: .format), cache: try c.decodeIfPresent(String.self, forKey: .cache) ?? "on", sync: try c.decodeIfPresent(String.self, forKey: .sync) ?? "fsync")
            case "virtiofs": self = .virtiofs
            case "tmpfs": self = .tmpfs
            default: self = .unknown(rawType)
            }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .block(let f, let ca, let s): try c.encode("block", forKey: .type); try c.encode(f, forKey: .format); try c.encode(ca, forKey: .cache); try c.encode(s, forKey: .sync)
            case .volume(let n, let f, let ca, let s): try c.encode("volume", forKey: .type); try c.encode(n, forKey: .name); try c.encode(f, forKey: .format); try c.encode(ca, forKey: .cache); try c.encode(s, forKey: .sync)
            case .virtiofs: try c.encode("virtiofs", forKey: .type)
            case .tmpfs: try c.encode("tmpfs", forKey: .type)
            case .unknown(let v): try c.encode(v, forKey: .type)
            }
        }
    }
}

struct PublishPort: Codable, Sendable {
    var hostAddress: String
    var hostPort: UInt16
    var containerPort: UInt16
    var proto: String = "tcp"
    var count: UInt16 = 1
}

struct PublishSocket: Codable, Sendable {
    var containerPath: String
    var hostPath: String
    var permissions: String?
}

struct AttachmentConfiguration: Codable, Sendable {
    var network: String
    var options: [String: AttachmentOptionValue] = [:]
}

enum AttachmentOptionValue: Codable, Sendable, Equatable {
    case string(String)
    case int(Int)

    init(from decoder: Decoder) throws {
        if let str = try? decoder.singleValueContainer().decode(String.self) {
            self = .string(str)
            return
        }
        if let num = try? decoder.singleValueContainer().decode(Int.self) {
            self = .int(num)
            return
        }
        throw DecodingError.typeMismatch(AttachmentOptionValue.self, DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected String or Int"))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .int(let n): try c.encode(n)
        }
    }

    var stringValue: String {
        switch self {
        case .string(let s): s
        case .int(let n): String(n)
        }
    }
}

struct Attachment: Codable, Sendable {
    var network: String
    var ipv4Address: String?
    var ipv6Address: String?
    var ipv4Gateway: String?
    var hostname: String?
    var macAddress: String?
    var mtu: Int?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        network = try c.decodeIfPresent(String.self, forKey: .network) ?? ""
        ipv4Address = try c.decodeIfPresent(String.self, forKey: .ipv4Address)
        ipv6Address = try c.decodeIfPresent(String.self, forKey: .ipv6Address)
        ipv4Gateway = try c.decodeIfPresent(String.self, forKey: .ipv4Gateway)
        hostname = try c.decodeIfPresent(String.self, forKey: .hostname)
        macAddress = try c.decodeIfPresent(String.self, forKey: .macAddress)
        mtu = try c.decodeIfPresent(Int.self, forKey: .mtu)
    }

    enum CodingKeys: String, CodingKey {
        case network, ipv4Address, ipv6Address, ipv4Gateway, hostname, macAddress, mtu
    }
}

struct ContainerStats: Codable, Sendable {
    var id: String
    var memoryUsageBytes: UInt64?
    var memoryLimitBytes: UInt64?
    var cpuUsageUsec: UInt64?
    var networkRxBytes: UInt64?
    var networkTxBytes: UInt64?
    var blockReadBytes: UInt64?
    var blockWriteBytes: UInt64?
    var numProcesses: UInt64?
}

struct ContainerCreateOptions: Codable, Sendable {
    var autoRemove: Bool
    var rootFsOverride: String?
}

struct ContainerStopOptions: Codable, Sendable {
    var timeoutInSeconds: Int32
    var signal: String?
}

struct ContainerListFilters: Codable, Sendable {
    var ids: [String] = []
    var status: RuntimeStatus?
    var labels: [String: String] = [:]

    static let all = ContainerListFilters()

    func withoutMachines() -> ContainerListFilters {
        var merged = labels
        merged["com.apple.container.plugin"] = "^(?!machine)$"
        return ContainerListFilters(ids: ids, status: status, labels: merged)
    }
}

struct ImageDescription: Codable, Sendable, Identifiable {
    var reference: String
    var descriptor: DescriptorInfo

    var id: String {
        let d = descriptor.digest
        guard let ci = d.firstIndex(of: ":") else { return d }
        return String(d[d.index(after: ci)...])
    }
}

struct NetworkConfiguration: Codable, Sendable {
    var name: String
    var mode: NetworkMode
    var ipv4Subnet: String?
    var ipv6Subnet: String?
    var labels: [String: String] = [:]
    var plugin: String = "container-network-vmnet"
    var options: [String: String] = [:]
    var creationDate: Date = Date()
}

enum NetworkMode: String, Codable, Sendable {
    case nat = "nat"
    case hostOnly = "hostOnly"
}

struct NetworkResource: Codable, Sendable, Identifiable {
    var id: String
    var configuration: NetworkConfiguration
    var status: NetworkStatusInfo
    var isBuiltin: Bool?

    var name: String { configuration.name }
    var creationDate: Date { configuration.creationDate }
    var labels: [String: String] { configuration.labels }

    enum CodingKeys: String, CodingKey {
        case id, configuration, status, isBuiltin
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        configuration = try c.decode(NetworkConfiguration.self, forKey: .configuration)
        status = try c.decodeIfPresent(NetworkStatusInfo.self, forKey: .status) ?? NetworkStatusInfo()
        isBuiltin = try c.decodeIfPresent(Bool.self, forKey: .isBuiltin)
    }
}

struct NetworkStatusInfo: Codable, Sendable {
    var ipv4Subnet: String?
    var ipv4Gateway: String?
    var ipv6Subnet: String?
}

struct VolumeConfiguration: Codable, Sendable {
    var name: String
    var driver: String = "local"
    var format: String = "ext4"
    var source: String?
    var labels: [String: String] = [:]
    var options: [String: String] = [:]
    var sizeInBytes: UInt64?
    var creationDate: Date = Date()

    var isAnonymous: Bool {
        labels["com.apple.container.volume.anonymous"] != nil
    }
}

struct VolumeResource: Codable, Sendable, Identifiable {
    var configuration: VolumeConfiguration

    var id: String { configuration.name }
    var name: String { configuration.name }
    var creationDate: Date { configuration.creationDate }
    var labels: [String: String] { configuration.labels }
}

struct MachineConfiguration: Codable, Sendable {
    var id: String
    var image: ImageDescription
    var platform: PlatformInfo
    var userSetup: UserSetup
    var virtualization: Bool = false
    var ssh: Bool = false

    var dnsName: String {
        "\(id.lowercased()).machine"
    }

    enum CodingKeys: String, CodingKey {
        case id, image, platform, userSetup, virtualization, ssh
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        image = try c.decode(ImageDescription.self, forKey: .image)
        platform = try c.decode(PlatformInfo.self, forKey: .platform)
        userSetup = try c.decodeIfPresent(UserSetup.self, forKey: .userSetup) ?? UserSetup(username: NSUserName(), uid: getuid(), gid: getgid())
        virtualization = try c.decodeIfPresent(Bool.self, forKey: .virtualization) ?? false
        ssh = try c.decodeIfPresent(Bool.self, forKey: .ssh) ?? false
    }

    init(id: String, image: ImageDescription, platform: PlatformInfo, userSetup: UserSetup) {
        self.id = id
        self.image = image
        self.platform = platform
        self.userSetup = userSetup
    }
}

struct UserSetup: Codable, Sendable {
    var username: String
    var uid: UInt32
    var gid: UInt32
}

struct MachineSnapshot: Codable, Sendable, Identifiable {
    var configuration: MachineConfiguration
    var status: RuntimeStatus
    var bootConfig: MachineBootConfig
    var startedDate: Date?
    var createdDate: Date?
    var containerId: String?
    var ipAddress: String?
    var diskSize: UInt64?
    var initialized: Bool = false

    var id: String { configuration.id }

    enum CodingKeys: String, CodingKey {
        case configuration, status, bootConfig, startedDate, createdDate
        case containerId, ipAddress, diskSize, initialized
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configuration = try c.decode(MachineConfiguration.self, forKey: .configuration)
        status = try c.decode(RuntimeStatus.self, forKey: .status)
        bootConfig = try c.decode(MachineBootConfig.self, forKey: .bootConfig)
        startedDate = try c.decodeIfPresent(Date.self, forKey: .startedDate)
        createdDate = try c.decodeIfPresent(Date.self, forKey: .createdDate)
        containerId = try c.decodeIfPresent(String.self, forKey: .containerId)
        ipAddress = try c.decodeIfPresent(String.self, forKey: .ipAddress)
        diskSize = try c.decodeIfPresent(UInt64.self, forKey: .diskSize)
        initialized = try c.decodeIfPresent(Bool.self, forKey: .initialized) ?? false
    }
}

struct MachineBootConfig: Codable, Sendable {
    var cpus: Int = 4
    var memory: String = "8gb"
    var homeMount: String = "ro"
    var virtualization: Bool = false
    var kernelPath: String?

    init(cpus: Int = 4, memory: String = "8gb", homeMount: String = "ro", virtualization: Bool = false, kernelPath: String? = nil) {
        self.cpus = cpus
        self.memory = memory
        self.homeMount = homeMount
        self.virtualization = virtualization
        self.kernelPath = kernelPath
    }

    enum CodingKeys: String, CodingKey {
        case cpus, memory, homeMount, virtualization, kernelPath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cpus = try c.decodeIfPresent(Int.self, forKey: .cpus) ?? 4
        memory = try c.decodeIfPresent(String.self, forKey: .memory) ?? "8gb"
        homeMount = try c.decodeIfPresent(String.self, forKey: .homeMount) ?? "ro"
        virtualization = try c.decodeIfPresent(Bool.self, forKey: .virtualization) ?? false
        kernelPath = try c.decodeIfPresent(String.self, forKey: .kernelPath)
    }
}

struct MachineResources: Codable, Sendable {
    var schemaVersion: Int = 1
    var shell: String?
    var setupScript: String?
}

struct SystemHealth: Sendable {
    var appRoot: String
    var installRoot: String
    var logRoot: String?
    var apiServerVersion: String
    var apiServerCommit: String
    var apiServerBuild: String
    var apiServerAppName: String
}

struct DiskUsageStats: Codable, Sendable {
    var images: ResourceUsage
    var containers: ResourceUsage
    var volumes: ResourceUsage
}

struct ResourceUsage: Codable, Sendable {
    var total: Int
    var active: Int
    var sizeInBytes: UInt64
    var reclaimable: UInt64
}

struct KernelInfo: Codable, Sendable {
    var path: String
    var platform: KernelPlatform
    var commandLine: KernelCommandLine?

    struct KernelPlatform: Codable, Sendable {
        var os: String
        var architecture: String
    }

    struct KernelCommandLine: Codable, Sendable {
        var kernelArgs: [String]
        var initArgs: [String]
    }
}
