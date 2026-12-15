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
    @State private var editMode: EditMode = .inactive
    @State private var selection: Set<URL> = []
    @State private var namePrompt: NamePrompt?
    @State private var moveRequest: MoveRequest?
    @State private var deletion: DeletionRequest?
    @State private var infoVideo: LibraryVideo?
    @State private var isImporting = false
    @State private var busy: LocalizedStringResource?
    @State private var errorMessage: String?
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
        _model = State(initialValue: LibraryFolderModel(directory: directory, isRoot: isRoot, store: store))
    }

    private var directory: URL { model.directory }
    private var isRoot: Bool { model.isRoot }
    private var isSearching: Bool { model.isSearching }
    private var isEditing: Bool { editMode.isEditing }

    private var folders: [LibraryFolder] { model.listing?.folders ?? [] }

    private var videos: [LibraryVideo] {
        (model.listing?.videos ?? []).filter { !pendingDeletion.hidden.contains($0.file.url) }
    }

    private var continueWatching: (video: LibraryVideo, snapshot: PlaybackSnapshot)? {
        model.continueWatching.flatMap { pendingDeletion.hidden.contains($0.video.file.url) ? nil : $0 }
    }

    var body: some View {
        let results =
            isSearching
            ? model.searchResults(sort: sort).filter { !pendingDeletion.hidden.contains($0.file.url) } : []
        let selectable = selectableIDs(results)
        // 切换成 nil 绑定时，勾选圈出现不带动画，行内容会瞬间偏移。改为非编辑时丢弃写入，避免返回列表后保留选中底色。
        let listSelection = Binding(get: { selection }, set: { if isEditing { selection = $0 } })
        List(selection: listSelection) {
            if isSearching {
                ForEach(results) { video in
                    videoRow(video, subfolder: LibraryVideo.subfolderPath(of: video.file.url, in: directory))
                }
            } else {
                // 继续观看与视频行共用 URL，不能同时参与多选。
                if !isEditing, let continueWatching {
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
                if !folders.isEmpty || !videos.isEmpty {
                    Section("All Videos") {
                        ForEach(folders) { folderRow($0) }
                        ForEach(sort.sorted(videos, lastPlayed: model.lastPlayed)) {
                            videoRow($0, subfolder: nil)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))
        .environment(\.editMode, $editMode)
        .disabled(busy != nil)
        .overlay {
            if isSearching {
                if let searchError = model.searchError {
                    ContentUnavailableView(
                        "Can't Read Library", systemImage: "exclamationmark.triangle", description: Text(searchError))
                } else if model.searchPool != nil, results.isEmpty {
                    ContentUnavailableView.search(text: model.appliedQuery)
                }
            } else if let loadError = model.loadError {
                ContentUnavailableView(
                    "Can't Read Library", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if model.listing == nil {
                if showsLoading { ProgressView() }
            } else if showsEmptyState {
                // 覆盖层不继承列表的禁用状态。
                LibraryEmptyState(isRoot: isRoot, onImport: { isImporting = true }, onNewFolder: requestNewFolder)
                    .disabled(busy != nil)
            }
        }
        // 放在空状态之后，否则删掉最后一个视频时空状态会盖住撤销按钮。
        .undoDeletionBar(pendingDeletion)
        .overlay {
            if let busy, !isTransferring {
                ProgressCard(title: busy)
            }
        }
        // 空状态已有大标题。切换标题模式会导致返回列表时大标题无法展开。
        .navigationTitle(showsEmptyState ? Text(verbatim: "") : title)
        .toolbar {
            if showsEmptyState {
                ToolbarItem(placement: .principal) {
                    title
                        .font(.headline)
                        .lineLimit(1)
                }
            }
        }
        .navigationBarBackButtonHidden(isEditing)
        .committedSearchable($query)
        .toolbar { toolbarContent(selectable: selectable) }
        .refreshable { await reload() }
        .task(id: refreshToken) { await reload() }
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
        .onChange(of: selectable) { _, selectable in
            selection = LibrarySelection.pruned(selection, selectable: selectable)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await reload() } }
        }
        .onChange(of: previews.changedFileCount) {
            Task {
                try? await Task.sleep(for: .seconds(2))
                await reload()
            }
        }
        .onChange(of: LibraryRoute.playing(in: path)) { _, playing in
            guard playing != nil else { return }
            deletion = nil
            namePrompt = nil
            moveRequest = nil
            infoVideo = nil
            isImporting = false
        }
        .namePrompt($namePrompt)
        .sheet(item: $infoVideo) { MediaInfoSheet(video: $0) }
        .alert("Couldn't Complete the Operation", item: $errorMessage) { _ in
        } message: {
            Text($0)
        }
        .errorFeedback(for: errorMessage)
        .sheet(item: $moveRequest, onDismiss: { Task { await reload() } }) { request in
            MoveSheet(
                items: request.items, store: store, playing: { LibraryRoute.playing(in: path) }, onMoved: endEditing)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: ImportTypes.all, allowsMultipleSelection: true) {
            result in
            switch result {
            case .success(let urls): onImport(urls, directory)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
    }

    private var sortPicker: some View {
        Picker("Sort By", selection: $sort) {
            ForEach(LibrarySort.allCases) { option in
                Text(option.title).tag(option)
            }
        }
    }

    private var showsEmptyState: Bool {
        !isSearching && model.loadError == nil && model.listing != nil && folders.isEmpty && videos.isEmpty
            && continueWatching == nil
    }

    private var title: Text {
        if isEditing { return selection.isEmpty ? Text("Select Items") : Text("\(selection.count) Selected") }
        return isRoot ? Text("Library") : Text(verbatim: DisplayName.truncated(directory.lastPathComponent, limit: 32))
    }

    @ToolbarContentBuilder private func toolbarContent(selectable: Set<URL>) -> some ToolbarContent {
        if isEditing {
            ToolbarItem(placement: .topBarLeading) {
                Button(allSelected(selectable) ? "Deselect All" : "Select All") {
                    selection = allSelected(selectable) ? [] : selectable
                }
                .disabled(selectable.isEmpty)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", systemImage: "checkmark", role: .confirm, action: endEditing)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Move", systemImage: "folder") { requestMove(visibleSelection(selectable)) }
                    .disabled(selection.isEmpty || busy != nil)
                Spacer()
                Button("Delete", systemImage: "trash", role: .destructive) {
                    requestDelete(visibleSelection(selectable), anchor: nil)
                }
                .disabled(selection.isEmpty || busy != nil)
                .deletionConfirmation($deletion, anchor: nil, onConfirm: confirmDelete)
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Section {
                        Button("Select", systemImage: "checkmark.circle") {
                            withAnimation { editMode = .active }
                        }
                        .disabled(selectable.isEmpty)
                        Button("New Folder", systemImage: "folder.badge.plus", action: requestNewFolder)
                        Button("Import", systemImage: "square.and.arrow.down") { isImporting = true }
                    }
                    Section {
                        sortPicker
                            .pickerStyle(.menu)
                    }
                    Section {
                        Button("Settings", systemImage: "gearshape") { path.append(.settings) }
                    }
                }
                .disabled(busy != nil)
            }
        }
    }

    // MARK: 行

    private func videoRow(_ video: LibraryVideo, subfolder: String?) -> some View {
        let url = video.file.url
        // 在行内读取缩略图，避免每生成一张就重新过滤和排序整个列表。
        return NavigationLink(value: LibraryRoute.video(video.file)) {
            VideoRow(video: video, previews: previews, progress: model.progress(of: video), subfolder: subfolder)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .contextMenu {
            Section {
                Button("Play", systemImage: "play") { path.append(.video(video.file)) }
                Button("Media Info", systemImage: "info.circle") { infoVideo = video }
            }
            manageSection(url, renameText: video.file.name, fileExtension: url.pathExtension)
            deleteSection(url)
        } preview: {
            VideoMenuPreview(video: video, previews: previews)
        }
        .swipeActions { swipeDelete(url) }
        .deletionConfirmation($deletion, anchor: url, onConfirm: confirmDelete)
    }

    private func folderRow(_ folder: LibraryFolder) -> some View {
        NavigationLink(value: LibraryRoute.folder(folder.url)) {
            FolderRow(folder: folder)
        }
        .contextMenu {
            manageSection(folder.url, renameText: folder.name, fileExtension: nil)
            deleteSection(folder.url)
        }
        .swipeActions { swipeDelete(folder.url) }
        .deletionConfirmation($deletion, anchor: folder.url, onConfirm: confirmDelete)
    }

    private func manageSection(_ url: URL, renameText: String, fileExtension: String?) -> some View {
        Section {
            Button("Rename", systemImage: "pencil") {
                requestRename(url, text: renameText, fileExtension: fileExtension)
            }
            Button("Move To…", systemImage: "folder") { requestMove([url]) }
        }
    }

    private func deleteSection(_ url: URL) -> some View {
        Section {
            Button("Delete", systemImage: "trash", role: .destructive) { requestDelete([url], anchor: url) }
        }
    }

    /// SwiftUI 会在数据变化前先移除带 `destructive` 操作的行，确认或统计数量期间行会闪回。
    private func swipeDelete(_ url: URL) -> some View {
        Button("Delete", systemImage: "trash") { requestDelete([url], anchor: url) }
            .tint(.red)
    }

    // MARK: 选择

    private func selectableIDs(_ results: [LibraryVideo]) -> Set<URL> {
        if isSearching { return Set(results.map(\.id)) }
        return Set(folders.map(\.id) + videos.map(\.id))
    }

    private func allSelected(_ selectable: Set<URL>) -> Bool {
        !selectable.isEmpty && selectable.isSubset(of: selection)
    }

    /// 提交操作时 `onChange` 可能尚未清理不可见的选项。
    private func visibleSelection(_ selectable: Set<URL>) -> [URL] {
        Array(LibrarySelection.pruned(selection, selectable: selectable))
    }

    private func endEditing() {
        withAnimation {
            editMode = .inactive
            selection = []
        }
    }

    // MARK: 文件操作

    private func requestNewFolder() {
        let location = isRoot ? String(localized: "Library") : DisplayName.truncated(directory.lastPathComponent)
        let directory = directory
        namePrompt = NamePrompt(
            title: "New Folder", message: "Will be created in “\(location)”.", confirmLabel: "Create",
            text: String(localized: "Untitled Folder")
        ) { name in
            _ = try await OffMain.run { try LibraryFiles.createFolder(named: name, in: directory) }
            await reload()
        }
    }

    private func requestRename(_ url: URL, text: String, fileExtension: String?) {
        namePrompt = NamePrompt(
            title: "Rename", message: fileExtension.map { "The file extension “.\($0)” won't change." },
            confirmLabel: "Rename", text: text
        ) { [model, pendingDeletion, path = $path] name in
            // 待删项可能在被改名的文件夹里，先删掉，免得路径失效。
            await pendingDeletion.commit()
            try await model.rename(url, to: name, playing: LibraryRoute.playing(in: path.wrappedValue))
            await reload()
        }
    }

    private func requestMove(_ items: [URL]) {
        Task {
            await pendingDeletion.commit()
            moveRequest = MoveRequest(items: items)
        }
    }

    /// 只删视频时可以撤销。文件夹里有什么用户看不到，仍要确认。
    private func requestDelete(_ items: [URL], anchor: URL?) {
        let items = LibrarySelection.removingDescendants(items)
        Task {
            // 确认框核对的数量要按上一批删完后的磁盘状态算。
            await pendingDeletion.commit()
            do {
                let counts = try await OffMain.run { try LibraryFiles.counts(for: items) }
                guard LibraryRoute.playing(in: path) == nil else { return }
                guard counts.folders > 0 else {
                    await pendingDeletion.schedule(
                        items, message: PendingDeletion.message(videos: items, subtitles: counts.subtitles))
                    endEditing()
                    return
                }
                deletion = DeletionRequest(
                    items: items, videos: counts.videos, subtitles: counts.subtitles, folders: counts.folders,
                    anchor: anchor)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func confirmDelete(_ request: DeletionRequest) {
        Task { await delete(request) }
    }

    private func delete(_ request: DeletionRequest) async {
        busy = "Deleting…"
        do {
            try await model.delete(
                request.items, confirmed: request.counts, playing: LibraryRoute.playing(in: path))
            endEditing()
        } catch {
            errorMessage = error.localizedDescription
        }
        busy = nil
        await reload()
    }

    // MARK: 加载

    private func reload() async {
        await model.reload {
            // 播放页仍在栈顶时，等返回片库再退出失效目录。
            guard path.last == .folder(directory) else { return false }
            path.removeLast()
            return true
        }
    }

    private func watchDirectory() async {
        for await _ in DirectoryEvents.stream(for: directory) {
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            await reload()
        }
    }
}
