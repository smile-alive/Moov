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
    /// iPhone Duo 开合时列表和网格互换，靠它回到原来滚到的那一项。
    @State private var topItem: URL?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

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

    /// iPad 和 iPhone Duo 内屏宽高都是 regular，单列列表会被拉得很宽，改用网格。Pro Max 横屏只有宽度是 regular，仍用列表。
    private var usesGrid: Bool { horizontalSizeClass == .regular && verticalSizeClass == .regular }

    var body: some View {
        @Bindable var model = model
        Group {
            if usesGrid {
                LibraryFolderGrid(model: model, previews: previews, path: $path, topItem: $topItem)
            } else {
                LibraryFolderList(model: model, previews: previews, path: $path, topItem: $topItem)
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
