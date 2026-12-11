import AetherEngine
import SwiftData
import SwiftUI

@main
struct MoovApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // 整个 App 生命周期只用一个 engine，AetherEngine 本来就设计成跨多次 load 复用。
    private let engine: AetherEngine
    private let store: PlaybackStore
    @State private var showsSplash = true

    init() {
        PlayerSettings.registerDefaults()
        do {
            let engine = try AetherEngine()
            // 没有 AVPlayerViewController 承载 layer，所以由 engine 自己激活 audio session。
            engine.nativeAudioSessionActivationEnabled = true
            // 裸 layer 在 AVKit 里不会有 Now Playing 卡片；这些开关在建立 route 时读取，所以在这里一次设好。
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
    }
}
