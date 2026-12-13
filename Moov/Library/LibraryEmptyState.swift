import SwiftUI

struct LibraryEmptyState: View {
    let isRoot: Bool
    let onImport: () -> Void
    let onNewFolder: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 44.0
    @ScaledMetric(relativeTo: .largeTitle) private var artworkSide = 92.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        // 底部搜索框不计入普通视图的安全区，ScrollView 才会为它让位。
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
                if !dynamicTypeSize.isAccessibilitySize {
                    artwork
                }
            }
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
        .frame(maxWidth: 520)
    }

    private var title: Text {
        isRoot ? Text(verbatim: "Moov") : Text("Folder Is Empty")
    }

    private var message: Text {
        isRoot ? Text("Import videos to start watching.") : Text("Videos you import appear here.")
    }

    @ViewBuilder private var artwork: some View {
        if isRoot {
            RoundedRectangle(cornerRadius: artworkSide * 0.225, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color("IconGradientTop"), Color("IconGradientBottom")],
                        startPoint: .top, endPoint: .bottom)
                )
                .overlay {
                    PlayGlyphShape().fill(.white.opacity(0.9))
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
