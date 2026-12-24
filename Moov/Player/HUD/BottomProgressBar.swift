import SwiftUI

/// 控制栏隐藏时拖动进度，在屏幕底部显示的细进度条。
struct BottomProgressBar: View {
    let currentTime: Double
    let duration: Double

    var body: some View {
        ProgressView(
            value: min(max(currentTime, 0), max(duration, 1)),
            total: max(duration, 1)
        )
        .tint(.white)
        .padding(.horizontal)
        .containerCornerOffset(.horizontal, sizeToFit: true)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
