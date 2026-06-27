import SwiftUI

struct ImageListView: View {
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    var body: some View {
        VStack {
            Table(filteredImages, selection: $appState.selectedImageName) {
                TableColumn("\(L("col.name", locale: locale))") { img in
                    Text(img.displayReference).help(img.name)
                }
                .width(min: 150)

                TableColumn("\(L("col.tag", locale: locale))") { img in
                    let parts = img.name.split(separator: ":")
                    Text(parts.count > 1 ? String(parts.last!) : "latest")
                }
                .width(min: 60)

                TableColumn("\(L("col.digest", locale: locale))") { img in
                    Text(img.id.truncated(12)).help(img.id)
                }
                .width(min: 100)

                TableColumn("\(L("col.os", locale: locale))") { img in
                    if let v = img.variants.first { Text(v.platform.os) } else { Text("-") }
                }
                .width(min: 40)

                TableColumn("\(L("col.arch", locale: locale))") { img in
                    if let v = img.variants.first { Text(v.platform.arch) } else { Text("-") }
                }
                .width(min: 50)

                TableColumn("\(L("col.size", locale: locale))") { img in
                    if let v = img.variants.first {
                        Text(ByteCountFormatter.string(fromByteCount: v.size, countStyle: .file))
                    } else { Text("-") }
                }
                .width(min: 70)

                TableColumn("\(L("col.created", locale: locale))") { img in
                    Text(img.creationDate, style: .relative)
                }
                .width(min: 80)

                TableColumn("\(L("col.variants", locale: locale))") { img in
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
        .searchable(text: $appState.searchText, prompt: L("search.images", locale: locale))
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
    @Environment(\.locale) var locale
    @State private var errorMessage: String?
    @State private var tagSource = ""
    @State private var tagTarget = ""
    @State private var showTagSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(image.displayReference)
                .font(.headline)

            LabeledContent(L("image.digest", locale: locale), value: image.configuration.descriptor.digest)
            LabeledContent(L("image.reference", locale: locale), value: image.name)

            if !image.variants.isEmpty {
                Text(L("image.variants", locale: locale))
                    .font(.subheadline.bold())
                ForEach(image.variants, id: \.digest) { variant in
                    HStack(spacing: 8) {
                        Text(variant.platform.os)
                        Text(variant.platform.arch)
                        Text("\(L("col.size", locale: locale)): \(ByteCountFormatter.string(fromByteCount: variant.size, countStyle: .file))")
                        Text("\(L("col.digest", locale: locale)): \(variant.digest.truncated(12))")
                    }
                    .font(.caption)
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button { Task { await deleteImage() } } label: { LocalizedText("image.delete") }
                    .buttonStyle(.bordered)
                    .tint(.red)

                Button { tagSource = image.name; showTagSheet = true } label: { LocalizedText("image.tag") }
                    .buttonStyle(.bordered)
            }

            if let err = errorMessage {
                Text(err).foregroundStyle(.red).font(.caption)
            }
        }
        .padding()
        .sheet(isPresented: $showTagSheet) {
            VStack(alignment: .leading, spacing: 12) {
                LocalizedText("image.tag")
                    .font(.headline)
                TextField(L("image.source", locale: locale), text: $tagSource)
                TextField(L("image.target_tag", locale: locale), text: $tagTarget, prompt: Text(L("image.target_hint", locale: locale)))
                HStack {
                    Button { showTagSheet = false } label: { LocalizedText("common.cancel") }
                    Button { Task { await applyTag() } } label: { LocalizedText("image.apply_tag") }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .frame(width: 400)
        }
    }

    func deleteImage() async {
        do {
            try await appState.services.deleteImage(reference: image.name)
            appState.images = try await appState.services.listImages()
            appState.selectedImageName = nil
        } catch { errorMessage = error.localizedDescription }
    }

    func applyTag() async {
        do {
            try await appState.services.tagImage(source: tagSource, target: tagTarget)
            appState.images = try await appState.services.listImages()
            showTagSheet = false
        } catch { errorMessage = error.localizedDescription }
    }
}

struct PullImageView: View {
    let appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @State private var reference = "alpine"
    @State private var errorMessage: String?
    @State private var isPulling = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LocalizedText("image.pull")
                .font(.headline)

            Form {
                TextField(L("image.reference_field", locale: locale), text: $reference, prompt: Text(L("image.pull_hint", locale: locale)))
            }
            .formStyle(.grouped)

            if isPulling {
                ProgressView(L("image.pulling", locale: locale))
            }

            HStack {
                Button { dismiss() } label: { LocalizedText("common.cancel") }
                Button { Task { await pullImage() } } label: { LocalizedText("image.pull_btn") }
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
                errorMessage = String(format: L("image.pull_failed_template", locale: locale), process.terminationStatus)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isPulling = false
    }
}
