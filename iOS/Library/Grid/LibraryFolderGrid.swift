import SwiftUI

struct LibraryFolderGrid: View {
    let model: LibraryFolderModel
    let previews: MediaPreviewLoader
    @Binding var path: [LibraryRoute]
    @Binding var topItem: URL?

    @State private var columnCount = 2
    @State private var visibleItems: Set<URL> = []

    var body: some View {
        ScrollViewReader { proxy in
            grid
                .restoresTopItem($topItem, visibleItems: visibleItems, order: model.itemOrder, proxy: proxy)
        }
    }

    private var grid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: 16, alignment: .top),
            count: columnCount)
        // 被删的项画在补位的项上面，要赶在补位前淡完，否则两张封面会混在一起。
        let removal = AnyTransition.opacity.animation(.easeOut(duration: 0.12))
        return ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
                if model.isSearching {
                    ForEach(model.searchResults) { video in
                        VideoGridItem(
                            video: video,
                            subfolder: LibraryVideo.subfolderPath(of: video.file.url, in: model.directory),
                            previews: previews, model: model, path: $path
                        )
                        .modifier(ScrollVisibilityTracker(id: video.id, visibleItems: $visibleItems))
                        .transition(removal)
                    }
                } else {
                    if !model.isEditing, let continueWatching = model.continueWatching {
                        Section {
                            LibraryGridButton(
                                url: continueWatching.video.file.url, route: .video(continueWatching.video.file),
                                model: model, path: $path
                            ) {
                                VideoGridCell(
                                    video: continueWatching.video, previews: previews, progress: nil,
                                    remaining: continueWatching.snapshot.duration - continueWatching.snapshot.position)
                            }
                        } header: {
                            LibraryGridHeader(title: "Continue Watching")
                        }
                    }
                    if !model.folders.isEmpty || !model.videos.isEmpty {
                        Section {
                            ForEach(model.folders) {
                                FolderGridItem(folder: $0, model: model, path: $path)
                                    .modifier(ScrollVisibilityTracker(id: $0.id, visibleItems: $visibleItems))
                                    .transition(removal)
                            }
                            ForEach(model.videos) {
                                VideoGridItem(video: $0, subfolder: nil, previews: previews, model: model, path: $path)
                                    .modifier(ScrollVisibilityTracker(id: $0.id, visibleItems: $visibleItems))
                                    .transition(removal)
                            }
                        } header: {
                            LibraryGridHeader(title: "All Videos")
                        }
                    }
                }
            }
            // 与导航栏大标题的左边距对齐。
            .padding(.horizontal, 20)
            .scenePadding(.bottom)
        }
        .onGeometryChange(for: Int.self) {
            LibraryGridLayout.columnCount(width: $0.size.width)
        } action: {
            columnCount = $0
        }
    }
}
