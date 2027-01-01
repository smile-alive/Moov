import SwiftUI

/// iPhone 和 iPhone Duo 外屏的片库列表。
struct LibraryFolderList: View {
    @Bindable var model: LibraryFolderModel
    let previews: MediaPreviewLoader
    @Binding var path: [LibraryRoute]
    @Binding var topItem: URL?

    @State private var visibleItems: Set<URL> = []

    var body: some View {
        ScrollViewReader { proxy in
            List(selection: $model.listSelection) {
                if model.isSearching {
                    ForEach(model.searchResults) { video in
                        VideoListRow(
                            video: video,
                            subfolder: LibraryVideo.subfolderPath(of: video.file.url, in: model.directory),
                            previews: previews, model: model, path: $path
                        )
                        .modifier(ScrollVisibilityTracker(id: video.id, visibleItems: $visibleItems))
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
                            ForEach(model.folders) {
                                FolderListRow(folder: $0, model: model)
                                    .modifier(ScrollVisibilityTracker(id: $0.id, visibleItems: $visibleItems))
                            }
                            ForEach(model.videos) {
                                VideoListRow(video: $0, subfolder: nil, previews: previews, model: model, path: $path)
                                    .modifier(ScrollVisibilityTracker(id: $0.id, visibleItems: $visibleItems))
                            }
                        }
                    }
                }
            }
            // 列表为空时系统会换成白底，删掉最后一个视频时整页会闪一下。
            .scrollContentBackground(.hidden)
            // 列表不带动画跳过去时，导航栏的大标题不会收起，之后手动滚动也收不回去。
            .restoresTopItem(
                $topItem, visibleItems: visibleItems, order: model.itemOrder, proxy: proxy, animation: .default)
        }
    }
}
