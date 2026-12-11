import SwiftUI

struct SubtitleStyleSettingsView: View {
    @AppStorage(PlayerSettings.Key.subtitleFontScale) private var fontScale = PlayerSettings.Default.subtitleFontScale
    @AppStorage(PlayerSettings.Key.subtitleOutline) private var outline = PlayerSettings.Default.subtitleOutline
    @AppStorage(PlayerSettings.Key.subtitleUsesSystemStyle) private var usesSystemStyle =
        PlayerSettings.Default.subtitleUsesSystemStyle
    @ScaledMetric(relativeTo: .title3) private var baseSize = 20.0

    var body: some View {
        Form {
            Section("Preview") {
                preview
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.black)
            }
            Section {
                SubtitleStyleControls()
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        "Subtitle style only applies to plain-text subtitles such as SRT and VTT. ASS subtitles use the default style."
                    )
                    if usesSystemStyle {
                        // 系统没有公开跳到「字幕样式」页的链接，只能说明路径。
                        Text("Change the system style in Settings > Accessibility > Subtitles & Captioning > Style.")
                    }
                }
            }
        }
        .navigationTitle("Subtitle Style")
        .navigationBarTitleDisplayMode(.inline)
    }

    // 和 SubtitleOverlay 的文字样式保持一致，预览才可信。
    private var preview: some View {
        SystemCaptionStyleReader { system in
            SubtitleText(
                text: String(localized: "Sample subtitle text"),
                baseSize: baseSize,
                fontScale: fontScale,
                outline: outline,
                system: usesSystemStyle ? system : nil
            )
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [.gray, .white.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
        )
    }
}
