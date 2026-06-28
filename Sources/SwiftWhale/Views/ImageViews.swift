import SwiftUI

struct ImageListView: View {
    @Bindable var appState: AppState
    @Environment(\.locale) var locale
    var body: some View {
        VStack {
            Table(filteredImages, selection: $appState.selectedImageId) {
                TableColumn("\(L("col.name", locale: locale))") { img in
                    Text(img.reference).help(img.reference)
                }
                .width(min: 150)

                TableColumn("\(L("col.tag", locale: locale))") { img in
                    let parts = img.reference.split(separator: ":")
                    Text(parts.count > 1 ? String(parts.last!) : "latest")
                }
                .width(min: 60)

                TableColumn("\(L("col.digest", locale: locale))") { img in
                    Text(img.descriptor.digest.truncated(20)).help(img.descriptor.digest)
                }
                .width(min: 180)

                TableColumn("\(L("col.size", locale: locale))") { img in
                    if let size = img.descriptor.size {
                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                    } else { Text("-") }
                }
                .width(min: 70)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))

            if let selectedId = appState.selectedImageId,
               let image = appState.images.first(where: { $0.id == selectedId }) {
                ImageDetailView(image: image, appState: appState)
                    .id(image.id)
            }
        }
        .searchable(text: $appState.searchText, prompt: L("search.images", locale: locale))
    }

    private var filteredImages: [ImageDescription] {
        if appState.searchText.isEmpty {
            return appState.images
        }
        return appState.images.filter { img in
            img.reference.localizedCaseInsensitiveContains(appState.searchText) ||
            img.id.localizedCaseInsensitiveContains(appState.searchText)
        }
    }
}

struct ImageDetailView: View {
    let image: ImageDescription
    let appState: AppState
    @Environment(\.locale) var locale
    @State private var errorMessage: String?
    @State private var tagSource = ""
    @State private var tagTarget = ""
    @State private var showTagSheet = false
    @State private var tagErrorMessage: String?

    private var parsedReference: (registry: String, repository: String, tag: String) {
        let ref = image.reference
        var registry = "docker.io"
        var path = ref
        if let firstSlash = ref.firstIndex(of: "/") {
            let head = String(ref[..<firstSlash])
            if head.contains(".") || head.contains(":") || head == "localhost" {
                registry = head
                path = String(ref[ref.index(after: firstSlash)...])
            }
        }
        var repository = path
        var tag = "latest"
        if let colon = path.lastIndex(of: ":") {
            let after = String(path[path.index(after: colon)...])
            if !after.contains("/") {
                repository = String(path[..<colon])
                tag = after
            }
        }
        return (registry, repository, tag)
    }

    private static func resolveReference(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        var registry = "docker.io"
        var path = trimmed
        if let firstSlash = trimmed.firstIndex(of: "/") {
            let head = String(trimmed[..<firstSlash])
            if head.contains(".") || head.contains(":") || head == "localhost" {
                registry = head
                path = String(trimmed[trimmed.index(after: firstSlash)...])
            }
        }
        if !path.contains("/") {
            path = "library/\(path)"
        }
        if !path.contains(":") {
            path += ":latest"
        }
        return "\(registry)/\(path)"
    }

    private var resolvedTarget: String { Self.resolveReference(tagTarget) }

    private var mediaTypeBadge: String {
        let mt = image.descriptor.mediaType
        if mt.contains("index") { return "index" }
        if mt.contains("manifest") { return "manifest" }
        if mt.contains("image") { return "image" }
        return "other"
    }

    private var otherTags: [String] {
        appState.images
            .filter { $0.descriptor.digest == image.descriptor.digest && $0.reference != image.reference }
            .map { $0.reference }
            .sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(image.reference)
                    .font(.headline)
                    .textSelection(.enabled)
                Spacer()
                Text(mediaTypeBadge)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.blue.opacity(0.2))
                    .clipShape(Capsule())
                    .font(.caption.bold())
                    .foregroundStyle(.blue)
            }

            HStack(spacing: 16) {
                LabeledContent(L("image.registry", locale: locale), value: parsedReference.registry)
                LabeledContent(L("image.repository", locale: locale), value: parsedReference.repository)
                LabeledContent(L("col.tag", locale: locale), value: parsedReference.tag)
            }

            HStack(spacing: 16) {
                if let size = image.descriptor.size {
                    LabeledContent(L("col.size", locale: locale), value: ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                }
                LabeledContent(L("image.media_type", locale: locale), value: image.descriptor.mediaType)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L("image.digest", locale: locale))
                    .font(.subheadline.bold())
                Text(image.descriptor.digest)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)
            }

            if !otherTags.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("image.other_tags", locale: locale))
                        .font(.subheadline.bold())
                    FlowLayout(spacing: 6) {
                        ForEach(otherTags, id: \.self) { tag in
                            Text(tag)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.blue.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            if let annotations = image.descriptor.annotations, !annotations.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("image.annotations", locale: locale))
                        .font(.subheadline.bold())
                    ForEach(annotations.sorted(by: { $0.key < $1.key }), id: \.key) { kv in
                        HStack(alignment: .firstTextBaseline) {
                            Text(kv.key)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            Text(kv.value)
                                .font(.caption)
                                .textSelection(.enabled)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button { tagSource = image.reference; showTagSheet = true } label: { LocalizedText("image.tag") }
                    .buttonStyle(.bordered)

                Button { Task { await deleteImage() } } label: { LocalizedText("image.delete") }
                    .buttonStyle(.bordered)
                    .tint(.red)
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
                    .onChange(of: tagTarget) { _, _ in tagErrorMessage = nil }

                if !tagTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(resolvedTarget)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                HStack {
                    Button { showTagSheet = false } label: { LocalizedText("common.cancel") }
                    Button { Task { await applyTag() } } label: { LocalizedText("image.apply_tag") }
                        .buttonStyle(.borderedProminent)
                        .disabled(tagTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let err = tagErrorMessage {
                    Text(err).foregroundStyle(.red).font(.caption)
                }
            }
            .padding()
            .frame(width: 480)
        }
    }

    func deleteImage() async {
        do {
            try await appState.services.deleteImage(reference: image.reference)
            appState.images = try await appState.services.listImages()
            appState.selectedImageId = nil
        } catch { errorMessage = error.localizedDescription }
    }

    func applyTag() async {
        tagErrorMessage = nil
        let target = tagTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            tagErrorMessage = L("image.target_hint", locale: locale)
            return
        }
        do {
            try await appState.services.tagImage(source: tagSource, target: target)
            appState.images = try await appState.services.listImages()
            showTagSheet = false
        } catch { tagErrorMessage = error.localizedDescription }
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

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth + size.width > maxWidth && rowWidth > 0 {
                totalHeight += rowHeight + spacing
                maxRowWidth = max(maxRowWidth, rowWidth - spacing)
                rowWidth = 0
                rowHeight = 0
            }
            rowWidth += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        totalHeight += rowHeight
        maxRowWidth = max(maxRowWidth, rowWidth - spacing)
        return CGSize(width: maxRowWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.minX + maxWidth && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
