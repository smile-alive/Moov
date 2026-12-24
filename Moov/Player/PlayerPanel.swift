import SwiftUI

/// 字幕或音轨面板。宽高都是 regular 时从按钮弹出 popover，不挡画面；其余尺寸以 sheet 弹出。
struct PlayerPanel: View {
    let model: PlayerModel
    let panel: PlayerModel.Panel
    /// sheet 有系统压暗衬底，透明玻璃上的文字仍清楚；popover 没有，压在亮色画面上会看不清，改用不透明度更高的材质。
    var isPopover = false

    var body: some View {
        Group {
            switch panel {
            case .subtitles: SubtitlePanel(model: model)
            case .audio: AudioTrackPanel(model: model)
            }
        }
        .preferredColorScheme(.dark)
        // popover 按理想尺寸摆放；sheet 给出确定尺寸，不受这两个值影响。
        .frame(idealWidth: 400, idealHeight: 560)
        .presentationDetents([.medium, .large])
        .scrollContentBackground(.hidden)
        .presentationBackground {
            if isPopover {
                Rectangle().fill(.regularMaterial)
            } else {
                Color.clear.glassEffect(.regular, in: ConcentricRectangle())
            }
        }
        .presentationCompactAdaptation(horizontal: .sheet, vertical: .sheet)
    }
}
