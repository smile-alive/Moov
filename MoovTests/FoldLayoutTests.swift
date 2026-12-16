import SwiftUI
import Testing

@testable import Moov

struct FoldLayoutTests {
    private let tall = CGSize(width: 669, height: 951)
    private let wide = CGSize(width: 951, height: 669)

    @Test func noFoldKeepsFullScreen() {
        #expect(FoldLayout.make(container: tall, folds: []) == nil)
    }

    @Test func foldOutsideContainerIsIgnored() {
        let fold = CGRect(x: 0, y: 1200, width: 669, height: 40)
        #expect(FoldLayout.make(container: tall, folds: [fold]) == nil)
    }

    @Test func horizontalFoldPutsVideoAboveControls() throws {
        let fold = CGRect(x: 0, y: 455, width: 669, height: 40)
        let layout = try #require(FoldLayout.make(container: tall, folds: [fold]))
        #expect(layout.isTabletop)
        #expect(layout.video == EdgeInsets(top: 0, leading: 0, bottom: 951 - 455, trailing: 0))
        #expect(layout.controls == EdgeInsets(top: 495, leading: 0, bottom: 0, trailing: 0))
        #expect(layout.hud == layout.video)
    }

    @Test func verticalFoldMovesControlsToTrailingHalf() throws {
        let fold = CGRect(x: 455, y: 0, width: 40, height: 669)
        let layout = try #require(FoldLayout.make(container: wide, folds: [fold]))
        #expect(!layout.isTabletop)
        #expect(layout.video == EdgeInsets())
        #expect(layout.controls == EdgeInsets(top: 0, leading: 495, bottom: 0, trailing: 0))
        #expect(layout.hud == layout.controls)
    }
}
