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
        tap("学習情報")
        XCTAssertTrue(app.buttons["章一覧に戻る"].waitForExistence(timeout:10))
        snap("CourseInformation")
        tap("章一覧に戻る")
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
        let writing = app.buttons["書いて覚える"]
        XCTAssertTrue(writing.waitForExistence(timeout: 10))
        waitUntilEnabled(writing)
        writing.tap()
        let pad = app.descendants(matching: .any)["writing.pad"].firstMatch
        XCTAssertTrue(pad.waitForExistence(timeout: 10))
        let undo = app.buttons["一画消す"]
        XCTAssertFalse(undo.isEnabled)
        pad.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
            .press(forDuration: 0.15, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)))
        waitUntilEnabled(undo)
        snap("Freehand")
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        app.buttons["確認"].tap()
        XCTAssertTrue(app.staticTexts[headword].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[initial].exists)
        XCTAssertTrue(app.buttons["覚えている"].isEnabled)
        XCTAssertFalse(app.buttons["意味を見る"].exists)
        let definition = app.staticTexts["card.firstMeaning"]
        XCTAssertTrue(definition.waitForExistence(timeout:10))
        XCTAssertFalse(definition.label.isEmpty)
        XCTAssertTrue(definition.isHittable)
        XCTAssertLessThanOrEqual(definition.frame.maxY,app.buttons["覚えている"].frame.minY)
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

#if compiler(>=6.4)
    @available(iOS 27.0, *)
    func testVoiceOverHomeTraversal() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        XCTAssertTrue(app.buttons["設定"].waitForExistence(timeout: 60))
        let voice = XCUIDevice.shared.voiceOverService
        let originallyEnabled = voice.isEnabled
        if !originallyEnabled { try voice.enable() }
        defer {
            if !originallyEnabled {
                XCTAssertNoThrow(try voice.disable())
            }
        }
        XCTAssertTrue(voice.isEnabled)
        var speech = [String]()
        let targets = ["設定", "今日の復習", "連続学習", "学習", "検索", "記録"]
        for _ in 0..<40 {
            let output = try voice.moveForward()
            speech.append(output.utterance)
            if targets.allSatisfy({ speech.joined(separator: "\n").contains($0) }) { break }
        }
        let transcript = XCTAttachment(string: speech.joined(separator: "\n"))
        transcript.name = "VoiceOver Home"
        transcript.lifetime = .keepAlways
        add(transcript)
        for target in targets {
            XCTAssertTrue(speech.contains { $0.contains(target) }, target)
        }
        let previous = try voice.moveBackward()
        XCTAssertFalse(previous.utterance.isEmpty)
        snap("VoiceOver focus")
    }
#endif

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
