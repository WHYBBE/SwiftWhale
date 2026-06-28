import SwiftUI

struct NetworkListView: View {
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    var body: some View {
        VStack {
            Table(appState.networks, selection: $appState.selectedNetworkId) {
                TableColumn("\(L("col.name", locale: locale))") { net in
                    Text(net.name)
                }
                .width(min: 120)

                TableColumn("\(L("col.mode", locale: locale))") { net in
                    Text(net.configuration.mode.rawValue)
                }
                .width(min: 60)

                TableColumn("\(L("col.subnet", locale: locale))") { net in
                    Text(net.status.ipv4Subnet ?? "-")
                }
                .width(min: 120)

                TableColumn("\(L("col.gateway", locale: locale))") { net in
                    Text(net.status.ipv4Gateway ?? "-")
                }
                .width(min: 100)

                TableColumn("\(L("col.plugin", locale: locale))") { net in
                    Text(net.configuration.plugin)
                }
                .width(min: 120)

                TableColumn("\(L("col.builtin", locale: locale))") { net in
                    Text((net.isBuiltin ?? false) ? L("common.yes", locale: locale) : L("common.no", locale: locale))
                }
                .width(min: 50)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedNetworkId,
               let network = appState.networks.first(where: { $0.id == selectedId }) {
                NetworkDetailView(network: network, appState: appState)
                    .id(network.id)
            }
        }
    }
}

struct NetworkDetailView: View {
    let network: NetworkResource
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(network.name)
                .font(.headline)

            HStack(spacing: 16) {
                LabeledContent(L("network.mode", locale: locale), value: network.configuration.mode.rawValue)
                LabeledContent(L("network.plugin", locale: locale), value: network.configuration.plugin)
                LabeledContent(L("network.builtin", locale: locale), value: (network.isBuiltin ?? false) ? L("common.yes", locale: locale) : L("common.no", locale: locale))
            }

            if let subnet = network.status.ipv4Subnet {
                LabeledContent(L("network.ipv4_subnet", locale: locale), value: subnet)
            }
            if let gateway = network.status.ipv4Gateway {
                LabeledContent(L("network.ipv4_gateway", locale: locale), value: gateway)
            }
            if let v6 = network.status.ipv6Subnet {
                LabeledContent(L("network.ipv6_subnet", locale: locale), value: v6)
            }

            Divider()

            if !(network.isBuiltin ?? false) {
                Button { Task { await deleteNetwork() } } label: { LocalizedText("network.delete") }
                    .buttonStyle(.bordered)
                    .tint(.red)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
    }

    func deleteNetwork() async {
        do {
            try await appState.services.deleteNetwork(id: network.id)
            appState.networks = try await appState.services.listNetworks()
            appState.selectedNetworkId = nil
        } catch { errorMessage = error.localizedDescription }
    }
}

struct CreateNetworkView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var name = ""
    @State private var mode: NetworkMode = .nat
    @State private var subnet = ""
    @State private var subnetV6 = ""
    @State private var plugin = "container-network-vmnet"
    @State private var isInternal = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LocalizedText("network.create")
                .font(.headline)

            Form {
                TextField(L("network.name", locale: locale), text: $name)
                Picker(L("network.mode", locale: locale), selection: $mode) {
                    Text(L("network.nat", locale: locale)).tag(NetworkMode.nat)
                    Text(L("network.host_only", locale: locale)).tag(NetworkMode.hostOnly)
                }
                Toggle(L("network.internal", locale: locale), isOn: $isInternal)
                TextField(L("network.ipv4_subnet_optional", locale: locale), text: $subnet, prompt: Text(L("network.ipv4_hint", locale: locale)))
                TextField(L("network.ipv6_subnet_optional", locale: locale), text: $subnetV6, prompt: Text(L("network.ipv6_hint", locale: locale)))
                TextField(L("network.plugin_field", locale: locale), text: $plugin)
            }
            .formStyle(.grouped)

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await createNetwork() } } label: { LocalizedText("common.create") }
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
