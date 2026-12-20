import XCTest

final class StudioUITests: XCTestCase {
    @MainActor
    func testStudioAndPedal() {
        let app = XCUIApplication()
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        let pedal = app.buttons["studio.pedal"]
        XCTAssertTrue(pedal.waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["pedal.record"].isHittable)
        snapshot("Studio")
        pedal.tap()
        let close = app.buttons["pedal.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        snapshot("Pedal")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pedal.record"].isHittable)
        snapshot("Landscape")
        close.tap()
        XCTAssertTrue(pedal.waitForExistence(timeout: 5))
    }

    @MainActor private func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
