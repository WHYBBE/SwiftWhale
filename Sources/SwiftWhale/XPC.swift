import Foundation

final class XPCClient: Sendable {
    let service: String
    nonisolated(unsafe) let connection: xpc_connection_t

    init(service: String) {
        self.service = service
        let conn = xpc_connection_create_mach_service(service, nil, 0)
        xpc_connection_set_event_handler(conn, { _ in })
        xpc_connection_activate(conn)
        self.connection = conn
    }

    func send(_ message: XPCMessage, responseTimeout: Duration? = nil) async throws -> XPCMessage {
        try await withThrowingTaskGroup(of: XPCMessage.self, returning: XPCMessage.self) { group in
            if let responseTimeout {
                group.addTask {
                    try await Task.sleep(for: responseTimeout)
                    let route = message.string(key: XPCMessage.routeKey) ?? "nil"
                    throw XPCError.connectionError("XPC timeout for \(self.service)/\(route)")
                }
            }

            group.addTask {
                try await withCheckedThrowingContinuation { cont in
                    xpc_connection_send_message_with_reply(self.connection, message.dictionary, nil, { reply in
                        if xpc_get_type(reply) == XPC_TYPE_ERROR {
                            if xpc_equal(reply, XPC_ERROR_CONNECTION_INTERRUPTED) ||
                                xpc_equal(reply, XPC_ERROR_CONNECTION_INVALID) {
                                cont.resume(throwing: XPCError.connectionError("Service connection interrupted or invalid"))
                            } else if xpc_equal(reply, XPC_ERROR_TERMINATION_IMMINENT) {
                                cont.resume(throwing: XPCError.connectionError("Service termination imminent"))
                            } else {
                                cont.resume(throwing: XPCError.connectionError("Unknown XPC error"))
                            }
                        } else {
                            let responseMsg = XPCMessage(existing: reply)
                            if let err = responseMsg.error() {
                                cont.resume(throwing: err)
                            } else {
                                cont.resume(returning: responseMsg)
                            }
                        }
                    })
                }
            }

            let response = try await group.next()
            group.cancelAll()
            try? await group.waitForAll()

            guard let response else {
                throw XPCError.internalError("Failed to receive XPC response")
            }
            return response
        }
    }
}

enum XPCError: Error, LocalizedError {
    case connectionError(String)
    case routeError(String)
    case notFound(String)
    case internalError(String)
    case timeout
    case decodeError(String)

    var errorDescription: String? {
        switch self {
        case .connectionError(let msg): "Connection: \(msg)"
        case .routeError(let msg): "Route: \(msg)"
        case .notFound(let msg): "Not found: \(msg)"
        case .internalError(let msg): "Internal: \(msg)"
        case .timeout: "Operation timed out"
        case .decodeError(let msg): "Decode: \(msg)"
        }
    }
}

struct XPCMessage: @unchecked Sendable {
    let dictionary: xpc_object_t

    static let routeKey = "com.apple.container.xpc.route"
    static let errorKey = "com.apple.container.xpc.error"

    init(route: String) {
        let dict = xpc_dictionary_create(nil, nil, 0)
        xpc_dictionary_set_string(dict, XPCMessage.routeKey, route)
        self.dictionary = dict
    }

    init(existing: xpc_object_t) {
        self.dictionary = existing
    }

    func string(key: String) -> String? {
        guard let cstr = xpc_dictionary_get_string(dictionary, key) else { return nil }
        return String(cString: cstr)
    }

    func data(key: String) -> Data? {
        var length: Int = 0
        guard let ptr = xpc_dictionary_get_data(dictionary, key, &length) else { return nil }
        return Data(bytes: ptr, count: length)
    }

