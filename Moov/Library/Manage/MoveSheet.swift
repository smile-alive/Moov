import SwiftUI

struct MoveSheet: View {
    let items: [URL]
    let store: PlaybackStore
    let playing: () -> URL?
    let onMoved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tree: [(url: URL, depth: Int)] = []
    @State private var destination: URL?
    @State private var subtitleCount = 0
    @State private var isMoving = false
    @State private var isConfirmingConflict = false
    @State private var namePrompt: NamePrompt?
    @State private var errorMessage: String?
    @ScaledMetric(relativeTo: .body) private var indent = 20.0

    private var source: URL? { MoveDestination.source(of: items) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("New Folder", systemImage: "folder.badge.plus", action: requestNewFolder)
                }
                Section {
                    ForEach(tree, id: \.url) { node in
                        folderRow(node.url, depth: node.depth)
                    }
                }
            }
            .navigationTitle(Text("Move \(items.count) Items"))
            .navigationSubtitle(
                subtitleCount > 0 ? Text("Includes \(subtitleCount) matching subtitles") : Text(verbatim: "")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isMoving {
                        ProgressView()
                    } else {
                        Button("Move") { Task { await move(onConflict: .fail) } }
                            .disabled(destination == nil)
                    }
                }
            }
            .namePrompt($namePrompt)
            .alert("An Item with the Same Name Exists", isPresented: $isConfirmingConflict) {
                Button("Keep Both") { Task { await move(onConflict: .keepBoth) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Moved items with the same name will get a number added.")
            }
            .alert("Couldn't Complete the Operation", item: $errorMessage) { _ in
            } message: {
                Text($0)
            }
            .sensoryFeedback(.warning, trigger: isConfirmingConflict) { _, confirming in confirming }
            .errorFeedback(for: errorMessage)
            .task { await load() }
        }
        .interactiveDismissDisabled(isMoving)
    }

    private func folderRow(_ url: URL, depth: Int) -> some View {
        let status = MoveDestination.status(of: url, moving: items, from: source)
        let isSelected = destination == url
        return Button {
            destination = url
        } label: {
            HStack {
                Label {
                    (depth == 0 ? Text("Library") : Text(verbatim: url.lastPathComponent))
                        .lineLimit(2)
                        .truncationMode(.middle)
                } icon: {
                    Image(systemName: "folder")
                }
                // 大字号下限制缩进，完整层级由 VoiceOver 朗读。
                .padding(.leading, Double(dynamicTypeSize.isAccessibilitySize ? min(depth, 2) : depth) * indent)
                Spacer()
                if status == .current {
                    Text("Current Location")
                        .foregroundStyle(.secondary)
                }
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .disabled(status != .available)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(
            LibraryVideo.subfolderPath(of: url, in: .documentsDirectory).map { Text(verbatim: $0) }
                ?? Text(verbatim: "")
        )
        .accessibilityHint(
            status == .insideMovedFolder
                ? Text("A folder can't be moved into itself or one of its subfolders.") : Text(verbatim: ""))
    }

    private func load() async {
        let items = items
        do {
            tree = try await OffMain.run { try LibraryFiles.folderTree(under: .documentsDirectory) }
            subtitleCount = try await OffMain.run { try LibraryFiles.counts(for: items).subtitles }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func requestNewFolder() {
        // 用目录树里的原始 URL。规范化后的 `source` 可能与列表行的 URL 不相等。
        let current = tree.first { MoveDestination.status(of: $0.url, moving: items, from: source) == .current }?.url
        let parent = destination ?? current ?? .documentsDirectory
        let parentName =
            parent == .documentsDirectory
            ? String(localized: "Library") : DisplayName.truncated(parent.lastPathComponent)
        namePrompt = NamePrompt(
            title: "New Folder", message: "Creates the folder in “\(parentName)”.", confirmLabel: "Create",
            text: String(localized: "Untitled Folder")
        ) { name in
            let folder = try await OffMain.run { try LibraryFiles.createFolder(named: name, in: parent) }
            await load()
            destination = folder
        }
    }

    private func move(onConflict policy: ConflictPolicy) async {
        guard let destination else { return }
        let items = items
        let playing = playing()
        isMoving = true
        defer { isMoving = false }
        do {
            let moves = try await OffMain.run {
                try LibraryFiles.ensureNotPlaying(items, playing: playing)
                return try LibraryFiles.move(items, to: destination, onConflict: policy)
            }
            store.moved(moves) { SubtitleTrackKey.afterMove($0, from: $1.from, to: $1.to) }
            onMoved()
            dismiss()
        } catch LibraryError.conflict {
            isConfirmingConflict = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
