import XCTest

// Dedicated, clean simulator only: this exercise creates and grades real study data.
// The second launch must use the same app container as the first.
#if targetEnvironment(simulator)
@MainActor
final class RemakeJourneyTests: XCTestCase {
    private let app = XCUIApplication()

    private func snap(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
        print("Screen: " + title)
    }

    private func waitUntilEnabled(_ button: XCUIElement) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND enabled == true"), object: button
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed)
        XCTAssertTrue(button.isEnabled)
    }

    func testJourney() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launchEnvironment["AppleLanguages"] = "(ja)"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        func tap(_ text: String) {
            let item = app.buttons.matching(NSPredicate(format:"label CONTAINS %@", text)).firstMatch
            for _ in 0..<8 {
                if item.waitForExistence(timeout: 2) && item.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(item.exists && item.isHittable, text)
            waitUntilEnabled(item)
            item.tap()
        }
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout: 120))
        snap("Home")
        XCTAssertTrue(app.buttons["設定"].exists)
        for title in ["学習", "復習", "検索", "記録"] {
            XCTAssertTrue(app.tabBars.buttons[title].exists)
        }
        app.tabBars.buttons["学習"].tap()
        snap("Courses")
        XCTAssertTrue(app.buttons["course.intro"].waitForExistence(timeout: 15))
        app.buttons["course.intro"].tap()
        XCTAssertTrue(app.buttons["course.words"].waitForExistence(timeout: 20))
        snap("Detail")
        app.buttons["course.words"].tap()
        XCTAssertTrue(app.navigationBars["入門単語"].waitForExistence(timeout: 30))
        snap("Chapters")
        tap("セットを始める")
        XCTAssertTrue(app.buttons["意味を見る"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["覚えている"].exists)
        XCTAssertFalse(app.buttons["覚えている"].isEnabled)
        snap("Study")
        tap("意味を見る")
        waitUntilEnabled(app.buttons["覚えている"])
        let position = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^1 / [0-9]+$")).firstMatch
        XCTAssertTrue(position.waitForExistence(timeout: 10))
        let initial = position.label
        let word = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[가-힣 ]+$")).firstMatch
        XCTAssertTrue(word.exists)
        let headword = word.label
        snap("Meaning")
        app.terminate()
        app.launch()
        let resume = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "学習を続ける")).firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 120))
        waitUntilEnabled(resume)
        resume.tap()
        XCTAssertTrue(app.buttons["まだ覚えていない"].waitForExistence(timeout: 35))
        waitUntilEnabled(app.buttons["まだ覚えていない"])
        XCTAssertTrue(app.staticTexts[initial].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[headword].exists)
        snap("Resume")
        tap("まだ覚えていない")
        XCTAssertTrue(app.buttons["意味を見る"].waitForExistence(timeout: 15))
        let next = "2" + initial.dropFirst()
        XCTAssertTrue(app.staticTexts[next].waitForExistence(timeout: 10))
        snap("NextCard")
    }

    func testNavigation() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout: 120))
        XCTAssertTrue(app.buttons["設定"].waitForExistence(timeout: 30))
        snap("LightHome")
        if #available(iOS 17, *) {
            try app.performAccessibilityAudit(for: [.dynamicType, .textClipped, .sufficientElementDescription])
        }
        let gear = app.buttons["設定"].firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 15))
        gear.tap()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 15))
        snap("Settings")
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.exists)
        back.tap()
        for (title, screenshot) in [("復習", "Review"), ("検索", "Search"), ("記録", "Records"), ("学習", "Courses")] {
            let tab = app.tabBars.buttons[title]
            XCTAssertTrue(tab.waitForExistence(timeout: 10))
            tab.tap()
            snap(screenshot)
        }
        app.tabBars.buttons["ホーム"].tap()
        XCTAssertTrue(app.buttons["設定"].waitForExistence(timeout: 10))
    }
}
#endif
