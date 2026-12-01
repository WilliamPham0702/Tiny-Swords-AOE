import XCTest

/// Chạm khắp màn hình và bấm từng nút trên iPad/iPhone giả lập để bắt lỗi văng app.
final class TapAroundTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testTapEverywhere() throws {
        let app = XCUIApplication()
        app.launch()
        sleep(6)
        func alive(_ what: String) {
            if app.state != .runningForeground {
                XCTFail("App văng sau khi: \(what)")
            }
        }
        // 1) Chạm lưới điểm khắp màn hình.
        let win = app.windows.firstMatch
        for y in stride(from: 0.04, through: 0.97, by: 0.15) {
            for x in stride(from: 0.05, through: 0.96, by: 0.15) {
                win.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
                usleep(250_000)
                alive("chạm (\(x), \(y))")
                print("TAP ok \(x) \(y)")
            }
        }
        // 2) Bấm từng nút đang hiện, vài vòng (bảng mở ra thì có nút mới).
        for round in 0..<2 {
            let buttons = app.buttons.allElementsBoundByIndex
            print("ROUND \(round): \(buttons.count) nút")
            for (i, b) in buttons.enumerated() where b.exists && b.isHittable {
                let name = b.label
                b.tap()
                usleep(300_000)
                alive("bấm nút #\(i) '\(name)' vòng \(round)")
                print("BTN ok \(round) #\(i) \(name)")
            }
        }
        // 3) Kéo, phóng to/thu nhỏ.
        win.swipeLeft(); win.swipeUp(); win.pinch(withScale: 0.5, velocity: -1); sleep(1)
        alive("kéo/thu nhỏ")
        win.pinch(withScale: 2, velocity: 1); sleep(1)
        alive("phóng to")
    }
}
