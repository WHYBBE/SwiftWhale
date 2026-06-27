import SwiftUI

struct NetworkListView: View {
    @Bindable var appState: AppState
    var body: some View {
        VStack {
            Table(appState.networks, selection: $appState.selectedNetworkId) {
                TableColumn("Name") { net in
                    Text(net.name)
                }
                .width(min: 120)

                TableColumn("Mode") { net in
                    Text(net.configuration.mode.rawValue)
                }
                .width(min: 60)

                TableColumn("Subnet") { net in
                    Text(net.status.ipv4Subnet ?? "-")
                }
                .width(min: 120)

                TableColumn("Gateway") { net in
                    Text(net.status.ipv4Gateway ?? "-")
                }
                .width(min: 100)

                TableColumn("Plugin") { net in
                    Text(net.configuration.plugin)
                }
                .width(min: 120)

                TableColumn("Built-in") { net in
                    Text(net.isBuiltin ? "Yes" : "No")
                }
                .width(min: 50)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedNetworkId,
               let network = appState.networks.first(where: { $0.id == selectedId }) {
                NetworkDetailView(network: network, appState: appState)
            }
        }
    }
}

struct NetworkDetailView: View {
    let network: NetworkResource
    let appState: AppState
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(network.name)
                .font(.headline)

            HStack(spacing: 16) {
                LabeledContent("Mode", value: network.configuration.mode.rawValue)
                LabeledContent("Plugin", value: network.configuration.plugin)
                LabeledContent("Built-in", value: network.isBuiltin ? "Yes" : "No")
            }

            if let subnet = network.status.ipv4Subnet {
                LabeledContent("IPv4 Subnet", value: subnet)
            }
            if let gateway = network.status.ipv4Gateway {
                LabeledContent("IPv4 Gateway", value: gateway)
            }
            if let v6 = network.status.ipv6Subnet {
                LabeledContent("IPv6 Subnet", value: v6)
            }

            Divider()

            if !network.isBuiltin {
                Button("Delete Network") {
                    Task {
                        do {
                            try await appState.services.deleteNetwork(id: network.id)
                            appState.networks = try await appState.services.listNetworks()
                            appState.selectedNetworkId = nil
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
    }
}

struct CreateNetworkView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var mode: NetworkMode = .nat
    @State private var subnet = ""
    @State private var subnetV6 = ""
    @State private var plugin = "container-network-vmnet"
    @State private var isInternal = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create Network")
                .font(.headline)

            Form {
                TextField("Name", text: $name)
                Picker("Mode", selection: $mode) {
                    Text("NAT").tag(NetworkMode.nat)
                    Text("Host-only").tag(NetworkMode.hostOnly)
                }
                Toggle("Internal (host-only)", isOn: $isInternal)
                TextField("IPv4 Subnet (optional)", text: $subnet, prompt: Text("e.g. 10.0.1.0/24"))
                TextField("IPv6 Subnet (optional)", text: $subnetV6, prompt: Text("e.g. fd00::/64"))
                TextField("Plugin", text: $plugin)
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") { dismiss() }
                Button("Create") {
                    Task { await createNetwork() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.isEmpty)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 500)
    }

    func createNetwork() async {
        do {
            let effectiveMode: NetworkMode = isInternal ? .hostOnly : mode
            let config = NetworkConfiguration(
                name: name,
                mode: effectiveMode,
                ipv4Subnet: subnet.isEmpty ? nil : subnet,
                ipv6Subnet: subnetV6.isEmpty ? nil : subnetV6,
                plugin: plugin
            )
            let _ = try await appState.services.createNetwork(config: config)
            appState.networks = try await appState.services.listNetworks()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
