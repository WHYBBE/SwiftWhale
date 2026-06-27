import SwiftUI

struct ImageListView: View {
    @Bindable var appState: AppState
    var body: some View {
        VStack {
            Table(filteredImages, selection: $appState.selectedImageName) {
                TableColumn("Name") { img in
                    Text(img.displayReference)
                        .help(img.name)
                }
                .width(min: 150)

                TableColumn("Tag") { img in
                    let parts = img.name.split(separator: ":")
                    Text(parts.count > 1 ? String(parts.last!) : "latest")
                }
                .width(min: 60)

                TableColumn("Digest") { img in
                    Text(img.id.truncated(12))
                        .help(img.id)
                }
                .width(min: 100)

                TableColumn("OS") { img in
                    if let v = img.variants.first {
                        Text(v.platform.os)
                    } else { Text("-") }
                }
                .width(min: 40)

                TableColumn("Arch") { img in
                    if let v = img.variants.first {
                        Text(v.platform.arch)
                    } else { Text("-") }
                }
                .width(min: 50)

                TableColumn("Size") { img in
                    if let v = img.variants.first {
                        Text(ByteCountFormatter.string(fromByteCount: v.size, countStyle: .file))
                    } else { Text("-") }
                }
                .width(min: 70)

                TableColumn("Created") { img in
                    Text(img.creationDate, style: .relative)
                }
                .width(min: 80)

                TableColumn("Variants") { img in
                    Text("\(img.variants.count)")
                }
                .width(min: 50)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedName = appState.selectedImageName,
               let image = appState.images.first(where: { $0.name == selectedName }) {
                ImageDetailView(image: image, appState: appState)
            }
        }
        .searchable(text: $appState.searchText, prompt: "Search images")
    }

    private var filteredImages: [ImageResource] {
        if appState.searchText.isEmpty {
            return appState.images
        }
        return appState.images.filter { img in
            img.displayReference.localizedCaseInsensitiveContains(appState.searchText) ||
            img.id.localizedCaseInsensitiveContains(appState.searchText)
        }
    }
}

struct ImageDetailView: View {
    let image: ImageResource
    let appState: AppState
    @State private var errorMessage: String?
    @State private var tagSource = ""
    @State private var tagTarget = ""
    @State private var showTagSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(image.displayReference)
                .font(.headline)

            LabeledContent("Digest", value: image.configuration.descriptor.digest)
            LabeledContent("Reference", value: image.name)

            if !image.variants.isEmpty {
                Text("Variants")
                    .font(.subheadline.bold())
                ForEach(image.variants, id: \.digest) { variant in
                    HStack(spacing: 8) {
                        Text(variant.platform.os)
                        Text(variant.platform.arch)
                        Text("Size: \(ByteCountFormatter.string(fromByteCount: variant.size, countStyle: .file))")
                        Text("Digest: \(variant.digest.truncated(12))")
                    }
                    .font(.caption)
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button("Delete Image") {
                    Task {
                        do {
                            try await appState.services.deleteImage(reference: image.name)
                            appState.images = try await appState.services.listImages()
                            appState.selectedImageName = nil
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                .buttonStyle(.bordered)
                .tint(.red)

                Button("Tag Image") {
                    tagSource = image.name
                    showTagSheet = true
                }
                .buttonStyle(.bordered)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .sheet(isPresented: $showTagSheet) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tag Image")
                    .font(.headline)
                TextField("Source", text: $tagSource)
                TextField("Target Tag", text: $tagTarget, prompt: Text("e.g. myrepo/myimage:v2"))
                HStack {
                    Button("Cancel") { showTagSheet = false }
                    Button("Apply Tag") {
                        Task {
                            do {
                                try await appState.services.tagImage(source: tagSource, target: tagTarget)
                                appState.images = try await appState.services.listImages()
                                showTagSheet = false
                            } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .frame(width: 400)
        }
    }
}

struct PullImageView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var reference = "alpine"
    @State private var errorMessage: String?
    @State private var isPulling = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pull Image")
                .font(.headline)

            Form {
                TextField("Image Reference", text: $reference, prompt: Text("e.g. alpine, docker.io/library/ubuntu:22.04"))
            }
            .formStyle(.grouped)

            if isPulling {
                ProgressView("Pulling image...")
            }

            HStack {
                Button("Cancel") { dismiss() }
                Button("Pull") {
                    Task { await pullImage() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isPulling)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .frame(width: 500)
    }

    func pullImage() async {
        isPulling = true
        errorMessage = nil
        do {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/env")
            process.arguments = ["container", "image", "pull", reference]
            try process.run()
            process.waitUntilExit()

            if process.terminationStatus == 0 {
                appState.images = try await appState.services.listImages()
                dismiss()
            } else {
                errorMessage = "Pull failed with exit code \(process.terminationStatus)"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isPulling = false
    }
}
