import SwiftUI

struct PlayerPanel: View {
    let model: PlayerModel
    let panel: PlayerModel.Panel
    /// popover 没有 sheet 的压暗衬底，用玻璃背景时，亮色画面上的文字看不清，所以换成更不透明的材质。
    var isPopover = false

    var body: some View {
        Group {
            switch panel {
            case .subtitles: SubtitlePanel(model: model)
            case .audio: AudioTrackPanel(model: model)
            }
        }
        // popover 会继承底栏按钮行的字体，面板正文要用系统默认字号。
        .environment(\.font, nil)
        .preferredColorScheme(.dark)
        // iPhone Duo 外屏上状态栏由面板决定显隐，不隐藏会和播放页自己的时间同时出现。
        .statusBarHidden(!PlayerTopBar.keepsStatusBar)
        // 只影响 popover，sheet 的尺寸由系统决定。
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
