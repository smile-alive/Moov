import SwiftUI

/// 片库的一页：一个目录里的文件夹和视频（PRD 4.2），以及文件管理（PRD 4.3）和导入（PRD 4.1）。
/// 根目录和子目录共用，根目录顶部多一行「继续观看」。数据和规则在 `LibraryFolderModel`。
struct LibraryFolderView: View {
    let store: PlaybackStore
    let previews: MediaPreviewLoader
    /// 从播放页返回、导入结束时由 `LibraryView` 递增，触发重新读取列表、进度和最近播放。
    let refreshToken: Int
    /// `LibraryView` 正在导入或打开并显示进度卡片，这时不再叠一张删除的卡片。
    let isTransferring: Bool
    /// 选好要导入的文件后交给 `LibraryView`，拷进第二个参数的目录。导入的进度、取消和结果提示都在那一层，不随这一页消失。
    let onImport: ([URL], URL) -> Void
    @Binding var path: [LibraryRoute]

    @State private var model: LibraryFolderModel
    @AppStorage(LibrarySort.storageKey) private var sort = LibrarySort.dateAdded
    /// 首次读取超过一小会儿还没完成时才显示转圈，读得快时不闪一下。
    @State private var showsLoading = false
    @State private var query = ""
    @State private var editMode: EditMode = .inactive
    @State private var selection: Set<URL> = []
    @State private var namePrompt: NamePrompt?
    @State private var moveRequest: MoveRequest?
    @State private var deletion: DeletionRequest?
    @State private var infoVideo: LibraryVideo?
    @State private var isImporting = false
    /// 正在进行的慢操作（删除），非 nil 时显示忙碌指示并停用列表和工具栏。导入期间由 `LibraryView` 停用整个片库。
    @State private var busy: LocalizedStringResource?
    @State private var errorMessage: String?
    @Environment(\.scenePhase) private var scenePhase

