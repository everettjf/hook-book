import XCTest

final class LifecycleTests: XCTestCase {
    func testActionLifecycle() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let share = app.buttons["Share fixture text"]
        let request = app.staticTexts["request"]
        let result = app.staticTexts["result"]
        let dismissalPoint = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))

        XCTAssertTrue(share.waitForExistence(timeout: 10))
        share.tap()
        let action = app.cells.matching(NSPredicate(format: "label == %@", "Book Fixture Action")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 10), app.debugDescription)
        dismissalPoint.tap()
        waitForLabel(result, equals: "Sheet dismissed")
        XCTContext.runActivity(named: "Unselected action: sheet dismissed") { _ in }

        for shouldComplete in [true, false, true] {
            share.tap()
            XCTAssertTrue(action.waitForExistence(timeout: 10), app.debugDescription)
            let nonce = request.label
            XCTAssertTrue(nonce.hasPrefix("book-"))
            action.tap()
            let input = app.staticTexts["extension-input"].firstMatch
            XCTAssertTrue(input.waitForExistence(timeout: 10))
            waitForLabel(input, equals: nonce)
            if shouldComplete {
                app.buttons["Complete fixture action"].tap()
                waitForLabel(result, equals: "Completed \(nonce)")
                XCTContext.runActivity(named: "Completed action: nonce and distinct extension PID verified") { _ in }
            } else {
                app.buttons["Cancel fixture action"].tap()
                XCTAssertTrue(input.waitForNonExistence(timeout: 10))
                XCTAssertTrue(action.waitForExistence(timeout: 10))
                XCTAssertEqual(result.label, "Waiting")
                dismissalPoint.tap()
                waitForLabel(result, equals: "Sheet dismissed")
                XCTContext.runActivity(named: "Cancelled action: returned to activity sheet without completion") { _ in }
            }
        }
    }

    private func waitForLabel(_ item: XCUIElement, equals label: String) {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 10), .completed,
                       "Expected \(label), last label \(item.exists ? item.label : "absent")")
    }
}
