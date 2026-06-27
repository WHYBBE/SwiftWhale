import SwiftUI

struct VolumeListView: View {
    @Bindable var appState: AppState
    var body: some View {
        VStack {
            Table(appState.volumes, selection: $appState.selectedVolumeId) {
                TableColumn("Name") { vol in
                    Text(vol.name)
                }
                .width(min: 120)

                TableColumn("Type") { vol in
                    Text(vol.configuration.isAnonymous ? "Anonymous" : "Named")
                }
                .width(min: 80)

                TableColumn("Driver") { vol in
                    Text(vol.configuration.driver)
                }
                .width(min: 60)

                TableColumn("Format") { vol in
                    Text(vol.configuration.format)
                }
                .width(min: 50)

                TableColumn("Size") { vol in
                    if let size = vol.configuration.sizeInBytes {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                    } else {
                        Text("-")
                    }
                }
                .width(min: 70)

                TableColumn("Created") { vol in
                    Text(vol.creationDate, style: .relative)
                }
                .width(min: 80)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedVolumeId,
               let volume = appState.volumes.first(where: { $0.id == selectedId }) {
                VolumeDetailView(volume: volume, appState: appState)
            }
        }
    }
}

struct VolumeDetailView: View {
    let volume: VolumeResource
    let appState: AppState
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(volume.name)
                .font(.headline)

            HStack(spacing: 16) {
                LabeledContent("Driver", value: volume.configuration.driver)
                LabeledContent("Format", value: volume.configuration.format)
                LabeledContent("Type", value: volume.configuration.isAnonymous ? "Anonymous" : "Named")
                if let size = volume.configuration.sizeInBytes {
                    LabeledContent("Size", value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                }
            }

            if let source = volume.configuration.source {
                LabeledContent("Source", value: source)
            }

            Divider()

            Button("Delete Volume") {
                Task {
                    do {
                        try await appState.services.deleteVolume(name: volume.name)
                        appState.volumes = try await appState.services.listVolumes()
                        appState.selectedVolumeId = nil
                    } catch { errorMessage = error.localizedDescription }
                }
            }
            .buttonStyle(.bordered)
            .tint(.red)

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
    }
}

struct CreateVolumeView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var sizeGB: Double = 1
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create Volume")
                .font(.headline)

            Form {
                TextField("Name", text: $name)
                Stepper("Size (GB): \(Int(sizeGB))", value: $sizeGB, in: 0.1...100, step: 1)
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") { dismiss() }
                Button("Create") {
                    Task { await createVolume() }
                }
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
