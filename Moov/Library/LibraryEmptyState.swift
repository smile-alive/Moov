import SwiftUI

/// 空片库、空文件夹的引导页，照系统文稿类 App（如「预览」）启动页的排法：
/// 左对齐的大标题和一句说明，右侧放图标，下面是整行宽的玻璃胶囊按钮。
struct LibraryEmptyState: View {
    let isRoot: Bool
    let onImport: () -> Void
    let onNewFolder: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 44.0
    @ScaledMetric(relativeTo: .largeTitle) private var artworkSide = 92.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        // 放进滚动视图，因为底部搜索框不算进普通视图的安全区，只有滚动视图会给它让出位置。
        // 放得下时垂直居中，放不下（辅助功能字号）时可以滚动。
        ScrollView { content.frame(maxWidth: .infinity) }
            .defaultScrollAnchor(.center, for: .alignment)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    title
                        .font(.system(size: titleSize, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    message
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                // 辅助功能字号下让出整行宽度给文字。
                if !dynamicTypeSize.isAccessibilitySize {
                    artwork
                }
            }
            // 横屏高度不够，两个按钮并排，整页不用滚动就能看全。
            let buttons =
                verticalSizeClass == .compact && !dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
            buttons {
                actionButton("Import Videos", action: onImport)
                actionButton("New Folder", action: onNewFolder)
            }
            if isRoot {
                Text("Add videos to On My iPhone > Moov in the Files app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 20)
        // 横屏和大屏上不让按钮拉得过宽。
        .frame(maxWidth: 520)
    }

    private var title: Text {
        isRoot ? Text(verbatim: "Moov") : Text("Folder Is Empty")
    }

    private var message: Text {
        isRoot ? Text("Import videos to start watching.") : Text("Videos you import appear here.")
    }

    /// 空片库放 App 图标（照 `AppIcon.icon` 的浅色外观画：蓝色渐变底、白色播放三角），空文件夹放文件夹符号。
    @ViewBuilder private var artwork: some View {
        if isRoot {
            RoundedRectangle(cornerRadius: artworkSide * 0.225, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.49, green: 0.72, blue: 1), Color(red: 0.29, green: 0.53, blue: 0.91)],
                        startPoint: .top, endPoint: .bottom)
                )
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.system(size: artworkSide * 0.42))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .frame(width: artworkSide, height: artworkSide)
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "folder.fill")
                .font(.system(size: artworkSide * 0.8))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
        }
    }

    private func actionButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.extraLarge)
    }
}
