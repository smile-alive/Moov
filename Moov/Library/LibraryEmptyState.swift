import SwiftUI

struct LibraryEmptyState: View {
    let folderName: String?
    let movesIn: Bool
    let onImport: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isRegularLayout) private var usesGrid
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isSearching) private var isSearching
    /// 量出来之前先取一个比所有屏幕都高的值。
    @State private var windowHeight: CGFloat = 2000
    @State private var isShown = false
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
            .opacity(isInPlace || !reduceMotion ? 1 : 0)
            .offset(y: isInPlace || reduceMotion ? 0 : windowHeight)
        }
        .task { withAnimation(.libraryChange) { isShown = true } }
        // 加上安全区才不受撤销提示条影响，否则提示条收起时会多出一行，把按钮往下推。
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom
        } action: {
            windowHeight = $0
        }
        .scrollBounceBehavior(.basedOnSize)
        // 可用高度不含顶部标题，正中间看起来会偏下。
        .defaultScrollAnchor(usesGrid ? UnitPoint(x: 0.5, y: 0.3) : .top, for: .alignment)
        // 内容不跟着撤销提示条的出现和收起上下跳。
        .ignoresSafeArea(.container, edges: usesGrid ? .bottom : [])
    }

    private var isInPlace: Bool { isShown || !movesIn }

    private var rowCount: Int {
        !isSearching && windowHeight / textScale >= 500 ? 2 : 1
    }

    private var message: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                title
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if folderName == nil {
                    Text("You can also add them in the Files app.")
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
