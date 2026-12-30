import XCTest

/// 拍 README 用的截图，由 `capture.sh` 装好示例视频后运行。按钮用 SF Symbols 图标名查找，不受界面语言影响。
final class ScreenshotTests: XCTestCase {
    private struct Language {
        let suffix: String
        let code: String
        let locale: String
    }

    private static let chinese = Language(suffix: "zh", code: "zh-Hans", locale: "zh_CN")
    private static let english = Language(suffix: "en", code: "en", locale: "en_US")

    @MainActor private var app: XCUIApplication { XCUIApplication() }

    @MainActor
    func testCapture() throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }

        // 在中文界面里先看一段，让首页出现「继续观看」，播放页停在有字幕的位置。
        launch(in: Self.chinese)
        row("Nature").tap()
        watch("Coastline", to: 0.25)
        launch(in: Self.chinese)
        watch("Ocean Drive", to: 0.07)

        for language in [Self.chinese, Self.english] {
            for (appearance, name) in [(XCUIDevice.Appearance.light, "library"), (.dark, "library-dark")] {
                device.appearance = appearance
                launch(in: language)
                XCTAssertTrue(row("Desert Highway").waitForExistence(timeout: 10))
                // 封面异步生成，没有可等待的界面元素。
                sleep(3)
                try save("\(name)-\(language.suffix)")
            }
        }

        for language in [Self.chinese, Self.english] {
            launch(in: language)
            row("Nature").tap()
            row("Coastline").tap()
            device.orientation = .landscapeLeft
            showControls()
            tapCenter(of: app.buttons["arrow.up.left.and.arrow.down.right"])
            XCTAssertTrue(app.buttons["arrow.down.right.and.arrow.up.left"].waitForExistence(timeout: 5))
            try save("player-\(language.suffix)")
            device.orientation = .portrait
        }
    }

    @MainActor
    private func launch(in language: Language) {
        // 从桌面启动，状态栏才不会出现返回上一个 App 的标记。
        XCUIDevice.shared.press(.home)
        let app = XCUIApplication()
        // App 默认优先选中文字幕，和界面语言无关。
        app.launchArguments = [
            "-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale,
            "-player.preferredSubtitleLanguages", "(\(language.suffix))",
        ]
        app.launch()
    }

    @MainActor
    private func row(_ title: String) -> XCUIElement {
        // 看过的视频还会出现在「继续观看」里，列表中的那一行排在后面。
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), title)
        return rows.element(boundBy: rows.count - 1)
    }

    /// 播放页的按钮会被 XCUITest 误判为遮挡，`tap()` 点不到，只能按坐标点。
    @MainActor
    private func tapCenter(of element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// 刚打开视频时控件是隐藏的，点一下画面唤出，3 秒后自动隐藏。隐藏的控件仍能查到，不能用是否存在来判断。
    @MainActor
    private func showControls() {
        XCTAssertTrue(app.buttons["xmark"].waitForExistence(timeout: 10))
        // 等画面出来，加载期间点按不会唤出控件。
        sleep(2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.25)).tap()
        // 控件要等双击判定结束才出现，马上点按钮不会生效。
        sleep(1)
    }

    /// 打开视频，拖到指定进度后关闭。进度条按手指移动的距离调整，不看按下的位置。
    @MainActor
    private func watch(_ title: String, to fraction: Double) {
        row(title).tap()
        showControls()
        let scrubber = app.descendants(matching: .any)["播放进度"].firstMatch
        let start = scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        let end = scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.1 + fraction, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        tapCenter(of: app.buttons["xmark"])
        XCTAssertTrue(app.buttons["xmark"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func save(_ name: String) throws {
        let directory = try XCTUnwrap(ProcessInfo.processInfo.environment["MOOV_SCREENSHOT_DIR"])
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(filePath: directory).appending(path: "\(name).png"))
    }
}
