import SwiftUI

struct SubtitleStyleControls: View {
    @AppStorage(PlayerSettings.Key.subtitleFontScale) private var fontScale = PlayerSettings.Default.subtitleFontScale
    @AppStorage(PlayerSettings.Key.subtitleOutline) private var outline = PlayerSettings.Default.subtitleOutline
    @AppStorage(PlayerSettings.Key.subtitleBottomMargin) private var bottomMargin = PlayerSettings.Default
        .subtitleBottomMargin
    @AppStorage(PlayerSettings.Key.subtitleUsesSystemStyle) private var usesSystemStyle =
        PlayerSettings.Default.subtitleUsesSystemStyle

    var body: some View {
        Toggle("Use System Style", isOn: $usesSystemStyle)
        Group {
            LabeledContent("Font Size") {
                Slider(
                    value: $fontScale, in: PlayerSettings.subtitleFontScaleRange,
                    step: PlayerSettings.subtitleFontScaleStep
                )
                .accessibilityLabel("Font Size")
                // VoiceOver 默认按范围读百分比，会把 1.0 倍读成 33%。
                .accessibilityValue(
                    Text(verbatim: fontScale.formatted(.number.precision(.fractionLength(1))) + "×"))
            }
            Toggle("Outline", isOn: $outline)
        }
        .disabled(usesSystemStyle)
        Stepper(value: $bottomMargin, in: 0...120, step: 4) {
            LabeledContent("Bottom Margin") {
                Text(verbatim: "\(Int(bottomMargin)) pt").monospacedDigit()
            }
        }
    }
}
