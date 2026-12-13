import AetherEngine
import MediaPlayer

/// `stop()` 会清空锁屏信息，每次加载前都要重新设置。
enum NowPlayingMetadata {
    // 加载前取帧开销大，有现成海报时再添加封面。
    @MainActor static func stage(for file: VideoFile, on engine: AetherEngine) {
        engine.setNowPlayingInfo([MPMediaItemPropertyTitle: file.name])
    }
}
