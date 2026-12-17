import SwiftUI

struct LibraryFolderView: View {
    let store: PlaybackStore
    let previews: MediaPreviewLoader
    let pendingDeletion: PendingDeletion
    let refreshToken: Int
    let isTransferring: Bool
    let onImport: ([URL], URL) -> Void
    @Binding var path: [LibraryRoute]

    @State private var model: LibraryFolderModel
    @AppStorage(LibrarySort.storageKey) private var sort = LibrarySort.dateAdded
    @State private var showsLoading = false
    @State private var query = ""
    @State private var isImporting = false
    @Environment(\.scenePhase) private var scenePhase

    init(
        directory: URL, isRoot: Bool, store: PlaybackStore, previews: MediaPreviewLoader,
        pendingDeletion: PendingDeletion, refreshToken: Int,
        isTransferring: Bool, onImport: @escaping ([URL], URL) -> Void, path: Binding<[LibraryRoute]>
    ) {
        self.store = store
        self.previews = previews
        self.pendingDeletion = pendingDeletion
        self.refreshToken = refreshToken
        self.isTransferring = isTransferring
        self.onImport = onImport
        _path = path
        _model = State(
            initialValue: LibraryFolderModel(
                directory: directory, isRoot: isRoot, store: store, pendingDeletion: pendingDeletion,
                leaveDirectory: {
                    // 播放页仍在栈顶时，等返回片库再退出失效目录。
                    guard path.wrappedValue.last == .folder(directory) else { return false }
                    path.wrappedValue.removeLast()
                    return true
                },
                playing: { LibraryRoute.playing(in: path.wrappedValue) }))
    }

    private var directory: URL { model.directory }

    var body: some View {
        @Bindable var model = model
        List(selection: $model.listSelection) {
            if model.isSearching {
                ForEach(model.searchResults) { video in
                    VideoListRow(
                        video: video, subfolder: LibraryVideo.subfolderPath(of: video.file.url, in: directory),
                        previews: previews, model: model, path: $path)
                }
            } else {
                // 继续观看与视频行共用 URL，不能同时参与多选。
                if !model.isEditing, let continueWatching = model.continueWatching {
                    Section("Continue Watching") {
                        NavigationLink(value: LibraryRoute.video(continueWatching.video.file)) {
                            ContinueWatchingRow(
                                video: continueWatching.video, previews: previews,
                                position: continueWatching.snapshot.position,
                                duration: continueWatching.snapshot.duration)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        // 没有选择 tag 的行在常驻选择绑定下点一次会推入两次播放页。编辑时本节隐藏，不会和视频行重复选中。
                        .tag(continueWatching.video.file.url)
                    }
                }
                if !model.folders.isEmpty || !model.videos.isEmpty {
                    Section("All Videos") {
                        ForEach(model.folders) { FolderListRow(folder: $0, model: model) }
                        ForEach(model.videos) {
                            VideoListRow(video: $0, subfolder: nil, previews: previews, model: model, path: $path)
                        }
                    }
                }
            }
        }
        .environment(\.editMode, $model.editMode)
        .disabled(model.busy != nil)
        .overlay {
            LibraryFolderStatus(model: model, showsLoading: showsLoading) { isImporting = true }
        }
        // 放在空状态之后，否则删掉最后一个视频时空状态会盖住撤销按钮。
        .undoDeletionBar(pendingDeletion)
        .overlay {
            if let busy = model.busy, !isTransferring {
                ProgressCard(title: busy)
            }
        }
        // 空状态已有大标题。切换标题模式会导致返回列表时大标题无法展开。
        .navigationTitle(model.showsEmptyState ? Text(verbatim: "") : title)
        .toolbar {
            if model.showsEmptyState {
                ToolbarItem(placement: .principal) {
                    title
                        .font(.headline)
                        .lineLimit(1)
                }
            }
        }
        .navigationBarBackButtonHidden(model.isEditing)
        .committedSearchable($query)
        .toolbar { toolbarContent }
        .refreshable { await model.reload() }
        .task(id: refreshToken) { await model.reload() }
        .task(id: directory) { await watchDirectory() }
        .task {
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            showsLoading = true
        }
        .task(id: query) {
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
            }
            await model.applyQuery(query)
        }
        // 排序存放在 `@AppStorage`，待删项存放在 `PendingDeletion`，模型都观察不到，只能在变化时通知。
        .onChange(of: sort, initial: true) { model.sort = sort }
        .onChange(of: pendingDeletion.hidden) { model.pendingDeletionChanged() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.reload() } }
        }
        .onChange(of: previews.changedFileCount) {
            Task {
                try? await Task.sleep(for: .seconds(2))
                await model.reload()
            }
        }
        .onChange(of: LibraryRoute.playing(in: path)) { _, playing in
            guard playing != nil else { return }
            model.dismissPresentations()
            isImporting = false
        }
        .namePrompt($model.namePrompt)
        .sheet(item: $model.infoVideo, content: MediaInfoSheet.init)
        .alert("Couldn't Complete the Operation", item: $model.errorMessage) { _ in
        } message: {
            Text($0)
        }
        .errorFeedback(for: model.errorMessage)
        .sheet(item: $model.moveRequest, onDismiss: { Task { await model.reload() } }) { request in
            MoveSheet(
                items: request.items, store: store, playing: { LibraryRoute.playing(in: path) },
                onMoved: model.endEditing)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: ImportTypes.all, allowsMultipleSelection: true) {
            result in
            switch result {
            case .success(let urls): onImport(urls, directory)
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
    }

    private var title: Text {
        if model.isEditing {
            return model.selection.isEmpty ? Text("Select Items") : Text("\(model.selection.count) Selected")
        }
        return model.isRoot
            ? Text("Library") : Text(verbatim: DisplayName.truncated(directory.lastPathComponent, limit: 32))
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        @Bindable var model = model
        if model.isEditing {
            ToolbarItem(placement: .topBarLeading) {
                Button(model.allSelected ? "Deselect All" : "Select All", action: model.toggleSelectAll)
                    .disabled(model.selectable.isEmpty)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", systemImage: "checkmark", role: .confirm, action: model.endEditing)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Move", systemImage: "folder") { model.requestMove(model.selectedItems) }
                    .disabled(model.selection.isEmpty || model.busy != nil)
                Spacer()
                Button("Delete", systemImage: "trash", role: .destructive) {
                    model.requestDelete(model.selectedItems, anchor: nil)
                }
                .disabled(model.selection.isEmpty || model.busy != nil)
                .deletionConfirmation($model.deletion, anchor: nil, onConfirm: model.confirmDelete)
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Section {
                        Button("Select", systemImage: "checkmark.circle", action: model.beginEditing)
                            .disabled(model.selectable.isEmpty)
                        Button("New Folder", systemImage: "folder.badge.plus", action: model.requestNewFolder)
                        Button("Import", systemImage: "square.and.arrow.down") { isImporting = true }
                    }
                    Section {
                        SortPicker(sort: $sort)
                            .pickerStyle(.menu)
                    }
                    Section {
                        Button("Settings", systemImage: "gearshape") { path.append(.settings) }
                    }
                }
                .disabled(model.busy != nil)
            }
        }
    }

    private func watchDirectory() async {
        for await _ in DirectoryEvents.stream(for: directory) {
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            await model.reload()
        }
    }
}
