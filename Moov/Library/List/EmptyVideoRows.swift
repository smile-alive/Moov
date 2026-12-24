import SwiftUI

struct EmptyVideoRows: View {
    /// 系统的占位样式量中文字宽不准，所以用拉丁字符。
    private static let samples = [
        (title: "Weekend by the sea", detail: "10:00 · MP4 · 1080p"),
        (title: "Birthday party", detail: "3:25 · MOV · 4K"),
        (title: "Mountain trip day 2", detail: "42:10 · MKV"),
    ]

    let count: Int

    @ScaledMetric(relativeTo: .body) private var thumbnailWidth = 112.0

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                HStack {
                    VideoThumbnail(preview: nil)
                        .rowSized(width: thumbnailWidth)
                        .overlay {
                            if index == 0 {
                                PlayGlyphShape()
                                    .fill(.tint)
                                    .aspectRatio(1, contentMode: .fit)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Self.samples[index].title)
                        Text(verbatim: Self.samples[index].detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .redacted(reason: .placeholder)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 15)
                .background {
                    if index == 0 {
                        RoundedRectangle(cornerRadius: 26)
                            .strokeBorder(.separator, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .opacity([1, 0.6, 0.3][index])
            }
        }
        .accessibilityHidden(true)
    }
}
