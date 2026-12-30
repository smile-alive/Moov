import Foundation
import Observation
import SwiftUI

/// 删除视频或文件夹后先从片库隐藏，提示条到时、再删一次、进入播放页、发起其他文件操作或 app 进入后台时才真正删除。
/// 撤销只需取消待删，文件和播放记录都没动过。
@Observable @MainActor final class PendingDeletion {
    struct Batch: Identifiable {
        let id = UUID()
        let items: [URL]
        let message: String
    }

    private(set) var batch: Batch?
    /// 待删项，以及刚删完、片库还没重新加载掉的项。
    private(set) var hidden: Set<URL> = []
    @ObservationIgnored private(set) var deleted: Set<URL> = []
    private(set) var commits = 0
    var errorMessage: String?

    @ObservationIgnored var playing: URL?
    @ObservationIgnored private let store: PlaybackStore
    @ObservationIgnored private let delay: Duration
    @ObservationIgnored private var timer: Task<Void, Never>?
    /// 字幕归属按磁盘现状计算，两次删除不能交错。
    @ObservationIgnored private var committing: Task<Void, Never>?

    init(store: PlaybackStore, delay: Duration = .seconds(5)) {
        self.store = store
        self.delay = delay
    }

    nonisolated static func message(
        for items: [URL], counts: LibraryFiles.Counts, locale: Locale = .current
    ) -> String {
        if counts.folders == 0 {
            return items.count == 1
                ? String(localized: "Deleted “\(VideoFile(url: items[0]).name)”", in: locale)
                : String(localized: "Deleted \(items.count) videos", in: locale)
        }
        return items.count == 1
            ? String(localized: "Deleted “\(items[0].lastPathComponent)” (\(counts.videos) videos)", in: locale)
            : String(localized: "Deleted \(items.count) items (\(counts.videos) videos)", in: locale)
    }

    func schedule(_ items: [URL], message: String) async {
        // 没有待删时不提交。提交会放出刚删完、片库还没重新加载掉的项，它们会闪回来。
        if batch != nil { await commit() }
        batch = Batch(items: items, message: message)
        hidden.formUnion(items)
        // 提示条会自动收起，VoiceOver 不播报就听不到还能撤销。
        AccessibilityNotification.Announcement(message).post()
        timer = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.commit()
        }
    }

    func undo() {
        guard let batch else { return }
        timer?.cancel()
        hidden.subtract(batch.items)
        self.batch = nil
    }

    func commit() async {
        if let committing { await committing.value }
        // 上一批的重新加载早已完成，不再需要隐藏。同名文件可能已经重新导入。
        hidden = Set(batch?.items ?? [])
        deleted = []
        guard let batch else { return }
        timer?.cancel()
        self.batch = nil
        let task = Task { await delete(batch.items) }
        committing = task
        await task.value
        if committing == task { committing = nil }
        commits += 1
    }

    private func delete(_ items: [URL]) async {
        let playing = playing
        do {
            _ = try await OffMain.run {
                try LibraryFiles.ensureNotPlaying(items, playing: playing)
                return try LibraryFiles.delete(items)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        let remaining =
            (try? await OffMain.run {
                items.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
            }) ?? items
        store.removed(items.filter { !remaining.contains($0) })
        hidden.subtract(remaining)
        deleted = Set(items).subtracting(remaining)
    }
}
