import SwiftUI

struct EmptyVideoStack: View {
    var body: some View {
        ZStack {
            blank.rotationEffect(.degrees(-9)).offset(x: -26, y: 2)
            blank.rotationEffect(.degrees(8)).offset(x: 26, y: 2)
            frame
                .fill(
                    LinearGradient(
                        colors: [Color(.iconGradientTop), Color(.iconGradientBottom)],
                        startPoint: .top, endPoint: .bottom)
                )
                .overlay {
                    PlayGlyphShape()
                        .fill(.white.opacity(0.9))
                        .aspectRatio(1, contentMode: .fit)
                }
                .frame(width: 192, height: 108)
                .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
        }
        .frame(width: 270, height: 150)
        .accessibilityHidden(true)
    }

    private var frame: RoundedRectangle { RoundedRectangle(cornerRadius: 12) }

    private var blank: some View {
        frame
            .fill(Color(.secondarySystemGroupedBackground))
            .strokeBorder(.separator)
            .frame(width: 192, height: 108)
    }
}
