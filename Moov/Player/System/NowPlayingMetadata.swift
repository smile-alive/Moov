import AetherEngine
import MediaPlayer

/// 设置锁屏信息；`stop()` 会清掉它，所以每次 load 前都要调用。
enum NowPlayingMetadata {
    // shortcut: 只放标题，引擎在 load 前没有低成本取帧的办法，有海报来源后再升级。
    @MainActor static func stage(for file: VideoFile, on engine: AetherEngine) {
        engine.setNowPlayingInfo([MPMediaItemPropertyTitle: file.name])
    }
}
