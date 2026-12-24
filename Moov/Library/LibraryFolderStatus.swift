import SwiftUI

/// 列表没有内容可显示时盖在列表上的状态：搜索结果、读取失败、加载中和空状态。
struct LibraryFolderStatus: View {
    let model: LibraryFolderModel
    let showsLoading: Bool
    let onImport: () -> Void

    var body: some View {
        if model.isSearching {
            if let searchError = model.searchError {
                ContentUnavailableView(
                    "Can't Read Library", systemImage: "exclamationmark.triangle", description: Text(searchError))
            } else if model.searchPool != nil, model.searchResults.isEmpty {
                ContentUnavailableView.search(text: model.appliedQuery)
            }
        } else if let loadError = model.loadError {
            ContentUnavailableView(
                "Can't Read Library", systemImage: "exclamationmark.triangle", description: Text(loadError))
        } else if model.listing == nil {
            if showsLoading { ProgressView() }
        } else if model.showsEmptyState {
            // 覆盖层不继承列表的禁用状态。
            LibraryEmptyState(
                folderName: model.isRoot ? nil : DisplayName.truncated(model.directory.lastPathComponent, limit: 32),
                onImport: onImport
            )
            .disabled(model.busy != nil)
        }
    }
}
