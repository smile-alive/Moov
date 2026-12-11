import SwiftUI

/// 「移动到」Sheet（PRD 4.3），按目录树选目标文件夹，可在其中新建文件夹。目标里有同名项时让用户选「保留两者」或取消。
struct MoveSheet: View {
    let items: [URL]
    let store: PlaybackStore
    /// 点「移动」那一刻正在播放的视频，见 `LibraryFiles.ensureNotPlaying`。
    let playing: () -> URL?
    /// 移动成功、Sheet 关闭前调用。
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
            // 同名冲突是移动没完成、要用户做决定，用警告触感；只在提示弹出时震。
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
                // 辅助功能字号下缩进封顶，深层文件夹的名字才放得下；层级由 accessibilityValue 的路径补足。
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
        // 缩进只是视觉层级，读出所在路径，同名文件夹才分得清。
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

    /// 新文件夹建在选中的目标里，建好后直接选中它。没选时建在被移动项所在的文件夹（在 Show/ 里多选后新建得到
    /// Show/Season 1）；被移动项分散在不同文件夹（搜索结果多选）时建在片库根目录。
    private func requestNewFolder() {
        // 当前位置取目录树里那一行的 URL，不用 `source`，因为它由规范化路径重建，和行的 URL、`.documentsDirectory` 不一定相等。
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
            for move in moves {
                store.moved(from: move.from, to: move.to) {
                    SubtitleTrackKey.afterMove($0, from: move.from, to: move.to)
                }
            }
            onMoved()
            dismiss()
        } catch LibraryError.conflict {
            isConfirmingConflict = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
