import SwiftUI

/// 播放暂停图标，中间的按钮和双击提示共用。图标表示再点一次会做什么，播放中显示暂停。
struct PlayPauseGlyph: View {
    let isPlaying: Bool

    // 动画参数取自 iOS 27 系统播放器的实测值。
    private static let glyphIn = Animation.spring(response: 0.513, dampingFraction: 0.612)
    private static let glyphOut = Animation.spring(response: 0.216, dampingFraction: 1)

    @ScaledMetric(relativeTo: .title) private var scale = 1.0
    @Environment(\.isRegularLayout) private var isRegular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var side: CGFloat { PlayerTransportRow.playContent(regular: isRegular) * scale }

    var body: some View {
        ZStack {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .id(isPlaying)
                .transition(transition)
        }
        .font((isRegular ? Font.largeTitle : .title).weight(.medium))
        .frame(width: side, height: side)
    }

    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale.combined(with: .opacity).animation(Self.glyphIn),
            removal: .scale.combined(with: .opacity).animation(Self.glyphOut))
    }
}

/// 双击播放或暂停时的提示，外观和中间的按钮一样。
struct PlayPauseHUD: View {
    let isPlaying: Bool
    @State private var shown: Bool

    /// 先画切换前的图标，出现后再换成现在的状态，才能看到和按钮一样的切换动画。
    init(isPlaying: Bool, wasPlaying: Bool) {
        self.isPlaying = isPlaying
        _shown = State(initialValue: wasPlaying)
    }

    var body: some View {
        PlayPauseGlyph(isPlaying: shown)
            .padding(PlayerTransportRow.glassPadding)
            .glassEffect(.regular, in: .circle)
            .onChange(of: isPlaying, initial: true) { shown = isPlaying }
            // 切换时已经播报过。
            .accessibilityHidden(true)
    }
}
