/// 缩略图任务的排队规则：同一时间只跑一个（每个打开的 4K 解码器占 100 MB 以上），
/// 暂停时不发新任务，行滚出屏幕时撤掉还没开始的任务。
struct MediaPreviewQueue {
    private(set) var pending: [LibraryVideo] = []
    private(set) var running: LibraryVideo?
    /// 播放期间暂停。
    var isPaused = false
    /// 设备过热（PRD 2.1）期间暂停。和 `isPaused` 分开记，避免播放结束时的恢复在过热时重启队列，反之亦然。
    var isThermallyThrottled = false
    /// 每个 `cacheKey` 还在等结果的请求方个数。同一视频可能同时出现在「继续观看」和列表里，
    /// 一行滚出屏幕只撤销它自己那一份，另一行的请求还在。
    private var requesters: [String: Int] = [:]

    /// 已在排队或正在生成的不重复加入，只多记一个请求方。
    mutating func request(_ video: LibraryVideo) {
        // 同一个文件换了 key（还在拷贝）时，行按 URL 认、没有消失，旧 key 不会被撤销。旧请求在这里作废，
        // 排着的移出队列，正在生成的跑完后不放回。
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

    /// 撤销一个请求方；最后一个也撤销时才移出队列。正在生成的跑完，结果照样缓存。
    /// 没有对应请求（结果已在内存里时请求方不进队列）时什么都不做。
    mutating func cancel(_ video: LibraryVideo) {
        guard let count = requesters[video.cacheKey] else { return }
        if count > 1 {
            requesters[video.cacheKey] = count - 1
            return
        }
        requesters[video.cacheKey] = nil
        pending.removeAll { $0.cacheKey == video.cacheKey }
    }

    /// 可以开始下一个任务时，取出并标记为正在生成。
    mutating func next() -> LibraryVideo? {
        guard running == nil, !isPaused, !isThermallyThrottled, !pending.isEmpty else { return nil }
        running = pending.removeFirst()
        return running
    }

    /// `requeue` 用于被暂停打断的任务，还有请求方时放回队首，恢复后先做它。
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