    func dataNoCopy(key: String) -> Data? {
        var length: Int = 0
        guard let ptr = xpc_dictionary_get_data(dictionary, key, &length) else { return nil }
        return Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: ptr), count: length, deallocator: .none)
    }

    func bool(key: String) -> Bool {
        xpc_dictionary_get_bool(dictionary, key)
    }

    func uint64(key: String) -> UInt64 {
        xpc_dictionary_get_uint64(dictionary, key)
    }

    func int64(key: String) -> Int64 {
        xpc_dictionary_get_int64(dictionary, key)
    }

    func set(key: String, value: String) {
        xpc_dictionary_set_string(dictionary, key, value)
    }

    func set(key: String, value: Data) {
        value.withUnsafeBytes { ptr in
            xpc_dictionary_set_data(dictionary, key, ptr.baseAddress, value.count)
        }
    }

    func set(key: String, value: Bool) {
        xpc_dictionary_set_bool(dictionary, key, value)
    }

    func set(key: String, value: UInt64) {
        xpc_dictionary_set_uint64(dictionary, key, value)
    }

    func set(key: String, value: Int64) {
        xpc_dictionary_set_int64(dictionary, key, value)
    }

    func set(key: String, value: Int) {
        xpc_dictionary_set_int64(dictionary, key, Int64(value))
    }

    func error() -> XPCError? {
        guard let errMsg = string(key: XPCMessage.errorKey) else { return nil }
        return XPCError.routeError(errMsg)
    }
}

enum APIRoute: String {
    case containerList
    case containerCreate
    case containerBootstrap
    case containerCreateProcess
    case containerStartProcess
    case containerWait
    case containerDelete
    case containerStop
    case containerDial
    case containerResize
    case containerKill
    case containerState
    case containerLogs
    case containerEvent
    case containerStats
    case containerDiskUsage
    case containerCopyIn
    case containerCopyOut
    case containerExport

    case networkCreate
    case networkDelete
    case networkList

    case volumeCreate
    case volumeDelete
    case volumeList
    case volumeInspect
    case volumeDiskUsage

    case systemDiskUsage
    case ping

    case installKernel
    case getDefaultKernel

    case pluginLoad
    case pluginGet
    case pluginRestart
    case pluginUnload
    case pluginList
}

enum ImageRoute: String {
    case imageList
    case imagePull
    case imagePush
    case imageTag
    case imageBuild
    case imageDelete
    case imageSave
    case imageLoad
    case imageCleanupOrphanedBlobs
    case imageDiskUsage
    case imageUnpack
    case snapshotDelete
    case snapshotGet
}

enum MachineRoute: String {
    case createMachine
    case deleteMachine
    case listMachine
    case getDefault
    case setDefault
    case bootMachine
    case stopMachine
    case inspectMachine
    case setConfig
    case logsMachine
}

enum XPCKeys: String {
    case route
    case containers
    case id
    case processIdentifier
    case containerConfig
    case containerOptions
    case runtimeData
    case port
    case exitCode
    case exitedAt
    case containerEvent
    case error
    case fd
    case logs
    case stopOptions
    case forceDelete
    case pluginName
    case plugins
    case plugin
    case archive
    case dynamicEnv
    case ping
    case appRoot
    case installRoot
    case logRoot
    case apiServerVersion
    case apiServerCommit
    case apiServerBuild
    case apiServerAppName
    case signal
    case snapshot
    case stdin
    case stdout
    case stderr
    case status
    case width
    case height
    case processConfig
    case progressUpdateEndpoint
    case networkId
    case networkConfig
    case networkResource
    case networkResources
    case kernel
    case kernelTarURL
    case kernelFilePath
    case systemPlatform
    case kernelForce
    case initImage
    case volume
    case volumes
    case volumeName
    case volumeSize
    case volumeDriver
    case volumeDriverOpts
    case volumeLabels
    case volumeReadonly
    case volumeContainerId
    case statistics
    case containerSize
    case listFilters
    case diskUsageStats
    case sourcePath
    case destinationPath
    case fileMode
    case createParents
}

enum MachineKeys: String {
    case id
    case machineConfig
    case machineResources
    case machines
    case snapshot
    case bootConfig
    case logs
    case dynamicEnv
}
