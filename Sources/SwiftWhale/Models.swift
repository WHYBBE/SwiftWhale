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
    var publishedPorts: [String] = []
    var publishedSockets: [String] = []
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
}

struct ProcessConfiguration: Codable, Sendable {
    var executable: String
    var arguments: [String]
    var environment: [String]
    var workingDirectory: String = "/"
    var terminal: Bool = false
    var user: String = "0:0"
    var supplementalGroups: [UInt32] = []
    var rlimits: [RlimitConfig] = []

    struct RlimitConfig: Codable, Sendable {
        var limit: String
        var soft: UInt64
        var hard: UInt64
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

    static let current = PlatformInfo(
        os: "linux",
        arch: HostArch.current.rawValue,
        operatingSystem: "linux",
        architecture: HostArch.current.rawValue,
        variant: ""
    )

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

struct ImageDescription: Codable, Sendable {
    var reference: String
    var descriptor: DescriptorInfo
}

struct DescriptorInfo: Codable, Sendable {
    var digest: String
    var mediaType: String
    var annotations: [String: String]?
}

struct FilesystemMount: Codable, Sendable {
    var type: String
    var source: String
    var destination: String
    var options: [String] = []
}

struct AttachmentConfiguration: Codable, Sendable {
    var network: String
    var options: [String: String] = [:]
}

struct Attachment: Codable, Sendable {
    var networkId: String
    var ipv4Address: String?
    var ipv6Address: String?
    var hostname: String?
    var macAddress: String?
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

struct ImageResource: Codable, Sendable, Identifiable {
    var configuration: ImageConfigInfo
    var variants: [ImageVariant]
    var displayReference: String

    var id: String {
        let d = configuration.descriptor.digest
        guard let ci = d.firstIndex(of: ":") else { return d }
        return String(d[d.index(after: ci)...])
    }
    var name: String { configuration.name }
    var creationDate: Date { configuration.creationDate }
}

struct ImageConfigInfo: Codable, Sendable {
    var creationDate: Date
    var name: String
    var descriptor: DescriptorInfo
}

struct ImageVariant: Codable, Sendable {
    var platform: PlatformInfo
    var digest: String
    var size: Int64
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
    var configuration: NetworkConfiguration
    var status: NetworkStatusInfo
    var isBuiltin: Bool

    var id: String { configuration.name }
    var name: String { configuration.name }
    var creationDate: Date { configuration.creationDate }
    var labels: [String: String] { configuration.labels }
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

    var dnsName: String {
        "\(id.lowercased()).machine"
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
}

struct MachineBootConfig: Codable, Sendable {
    var cpus: Int = 4
    var memoryInBytes: UInt64 = 1073741824
    var homeMount: String = "ro"
    var virtualization: Bool = false
    var kernelPath: String?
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

struct PublishPort: Codable, Sendable {
    var hostAddress: String
    var hostPort: UInt16
    var containerPort: UInt16
    var proto: String = "tcp"
    var count: UInt16 = 1
}
