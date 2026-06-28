import SwiftUI

struct VolumeListView: View {
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    var body: some View {
        VStack {
            Table(appState.volumes, selection: $appState.selectedVolumeId) {
                TableColumn("\(L("col.name", locale: locale))") { vol in
                    Text(vol.name)
                }
                .width(min: 120)

                TableColumn("\(L("col.type", locale: locale))") { vol in
                    Text(vol.configuration.isAnonymous ? L("volume.anonymous", locale: locale) : L("volume.named", locale: locale))
                }
                .width(min: 80)

                TableColumn("\(L("col.driver", locale: locale))") { vol in
                    Text(vol.configuration.driver)
                }
                .width(min: 60)

                TableColumn("\(L("col.format", locale: locale))") { vol in
                    Text(vol.configuration.format)
                }
                .width(min: 50)

                TableColumn("\(L("col.size", locale: locale))") { vol in
                    if let size = vol.configuration.sizeInBytes {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                    } else {
                        Text("-")
                    }
                }
                .width(min: 70)

                TableColumn("\(L("col.created", locale: locale))") { vol in
                    Text(vol.creationDate, style: .relative)
                }
                .width(min: 80)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedVolumeId,
               let volume = appState.volumes.first(where: { $0.id == selectedId }) {
                VolumeDetailView(volume: volume, appState: appState)
                    .id(volume.id)
            }
        }
    }
}

struct VolumeDetailView: View {
    let volume: VolumeResource
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(volume.name)
                .font(.headline)

            HStack(spacing: 16) {
                LabeledContent(L("col.driver", locale: locale), value: volume.configuration.driver)
                LabeledContent(L("col.format", locale: locale), value: volume.configuration.format)
                LabeledContent(L("col.type", locale: locale), value: volume.configuration.isAnonymous ? L("volume.anonymous", locale: locale) : L("volume.named", locale: locale))
                if let size = volume.configuration.sizeInBytes {
                    LabeledContent(L("col.size", locale: locale), value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                }
            }

            if let source = volume.configuration.source {
                LabeledContent(L("volume.source", locale: locale), value: source)
            }

            Divider()

            Button { Task { await deleteVolume() } } label: { LocalizedText("volume.delete") }
                .buttonStyle(.bordered)
                .tint(.red)

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
    }

    func deleteVolume() async {
        do {
            try await appState.services.deleteVolume(name: volume.name)
            appState.volumes = try await appState.services.listVolumes()
            appState.selectedVolumeId = nil
        } catch { errorMessage = error.localizedDescription }
    }
}

struct CreateVolumeView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var name = ""
    @State private var sizeGB: Double = 1
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LocalizedText("volume.create")
                .font(.headline)

            Form {
                TextField(L("volume.name", locale: locale), text: $name)
                Stepper {
                    Text("\(L("col.size", locale: locale)) (GB): \(Int(sizeGB))")
                } onIncrement: { sizeGB += 1 } onDecrement: { sizeGB -= 1; sizeGB = max(0.1, sizeGB) }
            }
            .formStyle(.grouped)

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await createVolume() } } label: { LocalizedText("common.create") }
                    .buttonStyle(.borderedProminent)
                    .disabled(name.isEmpty)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 400)
    }

    func createVolume() async {
        do {
            let size = UInt64(sizeGB * 1_073_741_824)
            let _ = try await appState.services.createVolume(name: name, size: size)
            appState.volumes = try await appState.services.listVolumes()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
