import AetherEngine
import SwiftData
import SwiftUI

@main
struct MoovApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let engine: AetherEngine
    private let store: PlaybackStore
    @State private var showsSplash = true

    init() {
        PlayerSettings.registerDefaults()
        do {
            let engine = try AetherEngine()
            // 播放器没有 AVPlayerViewController，音频会话由引擎激活。
            engine.nativeAudioSessionActivationEnabled = true
            // AVKit 不会为独立的播放图层创建 Now Playing 卡片。引擎在建立播放会话时读取这些开关。
            engine.ownsVideoNowPlayingSession = true
            engine.ownsVideoNowPlayingCommands = true
            engine.ownsSoftwareNowPlaying = true
            engine.backgroundPlaybackEnabled = UserDefaults.standard.bool(forKey: PlayerSettings.Key.backgroundAudio)
            self.engine = engine
        } catch {
            fatalError("AetherEngine init failed: \(error)")
        }
        do {
            store = PlaybackStore(container: try ModelContainer(for: PlaybackRecord.self))
        } catch {
            fatalError("ModelContainer init failed: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                LibraryView(engine: engine, store: store)
                if showsSplash {
                    SplashOverlay { showsSplash = false }
                }
            }
        }
        .commands { PlayerCommands() }
    }
}