    init(
        directory: URL, isRoot: Bool, store: PlaybackStore, previews: MediaPreviewLoader, refreshToken: Int,
        isTransferring: Bool, onImport: @escaping ([URL], URL) -> Void, path: Binding<[LibraryRoute]>
    ) {
        self.store = store
        self.previews = previews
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

    var body: some View {
        // 过滤、排序和可选集合每次 body 只算一次，列表、空状态和工具栏共用。
        let results = isSearching ? model.searchResults(sort: sort) : []
        let selectable = selectableIDs(results)
        // 不在编辑时不交出 selection，否则点过的行从播放页、子文件夹返回后一直是选中的灰底。
        List(selection: isEditing ? $selection : nil) {
            if isSearching {
                ForEach(results) { video in
                    videoRow(video, subfolder: LibraryVideo.subfolderPath(of: video.file.url, in: directory))
                }
            } else {
                // 编辑模式下隐藏，因为它和列表里的同一个视频是同一个 URL，不能参与勾选。
                if !isEditing, let continueWatching = model.continueWatching {
                    Section("Continue Watching") {
                        NavigationLink(value: LibraryRoute.video(continueWatching.video.file)) {
                            ContinueWatchingRow(
                                video: continueWatching.video, previews: previews,
                                position: continueWatching.snapshot.position,
                                duration: continueWatching.snapshot.duration)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                    }
                }
                if let listing = model.listing, !listing.isEmpty {
                    Section {
                        ForEach(listing.folders) { folderRow($0) }
                        ForEach(sort.sorted(listing.videos, lastPlayed: model.lastPlayed)) {
                            videoRow($0, subfolder: nil)
                        }
                    } header: {
                        HStack {
                            Text("All Videos")
                            Spacer()
                            Menu {
                                sortPicker
                            } label: {
                                HStack(spacing: 4) {
                                    Text(sort.title)
                                    Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                                }
                            }
                            .accessibilityLabel("Sort By")
                            .accessibilityValue(Text(sort.title))
                        }
                    }
                }
            }
        }
        // 底色自己画，因为没有任何行的列表系统给白底，和有内容时的灰底不一致。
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
                // 引导页叠在停用的列表上面，删除期间要自己停用。
                LibraryEmptyState(isRoot: isRoot, onImport: { isImporting = true }, onNewFolder: requestNewFolder)
                    .disabled(busy != nil)
            }
        }
        .overlay {
            if let busy, !isTransferring {
                ProgressCard(title: busy)
            }
        }
        // 引导页自己有大标题，所以导航栏的大标题留空，名字放到导航栏中间的小标题里，页面上不出现两个大标题。
        // 不切换标题的显示模式，因为从小标题切回大标题后，系统不会把大标题展开。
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
        .searchable(text: $query)
        // 搜索激活时若由系统收起导航栏，推入播放页后系统会把它恢复出来，盖掉播放页的隐藏设置。
        .searchPresentationToolbarBehavior(.avoidHidingContent)
        .toolbar { toolbarContent(selectable: selectable) }
        .refreshable { await reload() }
        // 出现时（含从子目录、播放页返回）和 `refreshToken` 变化时都重新读取。
        .task(id: refreshToken) { await reload() }
        .task(id: directory) { await watchDirectory() }
        .task {
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            showsLoading = true
        }
        .task(id: query) {
            // 清空（含点取消）立即生效，输入中等停顿再搜。
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
            }
            await model.applyQuery(query)
        }
        // 搜索词、目录内容变化后，看不见的项不能留在选择里被移动或删除（PRD 4.3）。
        .onChange(of: selectable) { _, selectable in
            selection = LibrarySelection.pruned(selection, selectable: selectable)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await reload() } }
        }
        .onChange(of: previews.changedFileCount) {
            // 等拷贝再写一会儿，拷贝期间大约每两秒重新探测一次，不连续重试。
            Task {
                try? await Task.sleep(for: .seconds(2))
                await reload()
            }
        }
        // 外部打开文件会直接推入播放页，盖在下面的确认框、改名框、移动页、文件选择器不能留着对正在播放的文件操作。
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

    /// 目录读出来是空的，也没有「继续观看」时，显示引导页。
    private var sortPicker: some View {
        Picker("Sort By", selection: $sort) {
            ForEach(LibrarySort.allCases) { option in
                Text(option.title).tag(option)
            }
        }
    }

    private var showsEmptyState: Bool {
        !isSearching && model.loadError == nil && model.listing?.isEmpty == true && model.continueWatching == nil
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
                // 和文件 App 一样用对勾表示完成。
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
        // 缩略图由 VideoRow、VideoMenuPreview 自己读，如果在这里读，每生成一张缩略图整页都要重新过滤、排序。
        return NavigationLink(value: LibraryRoute.video(video.file)) {
            VideoRow(video: video, previews: previews, progress: model.progress(of: video), subfolder: subfolder)
        }
        // 点视频行是播放，不是进入目录，所以不显示右侧箭头，文件夹行保留（PRD 4.2）。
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

    /// 不用 destructive 角色，否则在确认前行就被动画移除了。
    private func swipeDelete(_ url: URL) -> some View {
        Button("Delete", systemImage: "trash") { requestDelete([url], anchor: url) }
            .tint(.red)
    }

    // MARK: 选择

    private func selectableIDs(_ results: [LibraryVideo]) -> Set<URL> {
        if isSearching { return Set(results.map(\.id)) }
        return Set((model.listing?.folders.map(\.id) ?? []) + (model.listing?.videos.map(\.id) ?? []))
    }

    private func allSelected(_ selectable: Set<URL>) -> Bool {
        !selectable.isEmpty && selectable.isSubset(of: selection)
    }

    /// 交给移动和删除的项，再裁剪一次，不依赖 onChange 已经跑过。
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
            title: "New Folder", message: "Creates the folder in “\(location)”.", confirmLabel: "Create",
            text: String(localized: "Untitled Folder")
        ) { name in
            _ = try await OffMain.run { try LibraryFiles.createFolder(named: name, in: directory) }
            await reload()
        }
    }

    /// 视频只改不含扩展名的部分（`text` 是主文件名），名下字幕跟着改。
    private func requestRename(_ url: URL, text: String, fileExtension: String?) {
        namePrompt = NamePrompt(
            title: "Rename", message: fileExtension.map { "The file extension “.\($0)” won't change." },
            confirmLabel: "Rename", text: text
        ) { [model, path = $path] name in
            try await model.rename(url, to: name, playing: LibraryRoute.playing(in: path.wrappedValue))
            await reload()
        }
    }

    private func requestMove(_ items: [URL]) {
        moveRequest = MoveRequest(items: items)
    }

    /// 先在后台算好数量再弹确认框，因为删文件夹要递归统计视频数。
    private func requestDelete(_ items: [URL], anchor: URL?) {
        // 同时选了文件夹和它里面的项时只算文件夹，确认框的「N 项」才不重复。
        let items = LibrarySelection.removingDescendants(items)
        Task {
            do {
                let counts = try await OffMain.run { try LibraryFiles.counts(for: items) }
                // 统计期间外部打开推入了播放页，确认框不能从被盖住的片库里弹出来。
                guard LibraryRoute.playing(in: path) == nil else { return }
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
            // 这一层文件夹在 App 外被删除或改名时退回上一层。播放页盖在上面时先不动，关闭播放页后的重新加载再退。
            guard path.last == .folder(directory) else { return false }
            path.removeLast()
            return true
        }
    }

    private func watchDirectory() async {
        for await _ in DirectoryEvents.stream(for: directory) {
            // 去抖。一次拷贝或移动会连发好几个事件，等它们停下来再读一次。
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            await reload()
        }
    }
}
