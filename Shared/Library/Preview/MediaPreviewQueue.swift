/// 单个 4K 解码器可占用 100 MB 以上，取帧任务串行执行。
struct MediaPreviewQueue {
    private(set) var pending: [LibraryVideo] = []
    private(set) var running: LibraryVideo?
    var isPaused = false
    /// 过热和播放分别暂停队列，解除其中一种限制不能覆盖另一种。
    var isThermallyThrottled = false
    /// 同一视频可同时出现在列表和继续观看中。最后一行离开屏幕后才取消请求。
    private var requesters: [String: Int] = [:]

    mutating func request(_ video: LibraryVideo) {
        // 拷贝时缓存键会变，但行的 URL 不变，`onDisappear` 无法撤销旧请求。
        for stale in pending + [running].compactMap({ $0 })
        where stale.id == video.id && stale.cacheKey != video.cacheKey {
            requesters[stale.cacheKey] = nil
        }
        pending.removeAll { $0.id == video.id && $0.cacheKey != video.cacheKey }
        requesters[video.cacheKey, default: 0] += 1
        guard running?.cacheKey != video.cacheKey, !pending.contains(where: { $0.cacheKey == video.cacheKey }) else {
            return
        }
        pending.append(video)
    }

    mutating func cancel(_ video: LibraryVideo) {
        guard let count = requesters[video.cacheKey] else { return }
        if count > 1 {
            requesters[video.cacheKey] = count - 1
            return
        }
        requesters[video.cacheKey] = nil
        pending.removeAll { $0.cacheKey == video.cacheKey }
    }

    mutating func next() -> LibraryVideo? {
        guard running == nil, !isPaused, !isThermallyThrottled, !pending.isEmpty else { return nil }
        running = pending.removeFirst()
        return running
    }

    mutating func finished(requeue: Bool) {
        if let running {
            if requeue, requesters[running.cacheKey] != nil {
                pending.insert(running, at: 0)
            } else {
                requesters[running.cacheKey] = nil
            }
        }
        running = nil
    }
}
