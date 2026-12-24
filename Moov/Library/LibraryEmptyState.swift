import SwiftUI

struct LibraryEmptyState: View {
    let folderName: String?
    let onImport: () -> Void

    @Environment(\.isRegularLayout) private var usesGrid
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var visibleHeight = CGFloat.infinity
    @ScaledMetric(relativeTo: .body) private var textScale = 1.0

    var body: some View {
        // 底部搜索框不计入普通视图的安全区，ScrollView 才会为它让位。
        ScrollView {
            VStack(spacing: 20) {
                if !dynamicTypeSize.isAccessibilitySize {
                    if usesGrid {
                        EmptyVideoStack()
                    } else {
                        EmptyVideoRows(count: rowCount)
                    }
                }
                message
            }
            .frame(maxWidth: .infinity)
            .padding()
        }
        .onScrollGeometryChange(for: CGFloat.self) {
            $0.containerSize.height
        } action: {
            visibleHeight = $1
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(usesGrid ? .center : .top, for: .alignment)
    }

    /// Duo 外屏放得下三行，但提示会太靠下，所以只画两行。
    private var rowCount: Int {
        switch visibleHeight / textScale {
        case 600...: 3
        case 370...: 2
        default: 1
        }
    }

    private var message: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                title
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if folderName == nil {
                    Text("You can also add them to On My \(UIDevice.current.model) > Moov in the Files app.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            Button("Import Videos", systemImage: "plus", action: onImport)
                .buttonStyle(.glassProminent)
                .controlSize(.large)
        }
        .padding(.horizontal, 24)
    }

    private var title: Text {
        if let folderName { Text("No videos in “\(folderName)” yet") } else { Text("No videos yet") }
    }
}
