import XCTest
import UIKit
import SQLite3

/// Uses the real app, bundled Production database and persistent app container.
/// Use a dedicated Simulator, or the opt-in Release UI-only device scheme.
/// Never erases/replaces a user's database or clears their purchase cache.
@MainActor
final class StudyJourneyTests: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() async throws {
        await MainActor.run {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        }
    }
    private func captureLesson(_ title: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "Lesson02-" + title
        image.lifetime = .keepAlways
        add(image)
    }

    override func tearDown() async throws {
        await MainActor.run {
        let screenshot = XCTAttachment(screenshot:app.screenshot())
        screenshot.name = name; screenshot.lifetime = .keepAlways; add(screenshot)
        let tree = XCTAttachment(string:app.debugDescription)
        tree.name = name+" accessibility tree"; tree.lifetime = .keepAlways; add(tree)
        app.terminate()
        }
    }
    private func tap(_ title: String, contains: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format:contains ? "label CONTAINS %@" : "label == %@",title)
        let target = app.buttons.matching(predicate).firstMatch
        XCTAssertTrue(reveal(target),"Button unavailable: "+title+"\n"+app.debugDescription,file:file,line:line)
        if target.exists && target.isHittable {
            let enabled = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:target)
            XCTAssertEqual(XCTWaiter.wait(for:[enabled],timeout:10),.completed,"Button must finish its transaction before accepting another action",file:file,line:line)
            // A keyboard can leave SwiftUI's activation point at its previous
            // location. Use the verified current frame in that case; ordinary
            // navigation keeps XCTest's standard hit-point handling.
            if app.keyboards.firstMatch.exists {
                target.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
            } else { target.tap() }
        }
    }
    private func reveal(_ target: XCUIElement) -> Bool {
        for _ in 0..<40 {
            if fullyVisible(target) { return true }
            scrollToward(target)
        }
        return fullyVisible(target)
    }
    private func viewportTop(for target: XCUIElement) -> CGFloat {
        let navigation = app.navigationBars.firstMatch
        if navigation.exists { return navigation.frame.maxY }
        let settings = app.buttons["設定"].firstMatch
        guard settings.exists && settings.isHittable else { return app.frame.minY }
        // The gear is inside the pinned header. Only rows below it can be
        // obscured by that header when the home view scrolls.
        return target.exists && target.frame == settings.frame ? settings.frame.minY : settings.frame.maxY
    }
    private func fullyVisible(_ target: XCUIElement) -> Bool {
        guard target.exists, target.isHittable else { return false }
        let frame = target.frame
        let top = viewportTop(for: target)
        var bottom = app.frame.maxY
        let sameLabel = NSPredicate(format:"label == %@",target.label)
        let inScroll = app.scrollViews.buttons.matching(sameLabel).firstMatch.exists
        let inList = app.collectionViews.buttons.matching(sameLabel).firstMatch.exists
        let tabs = app.tabBars.firstMatch
        // A covered root tab bar can remain in the AX tree of a full-screen
        // session. It is not the viewport boundary of that session's buttons.
        if inList && !inScroll && tabs.exists && tabs.isHittable && !tabs.frame.isEmpty { bottom = min(bottom,tabs.frame.minY) }
        if inScroll {
            for title in ["次へ","答える","意味を見る","覚える","覚えてる"] {
                let sticky = app.buttons[title]
                if sticky.exists && sticky.isHittable && !app.scrollViews.buttons[title].exists {
                    bottom = min(bottom,sticky.frame.minY-8)
                }
            }
        }
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists { bottom = min(bottom,keyboard.frame.minY) }
        return frame.minY >= top && frame.maxY <= bottom
    }
    private func scrollToward(_ target: XCUIElement, alignEnd: Bool = false) {
        // A full-screen swipe can jump past a short row at accessibility sizes.
        // Use a bounded drag and reverse direction if its frame is above us.
        let above = target.exists && (alignEnd ? target.frame.maxY < viewportTop(for: target)+44 : target.frame.midY < app.frame.midY)
        let start = app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:above ? 0.4 : 0.7))
        let end = app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:above ? 0.7 : 0.4))
        start.press(forDuration:0.05,thenDragTo:end)
    }
    private func waitForDismissal(_ element: XCUIElement) {
        let absent = XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:element)
        XCTAssertEqual(XCTWaiter.wait(for:[absent],timeout:15),.completed)
    }
    private func openSettings() {
        let home = app.tabBars.buttons["ホーム"]
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        home.tap()
        tap("設定")
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 10))
    }
    private func level(_ title: String) {
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        app.tabBars.buttons["学習"].tap()
        XCTAssertTrue(app.navigationBars["学習コース"].waitForExistence(timeout:10))
        let row = app.collectionViews.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", title)
        ).firstMatch
        for _ in 0..<40 { if row.exists && row.isHittable { break }; scrollToward(row) }
        XCTAssertTrue(row.waitForExistence(timeout:10)); row.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout:10))
    }
    private func rows(_ sql: String) throws -> [[String:String]] {
        let url = try XCTUnwrap(Bundle(for:Self.self).url(forResource:"content",withExtension:"sqlite"))
        var db: OpaquePointer?, statement: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil),SQLITE_OK)
        defer { sqlite3_finalize(statement); sqlite3_close(db) }
        XCTAssertEqual(sqlite3_prepare_v2(db,sql,-1,&statement,nil),SQLITE_OK)
        var result: [[String:String]] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            var row: [String:String] = [:]
            for column in 0..<sqlite3_column_count(statement) {
                if let value = sqlite3_column_text(statement,column) {
                    row[String(cString:sqlite3_column_name(statement,column))] = String(cString:value)
                }
            }
            result.append(row)
        }
        return result
    }
    private var searchInput: XCUIElement { app.textFields["dictionary-search"] }
    private var input: XCUIElement {
        app.textFields.matching(NSPredicate(format:"label IN %@",["韓国語の答え","聞こえた韓国語を入力"])).firstMatch
    }
    private func replaceInput(_ value: String) {
        let field = input
        XCTAssertTrue(field.waitForExistence(timeout:10)); XCTAssertTrue(field.isEnabled); field.tap()
        let previous = field.value as? String ?? ""
        if !previous.isEmpty && previous != field.placeholderValue {
            // Tapping a restored field can put the caret at the beginning.
            // Select the actual text; backspace-counting from an unknown caret
            // position could append a second answer and test the wrong input.
            field.press(forDuration:1.2)
            let selectAll = app.descendants(matching:.any).matching(NSPredicate(
                format:"label IN %@ AND (elementType == %d OR elementType == %d)",
                ["すべてを選択","Select All","모두 선택"],XCUIElement.ElementType.menuItem.rawValue,XCUIElement.ElementType.button.rawValue)).firstMatch
            func revealSelectAll() -> Bool {
                for _ in 0..<5 {
                    if selectAll.waitForExistence(timeout:1) { return true }
                    // At accessibility sizes UIKit puts Select All on the next page.
                    let next = app.buttons.matching(NSPredicate(format:"label IN %@",["次のページ","進む","Next Page","Next","다음 페이지","다음"])).firstMatch
                    if next.exists { next.tap() } else { break }
                }
                return selectAll.exists
            }
            if !revealSelectAll() {
                // A short restored answer can occupy only the leading edge of
                // a wide field. Holding its empty center may show no edit menu.
                // Retry on the actual text instead of assuming a caret position.
                let text = field.coordinate(withNormalizedOffset:CGVector(dx:0.03,dy:0.5))
                text.tap(); text.press(forDuration:1.2)
                XCTAssertTrue(revealSelectAll(),"The actual restored text must expose Select All\n"+app.debugDescription)
            }
            XCTAssertTrue(selectAll.exists,"Restored text must be selected before replacement\n"+app.debugDescription)
            selectAll.tap()
            field.typeText(XCUIKeyboardKey.delete.rawValue)
            let cleared = field.value as? String ?? ""
            XCTAssertTrue(cleared.isEmpty || cleared == field.placeholderValue,"Select All must clear the entire previous answer")
        }
        field.typeText(value)
        XCTAssertEqual(field.value as? String,value,"The UI must receive exactly the intended test answer")
    }
    private func closeAnswerKeyboard() {
        guard app.keyboards.firstMatch.exists else { return }
        let close = app.toolbars.buttons["閉じる"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout:10),"The input keyboard must provide its visible close action")
        close.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
        let hidden = XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for:[hidden],timeout:10),.completed)
    }
    private func answerText(_ row: [String:String]) throws -> String {
        let data = Data(try XCTUnwrap(row["answer_json"]).utf8)
        let answer = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        return try XCTUnwrap((answer["accepted"] as? [String])?.first)
    }
    private func completeLesson(level name: String,title: String,id: String) throws {
        level(name); tap(title,contains:true)
        if app.buttons["もう一度"].waitForExistence(timeout:1) { tap("もう一度") }
        let steps = try rows("SELECT i.id,i.kind FROM lesson_items li JOIN content_items i ON i.id=li.content_id WHERE li.lesson_id='\(id)' AND i.is_active=1 ORDER BY li.ordinal")
        XCTAssertFalse(steps.isEmpty)
        for (index,step) in steps.enumerated() {
            XCTAssertTrue(app.staticTexts["\(index+1) / \(steps.count)"].waitForExistence(timeout:10))
            if index == 0 { captureLesson("Alphabet-" + title) }
            if step["kind"] == "question" {
                let question = try XCTUnwrap(step["id"])
                let correct = try XCTUnwrap(rows("SELECT c.text FROM question_choices c JOIN questions q ON q.id=c.question_id WHERE q.id='\(question)' AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]')").first?["text"])
                if step == steps.first(where: { $0["kind"] == "question" }) { captureLesson("HangulQuiz-" + title) }
                tap(correct); tap("答える")
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","正解")).firstMatch.waitForExistence(timeout:10))
            }
            if step["kind"] == "question", step == steps.first(where: { $0["kind"] == "question" }) {
                captureLesson("HangulResult-" + title)
            }
            tap(index+1 == steps.count ? "レッスンを完了する" : "次へ")
        }
        XCTAssertTrue(app.staticTexts["完了"].waitForExistence(timeout:10))
        captureLesson("HangulDone-" + title)
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        level(name)
        let completed = app.buttons.matching(NSPredicate(format:"label CONTAINS %@ AND label CONTAINS %@",title,"完了")).firstMatch
        for _ in 0..<12 { if completed.exists { break }; app.swipeUp() }
        XCTAssertTrue(completed.exists,"Completed lesson must persist after cold launch")
    }
    func test01OnboardingHangulAndColdResume() throws {
        if app.buttons["学習の開始位置を選ぶ"].exists { tap("学習の開始位置を選ぶ") }
        else { tap("開始位置・レベル診断") }
        tap("韓国語は初めて"); tap("この位置を保存")
        XCTAssertTrue(app.buttons["保存しました"].waitForExistence(timeout:10))
        tap("ここから始める：ハングル")
        tap("第2章、基本母音①")
        XCTAssertTrue(app.staticTexts["母音"].waitForExistence(timeout:10))
        tap("次へ")
        let before = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@"," / ")).allElementsBoundByIndex.map(\.label)
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        tap("文字・発音の続き", contains:true)
        XCTAssertTrue(app.staticTexts["母音"].waitForExistence(timeout:10))
        let after = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@"," / ")).allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(before,after)
        XCTAssertFalse(app.buttons["意味を見る"].exists)
    }
    func test02SearchDictionaryFavoriteAndSettingsPersist() throws {
        app.tabBars.buttons["検索"].tap()
        let search = searchInput
        XCTAssertTrue(search.waitForExistence(timeout:10)); search.tap(); search.typeText("시작되다\n")
        tap("시작되다",contains:true)
        captureLesson("VocabularyDetail")
        tap("主な活用")
        XCTAssertTrue(app.staticTexts["시작돼요"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["시작됐어요"].exists)
        if app.buttons["保存する"].exists { tap("保存する") }
        XCTAssertTrue(app.buttons["保存を解除"].waitForExistence(timeout:10))
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["検索"].waitForExistence(timeout:30))
        app.tabBars.buttons["検索"].tap(); tap("保存した項目・苦手な項目")
        tap("시작되다",contains:true)
        XCTAssertTrue(app.buttons["保存を解除"].waitForExistence(timeout:10),"The saved entry must reopen with its persisted favorite state")
        openSettings()
        tap("新しく始める復習の量",contains:true)
        tap("多め · 20語")
        app.terminate(); app.launch()

        openSettings()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"label CONTAINS %@","20語")).firstMatch.waitForExistence(timeout:10))
        let settings = XCTAttachment(screenshot:app.screenshot())
        settings.name = "Persisted review amount and readable settings"; settings.lifetime = .keepAlways; add(settings)
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["検索"].waitForExistence(timeout:30)); app.tabBars.buttons["検索"].tap()
        let colorSearch = searchInput
        XCTAssertTrue(colorSearch.waitForExistence(timeout:10)); colorSearch.tap(); colorSearch.typeText("파랗다\n")
        tap("파랗다",contains:true); tap("主な活用")
        XCTAssertTrue(app.staticTexts["파래요"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["파랬어요"].exists)
    }
    func test03JamoBatchimPronunciationAndLessonCompletionPersist() throws {
        try completeLesson(level:"ハングル",title:"基本子音①",id:"9d7df0d8-14fc-4b17-8e01-d7ff6b6c89ca")
        try completeLesson(level:"入門",title:"パッチムの位置",id:"c4466eef-a47a-495b-821c-87313ada66e0")
        try completeLesson(level:"入門",title:"鼻へつながる・鼻音化",id:"a24aaa34-4cef-4ad2-a928-d5b554a2e35c")
    }
    func test04VocabularyRoundCompletionAndMidSessionResume() throws {
        func revealAndGrade(_ choice: String) {
            tap("意味を見る")
            // The grade controls also exist before reveal. Wait for the
            // persisted reveal and the replacement of the bottom action row.
            let ready = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND enabled == true"),
                object: app.buttons[choice]
            )
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
            XCTAssertFalse(app.buttons["意味を見る"].exists)
            tap(choice)
        }
        level("入門"); tap("単語 · 小さなセットで回読"); tap("次のセットを始める")
        XCTAssertTrue(app.buttons["意味を見る"].waitForExistence(timeout:10))
        XCTAssertGreaterThan(app.staticTexts.matching(NSPredicate(format:"label MATCHES %@",".*[가-힣].*")).count,0)
        for index in 0..<20 {
            XCTAssertTrue(app.staticTexts["\(index+1) / 20"].waitForExistence(timeout:10))
            revealAndGrade(index == 0 ? "まだ覚えていない" : "覚えている")
            if index == 3 {
                app.terminate(); app.launch()
                XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
                tap("単語の続き", contains:true)
                XCTAssertTrue(app.staticTexts["5 / 20"].waitForExistence(timeout:10))
                XCTAssertTrue(app.buttons["意味を見る"].exists)
                XCTAssertTrue(app.buttons["学習を閉じる。保存した位置から再開できます"].exists)
                XCTAssertFalse(app.navigationBars.buttons["閉じる"].exists,"A resumed card must not gain a second close bar above its own header")
            }
        }
        XCTAssertTrue(app.staticTexts["まだ覚えていない  1語"].waitForExistence(timeout:10))
        captureLesson("VocabularyRound")
        tap("2周目へ")
        XCTAssertTrue(app.staticTexts["1 / 1"].waitForExistence(timeout:12))
        captureLesson("VocabularyRetry")
        revealAndGrade("覚えている")
        XCTAssertTrue(app.staticTexts["学習完了！"].waitForExistence(timeout:10))
        captureLesson("VocabularyFinished")
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["記録"].waitForExistence(timeout:30)); app.tabBars.buttons["記録"].tap()
        XCTAssertFalse(app.staticTexts["データを開けませんでした"].exists)
        let evidence = XCTAttachment(string:app.debugDescription); evidence.name = "Vocabulary completion statistics"; evidence.lifetime = .keepAlways; add(evidence)
    }
    func test05GrammarExplanationQuestionsCompletionAndColdResume() throws {
        level("入門"); tap("文法 · 意味と使い方"); tap("名詞と助詞①",contains:true)
        if app.buttons["もう一度学ぶ"].waitForExistence(timeout:1) { tap("もう一度学ぶ") }
        let cards = try rows("SELECT g.id,g.pattern FROM lesson_items li JOIN grammar g ON g.id=li.content_id WHERE li.lesson_id='05a850ab-dfde-46c8-812e-6bc41132f1fa' ORDER BY li.ordinal")
        for (index,card) in cards.enumerated() {
            let pattern = try XCTUnwrap(card["pattern"])
            XCTAssertTrue(app.staticTexts[pattern].waitForExistence(timeout:10))
            if index == 0 {
                captureLesson("Recall")
                XCTAssertFalse(app.buttons["覚えてる"].exists)
            }
            tap("次へ")
            if index == 0 { captureLesson("Explain") }
            tap("次へ")
            if index == 0 { captureLesson("Example") }
            tap("問題へ")
            let id = try XCTUnwrap(card["id"])
            let quizzes = try rows("SELECT q.id,q.prompt_ja,c.text FROM content_links l JOIN questions q ON q.id=l.source_id JOIN question_choices c ON c.question_id=q.id AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]') WHERE l.target_id='\(id)' AND l.relation='question_target' ORDER BY q.id")
            XCTAssertFalse(quizzes.isEmpty)
            for quiz in quizzes {
                let prompt = try XCTUnwrap(quiz["prompt_ja"])
                XCTAssertTrue(app.staticTexts[prompt].waitForExistence(timeout:10))
                if index == 0 { captureLesson("GrammarQuiz") }
                tap(try XCTUnwrap(quiz["text"]))
                XCTAssertTrue(app.staticTexts["正解"].waitForExistence(timeout:10))
                if index == 0 { captureLesson("GrammarResult") }
                tap("次へ")
            }
            if index == 0 {
                app.terminate(); app.launch()
                XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30)); tap("文法の続き", contains:true)
                XCTAssertTrue(app.buttons["覚えてる"].waitForExistence(timeout:10))
            }
            if index == 0 { captureLesson("Assess") }
            tap("覚えてる")
        }
        XCTAssertTrue(app.staticTexts["完了"].waitForExistence(timeout:10))
        captureLesson("GrammarDone")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","復習予定を保存しました")).firstMatch.exists)
    }
    func test06IrregularConjugationInputDraftColdResumeAndGrading() throws {
        app.tabBars.buttons["検索"].tap()
        let search = searchInput
        XCTAssertTrue(search.waitForExistence(timeout:10)); search.tap(); search.typeText("걷다\n")
        tap("걷다",contains:true); tap("主な活用")
        XCTAssertTrue(app.staticTexts["걸어요"].waitForExistence(timeout:10))
        tap("活用・入力を練習")
        if app.buttons["もう一度"].waitForExistence(timeout:1) { tap("もう一度") }
        let questions = try rows("SELECT q.* FROM questions q JOIN content_links l ON l.source_id=q.id WHERE l.target_id='1b03a139-026f-42c1-bcc5-9c5d6612ea77' AND l.relation='question_target' AND q.question_type='text_input' ORDER BY q.id")
        XCTAssertEqual(questions.count,3) // Reviewed present, past and condition.
        for (index,q) in questions.enumerated() {
            let answer = try answerText(q)
            if app.buttons["入力してみる"].waitForExistence(timeout:1) {
                XCTAssertTrue(app.staticTexts[answer].waitForExistence(timeout:10))
                if index == 0 { captureLesson("Conjugation") }
                tap("入力してみる")
            }
            // An interrupted QA run may already have saved this input phase.
            // It must still show the same real question and be graded below.
            XCTAssertTrue(app.staticTexts[try XCTUnwrap(q["prompt_ja"])].waitForExistence(timeout:10))
            if index == 0 {
                replaceInput(String(answer.prefix(2)))
                app.terminate(); app.launch()
                XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30)); tap("活用・入力の続き", contains:true)
                XCTAssertTrue(input.waitForExistence(timeout:10)); XCTAssertEqual(input.value as? String,String(answer.prefix(2)))
            }
            replaceInput(answer)
            if index == 0 { captureLesson("Typing") }
            XCTAssertGreaterThanOrEqual(app.buttons["答える"].frame.height,44)
            tap("答える")
            XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
            if index == 0 { captureLesson("Graded") }
            tap("次へ")
        }
        XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout:10))
        captureLesson("InputDone")
    }
    func test07ListeningFourTasksRealNormalSlowTTSAndDictationResume() throws {
        level("入門"); tap("リスニング・書き取り"); tap("練習 1 ·",contains:true)
        if app.buttons["もう一度練習"].waitForExistence(timeout:1) { tap("もう一度練習") }
        let questions = try rows("SELECT q.*,e.korean,e.japanese,json_extract(q.rubric_json,'$.listening_task') AS task FROM listening_items l JOIN content_items i ON i.id=l.id JOIN examples e ON e.id=l.source_example_id JOIN questions q ON q.listening_id=l.id WHERE i.level='intro' AND l.learning_order/20=0 ORDER BY l.learning_order,l.id")
        XCTAssertEqual(questions.count,12)
        XCTAssertEqual(Set(questions.compactMap { $0["task"] }),Set(["meaning","korean","dictation","comprehension"]))
        // Preserve an interrupted previous QA run. Finish its remaining real
        // questions before starting the full twelve-question regression below.
        let savedIndex = questions.indices.first { app.staticTexts["\($0+1) / \(questions.count)"].exists } ?? 0
        if savedIndex > 0 || app.staticTexts["✓ 正解"].exists {
            for index in savedIndex..<questions.count {
                let q = questions[index]
                XCTAssertTrue(app.staticTexts["\(index+1) / \(questions.count)"].waitForExistence(timeout:10))
                if !app.staticTexts["✓ 正解"].exists {
                    if q["task"] == "dictation" {
                        replaceInput(try answerText(q)); closeAnswerKeyboard()
                        tap(app.buttons["聞く"].exists ? "聞く" : "もう一度")
                        let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons["答える"])
                        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:40),.completed); tap("答える")
                    } else {
                        let id = try XCTUnwrap(q["id"])
                        let correct = try XCTUnwrap(rows("SELECT c.text FROM question_choices c JOIN questions q ON q.id=c.question_id WHERE q.id='\(id)' AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]')").first?["text"])
                        tap(app.buttons["聞く"].exists ? "聞く" : "もう一度")
                        XCTAssertTrue(app.buttons[correct].waitForExistence(timeout:40))
                        let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons[correct])
                        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:40),.completed); tap(correct)
                    }
                    XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
                }
                tap("次へ")
            }
            XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout:10))
            tap("もう一度練習")
        }
        var resumedDraft = false
        for (index,q) in questions.enumerated() {
            let korean = try XCTUnwrap(q["korean"])
            XCTAssertTrue(app.staticTexts["\(index+1) / \(questions.count)"].waitForExistence(timeout:10))
            XCTAssertFalse(app.staticTexts["韓国語の原文："+korean].exists,"Transcript must be absent before grading")
            if q["task"] == "dictation" && !resumedDraft {
                let prefix = String(korean.prefix(3)); replaceInput(prefix)
                captureLesson("DictationDraft")
                app.terminate(); app.launch()
                XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30)); tap("リスニングの続き", contains:true)
                XCTAssertTrue(input.waitForExistence(timeout:10)); XCTAssertEqual(input.value as? String,prefix)
                XCTAssertFalse(app.buttons["答える"].isEnabled); resumedDraft = true
            }
            if q["task"] == "dictation" {
                var answer = try answerText(q)
                while let last = answer.last, ".!?".contains(last) { answer.removeLast() }
                replaceInput(answer); closeAnswerKeyboard()
                tap(index == 1 ? "ゆっくり" : "聞く")
                let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons["答える"])
                XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:30),.completed)
                tap("答える")
            } else {
                let id = try XCTUnwrap(q["id"])
                let correct = try XCTUnwrap(rows("SELECT c.text FROM question_choices c JOIN questions q ON q.id=c.question_id WHERE q.id='\(id)' AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]')").first?["text"])
                XCTAssertFalse(app.buttons[correct].exists,"Choices must be absent before successful playback")
                tap(index == 1 ? "ゆっくり" : "聞く")
                XCTAssertTrue(app.buttons[correct].waitForExistence(timeout:30))
                if index == 0 { captureLesson("Played") }
                let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons[correct])
                XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:40),.completed); tap(correct)
            }
            XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
            XCTAssertTrue(app.staticTexts["韓国語の原文："+korean].exists)
            tap("次へ")
        }
        XCTAssertTrue(resumedDraft)
        XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["12 / 12 正解"].exists)
        captureLesson("ListeningDone")
    }
    func test08Content29ListeningCourseFiveQuestionsContextAndResume() throws {
        let course = "初中級：日常・予定変更・移動・サービス・依頼"
        level("初中級")
        let listening = app.buttons["リスニング・書き取り"]
        XCTAssertTrue(listening.waitForExistence(timeout:10))
        XCTAssertTrue(reveal(listening),"Listening entry must be reachable by scrolling on a small screen")
        XCTAssertTrue(listening.isHittable)
        tap("リスニング・書き取り"); tap(course)
        tap("内容を聞き取る 1 ·",contains:true)
        if app.buttons["もう一度練習"].waitForExistence(timeout:1) { tap("もう一度練習") }
        let questions = try rows("SELECT q.id,e.id AS source,e.korean,e.learning_point_ja FROM lesson_items m JOIN listening_items l ON l.id=m.content_id JOIN examples e ON e.id=l.source_example_id JOIN questions q ON q.listening_id=l.id WHERE m.lesson_id='aea93dca-1d3d-4d3c-a4f8-aa7c5296500a' ORDER BY m.ordinal")
        XCTAssertEqual(questions.count,5)
        for (index,q) in questions.enumerated() {
            let korean = try XCTUnwrap(q["korean"]), id = try XCTUnwrap(q["id"])
            let correct = try XCTUnwrap(rows("SELECT c.text FROM question_choices c JOIN questions q ON q.id=c.question_id WHERE q.id='\(id)' AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]')").first?["text"])
            XCTAssertTrue(app.staticTexts["\(index+1) / 5"].waitForExistence(timeout:10))
            if !app.staticTexts["✓ 正解"].exists {
                XCTAssertFalse(app.buttons[correct].exists); XCTAssertFalse(app.staticTexts["韓国語の原文："+korean].exists)
                tap("聞く")
                XCTAssertTrue(app.buttons[correct].waitForExistence(timeout:40))
                let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons[correct])
                XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:40),.completed); tap(correct)
            }
            XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
            XCTAssertTrue(app.staticTexts["韓国語の原文："+korean].exists)
            if index == 0 {
                tap("ゆっくり")
                let finished = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == false"),object:app.buttons["停止"])
                XCTAssertEqual(XCTWaiter.wait(for:[finished],timeout:40),.completed)
                app.terminate(); app.launch()
                XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30)); tap("リスニングの続き", contains:true)
                XCTAssertTrue(app.staticTexts["韓国語の原文："+korean].waitForExistence(timeout:10))
                XCTAssertTrue(app.staticTexts["✓ 正解"].exists)
                if let point = q["learning_point_ja"] { XCTAssertTrue(app.staticTexts[point].exists) }
                let source = try XCTUnwrap(q["source"])
                let word = try XCTUnwrap(rows("SELECT v.headword FROM content_links l JOIN vocabulary v ON v.id=l.target_id WHERE l.source_id='\(source)' AND l.relation IN ('related','prerequisite') LIMIT 1").first?["headword"])
                tap(word+" ·",contains:true)
                XCTAssertTrue(app.buttons["保存する"].waitForExistence(timeout:10) || app.buttons["保存を解除"].exists)
                app.navigationBars.buttons.firstMatch.tap()
                XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
            }
            tap("次へ")
        }
        XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["5 / 5 正解"].exists)
        level("初中級"); tap("リスニング・書き取り"); tap(course)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"label CONTAINS %@ AND label CONTAINS %@","内容を聞き取る 1 ·","確認済み")).firstMatch.waitForExistence(timeout:10))
    }
    func test09StatisticsMaintenanceAndFreeLearningSettings() throws {
        app.tabBars.buttons["記録"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label == %@","学習アクション")).firstMatch.waitForExistence(timeout:10))
        let statistics = XCTAttachment(screenshot:app.screenshot())
        statistics.name = "Readable real learning statistics"; statistics.lifetime = .keepAlways; add(statistics)
        tap("維持学習")
        XCTAssertTrue(app.navigationBars["維持学習"].waitForExistence(timeout:10))
        let notice = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","今は追加の練習候補がありません")).firstMatch
        // At maximum text size this later List row is not materialized until
        // the learner scrolls to it. Check the actual text after reaching it.
        for _ in 0..<40 { if notice.exists { break }; app.swipeUp() }
        XCTAssertTrue(notice.waitForExistence(timeout:10))
        let scheduled = app.buttons["予定された復習をする"]
        // The scheduled review entry precedes the notice, so return toward it.
        for _ in 0..<40 { if scheduled.exists && scheduled.isHittable { break }; app.swipeDown() }
        tap("予定された復習をする")
        XCTAssertFalse(app.staticTexts["データを開けませんでした"].exists)
        app.terminate(); app.launch()
        openSettings()
        tap("広告を削除・購入を復元")
        XCTAssertTrue(app.navigationBars["広告を削除"].waitForExistence(timeout:10))
        let restore = app.buttons["購入を復元"]
        XCTAssertTrue(reveal(restore),"The restore action must remain reachable below the explanation at maximum text size")
        XCTAssertTrue(restore.waitForExistence(timeout:10))
        XCTAssertFalse(app.staticTexts["読み込み中"].exists)
        // No real purchase/consent is performed. All learning above remains free.
    }
    private func audit(last: XCUIElement) throws {
        let initial = XCTAttachment(screenshot:app.screenshot())
        initial.name = "Initial viewport before accessibility audit"; initial.lifetime = .keepAlways; add(initial)
        // Audit the stable initial viewport. A separate minimal SwiftUI List
        // passes here but reports offscreen contrast/unsupported fonts if the
        // audit starts at its end and then changes Dynamic Type internally.
        // Keep every audit category and every issue; also verify the real end
        // of this screen below instead of treating the audit as a scroll test.
        let previousFailurePolicy = continueAfterFailure
        continueAfterFailure = true
        defer { continueAfterFailure = previousFailurePolicy }
        try app.performAccessibilityAudit { issue in
            let details = XCTAttachment(string:issue.compactDescription+"\n"+issue.detailedDescription+"\n"+(issue.element?.debugDescription ?? "No element"))
            details.name = "Unfiltered accessibility issue"; details.lifetime = .keepAlways; self.add(details)
            return false // Always report every issue as a failure.
        }
        // Align an actual final item, not an estimated scroll offset. This also
        // prevents a blank overscroll viewport from being mistaken for an audit.
        var aligned = false
        for _ in 0..<60 {
            let top = viewportTop(for: last)
            let tabs = app.tabBars.firstMatch
            // A pushed screen can hide its tab bar. An absent/zero frame is not
            // a viewport boundary at y=0; align against the real screen instead.
            let bottom = tabs.exists && !tabs.frame.isEmpty ? tabs.frame.minY : app.frame.maxY
            if last.exists && (last.elementType != .button || last.isHittable) && last.frame.maxY <= bottom && last.frame.maxY > top+44 {
                aligned = true; break
            }
            scrollToward(last,alignEnd:true)
        }
        XCTAssertTrue(aligned,"The actual final content must be visible before auditing\n"+app.debugDescription)
        let measured = XCTAttachment(screenshot:app.screenshot())
        measured.name = "Final content visibility (separate from initial viewport audit)"; measured.lifetime = .keepAlways; add(measured)
    }
    func test10AccessibilityAuditHomeAndLearningEntry() throws {
        try audit(last:app.buttons["開始位置・レベル診断"])
        level("入門")
        try audit(last:app.staticTexts["curriculum-progress-note"])
    }
    func test15PushedDictionaryActionHasVisibleText() throws {
        let lookupTab = app.tabBars.buttons["検索"]
        XCTAssertTrue(lookupTab.waitForExistence(timeout:10))
        lookupTab.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
        XCTAssertTrue(app.navigationBars["検索"].waitForExistence(timeout:10))
        let search = searchInput
        XCTAssertTrue(search.waitForExistence(timeout:10)); search.tap(); search.typeText("걷다\n")
        tap("걷다",contains:true)
        let action = app.buttons["もう一度学ぶ"]
        XCTAssertTrue(reveal(action)); XCTAssertTrue(action.isEnabled)
        // Accessibility can expose a label even when white text is painted on
        // a white prominent button. Check actual pixels inside the label area,
        // excluding the rounded border and shadow, rather than its AX name.
        let screenshot = action.screenshot()
        let attachment = XCTAttachment(screenshot:screenshot)
        attachment.name = "Dictionary action visible label"; attachment.lifetime = .keepAlways; add(attachment)
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating:0,count:width*height*4)
        let context = try XCTUnwrap(CGContext(data:&pixels,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
        var luminance: [Double] = []
        for y in (height*30/100)..<(height*70/100) {
            for x in (width*20/100)..<(width*80/100) {
                let offset = (y*width+x)*4
                let rgb = (0..<3).map { Double(pixels[offset+$0])/255 }
                luminance.append(0.2126*rgb[0]+0.7152*rgb[1]+0.0722*rgb[2])
            }
        }
        luminance.sort()
        XCTAssertGreaterThan(luminance.count,100)
        let low = luminance[luminance.count/100], high = luminance[luminance.count*99/100]
        XCTAssertGreaterThan(high-low,0.20,"The visible label must differ from the button fill; white-on-white is unreadable")
    }
    func test11SearchSubmitDismissesKeyboardWithoutClearingResults() throws {
        app.tabBars.buttons["検索"].tap()
        let search = searchInput
        XCTAssertTrue(search.waitForExistence(timeout:10)); search.tap(); search.typeText("시작되다\n")
        let hidden = XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for:[hidden],timeout:10),.completed)
        XCTAssertEqual(search.value as? String,"시작되다")
        tap("시작되다",contains:true)
        XCTAssertTrue(app.buttons["保存する"].waitForExistence(timeout:10) || app.buttons["保存を解除"].exists)
    }
    func test12BackgroundInterruptsRealSpeechWithoutRevealingAnswer() throws {
        level("初中級"); tap("リスニング・書き取り")
        tap("初中級：日常・予定変更・移動・サービス・依頼")
        tap("内容を聞き取る 2 ·",contains:true)
        let items = try rows("SELECT q.id,e.korean,c.text AS correct FROM lesson_items m JOIN listening_items l ON l.id=m.content_id JOIN examples e ON e.id=l.source_example_id JOIN questions q ON q.listening_id=l.id JOIN question_choices c ON c.question_id=q.id AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]') WHERE m.lesson_id='1012e5a4-5112-4c0f-bc5c-26d677f0c454' ORDER BY m.ordinal")
        XCTAssertEqual(items.count,5)
        var selected: [String:String]?
        // A repeated device run must honor the saved session. Advance already
        // heard/graded questions through the real UI rather than deleting data
        // or assuming the first question is still unheard.
        for _ in 0...items.count {
            if app.buttons["もう一度練習"].waitForExistence(timeout:1) { tap("もう一度練習") }
            let current = try XCTUnwrap(items.enumerated().first { app.staticTexts["\($0.offset+1) / 5"].exists })
            let answer = try XCTUnwrap(current.element["correct"])
            if app.staticTexts["✓ 正解"].exists { tap("次へ"); continue }
            if app.buttons["もう一度"].exists {
                tap("もう一度")
                XCTAssertTrue(app.buttons[answer].waitForExistence(timeout:40)); tap(answer)
                XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10)); tap("次へ")
                continue
            }
            selected = current.element; break
        }
        let q = try XCTUnwrap(selected,"An unheard question is required to verify interruption without premature answer disclosure")
        let korean = try XCTUnwrap(q["korean"]), correct = try XCTUnwrap(q["correct"])
        let normalFrame = app.buttons["聞く"].frame, slowFrame = app.buttons["ゆっくり"].frame
        XCTAssertTrue(app.buttons["停止"].exists)
        XCTAssertFalse(app.buttons["停止"].isEnabled)
        tap("聞く")
        XCTAssertTrue(app.buttons["停止"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["停止"].isEnabled)
        XCTAssertEqual(app.buttons["聞く"].frame.minX,normalFrame.minX,accuracy:1)
        XCTAssertEqual(app.buttons["聞く"].frame.minY,normalFrame.minY,accuracy:1)
        XCTAssertEqual(app.buttons["ゆっくり"].frame.minX,slowFrame.minX,accuracy:1)
        XCTAssertEqual(app.buttons["ゆっくり"].frame.minY,slowFrame.minY,accuracy:1)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for:.runningBackground,timeout:10))
        app.activate()
        XCTAssertTrue(app.buttons["聞く"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["停止"].exists)
        XCTAssertFalse(app.buttons["停止"].isEnabled)
        XCTAssertEqual(app.buttons["ゆっくり"].frame.minY,slowFrame.minY,accuracy:1)
        XCTAssertFalse(app.buttons[correct].exists)
        XCTAssertFalse(app.staticTexts["韓国語の原文："+korean].exists)
        tap("聞く")
        XCTAssertTrue(app.buttons[correct].waitForExistence(timeout:40))
        let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons[correct])
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:40),.completed); tap(correct)
        XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["韓国語の原文："+korean].exists)
    }
    func test13ColdLaunchToResponsiveLearningHome() {
        let options = XCTMeasureOptions(); options.iterationCount = 3
        measure(metrics:[XCTApplicationLaunchMetric(waitUntilResponsive:true),XCTMemoryMetric(application:app),XCTCPUMetric(application:app)],options:options) {
            app.terminate(); app.launch()
            XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
            XCTAssertFalse(app.staticTexts["データを開けませんでした"].exists)
        }
    }
    func test14AccessibilityAuditLookupRecordsAndSettings() throws {
        // Record every issue; do not filter or accept any audit category.
        continueAfterFailure = true
        defer { continueAfterFailure = false }
        for title in ["検索","記録","設定"] {
            if title == "設定" {
                openSettings()
            } else {
                app.tabBars.buttons[title].tap()
            }
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout:10))
            try XCTContext.runActivity(named:"Accessibility: "+title) { _ in
                let last: XCUIElement
                switch title {
                case "検索": last = app.buttons["最近見た項目"]
                case "記録": last = app.staticTexts["statistics-note"]
                default: last = app.staticTexts["settings-content-version"]
                }
                try audit(last:last)
            }
        }
    }
    /// Work through real bundled questions using a separate second pass on the
    /// dedicated QA device. No database edits or synthetic progress events.
    func test16GrammarMistakeSurvivesExitAndOnlyOneCardReturns() throws {
        level("入門"); tap("文法 · 意味と使い方"); tap("名詞と助詞①",contains:true)
        if app.buttons["もう一度学ぶ"].waitForExistence(timeout:1) { tap("もう一度学ぶ") }
        let cards = try rows("SELECT g.id,g.pattern FROM lesson_items li JOIN grammar g ON g.id=li.content_id WHERE li.lesson_id='05a850ab-dfde-46c8-812e-6bc41132f1fa' ORDER BY li.ordinal")
        XCTAssertGreaterThan(cards.count, 1)
        let first = try XCTUnwrap(cards.first)
        for (index, card) in (cards + [first]).enumerated() {
            let pattern = try XCTUnwrap(card["pattern"])
            XCTAssertTrue(app.staticTexts[pattern].waitForExistence(timeout: 10))
            if index == cards.count {
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "2周目")).firstMatch.exists)
                captureLesson("OnlyMissed")
            }
            tap("次へ")
            tap("次へ")
            tap("問題へ")
            let id = try XCTUnwrap(card["id"])
            let quizzes = try rows("SELECT q.id,q.prompt_ja,c.text FROM content_links l JOIN questions q ON q.id=l.source_id JOIN question_choices c ON c.question_id=q.id AND c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]') WHERE l.target_id='\(id)' AND l.relation='question_target' ORDER BY q.id")
            XCTAssertFalse(quizzes.isEmpty)
            for (questionIndex, quiz) in quizzes.enumerated() {
                let prompt = try XCTUnwrap(quiz["prompt_ja"])
                XCTAssertTrue(app.staticTexts[prompt].waitForExistence(timeout: 10))
                if index == 0 && questionIndex == 0 {
                    let qid = try XCTUnwrap(quiz["id"])
                    let alternatives = try rows("SELECT c.text FROM question_choices c JOIN questions q ON q.id=c.question_id WHERE q.id='\(qid)' AND c.choice_id<>json_extract(q.answer_json,'$.correct_choice_ids[0]') ORDER BY c.choice_id")
                    let wrong = try XCTUnwrap(alternatives.first?["text"])
                    XCTAssertNotEqual(wrong, quiz["text"])
                    tap(wrong)
                    let feedback = app.staticTexts["もう一度確認しましょう"]
                    XCTAssertTrue(feedback.waitForExistence(timeout: 10))
                    captureLesson("Wrong")
                    app.terminate()
                    app.launch()
                    XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout: 30))
                    tap("文法の続き", contains: true)
                    XCTAssertTrue(feedback.waitForExistence(timeout: 10))
                    XCTAssertTrue(app.staticTexts[prompt].exists)
                    XCTAssertFalse(app.staticTexts["正解"].exists)
                } else {
                    tap(try XCTUnwrap(quiz["text"]))
                    XCTAssertTrue(app.staticTexts["正解"].waitForExistence(timeout: 10))
                }
                tap("次へ")
            }
            if index == 0 {
                let known = app.buttons["覚えてる"]
                XCTAssertTrue(known.waitForExistence(timeout: 10))
                XCTAssertFalse(known.isEnabled)
                captureLesson("Deferred")
                tap("覚える")
            } else {
                tap("覚えてる")
            }
            if index == cards.count - 1 {
                XCTAssertTrue(app.staticTexts["1項目"].waitForExistence(timeout: 10))
                captureLesson("Round")
                tap("次の回読へ")
            }
        }
        XCTAssertTrue(app.staticTexts["完了"].waitForExistence(timeout: 10))
        captureLesson("Relearned")
    }

    func test17ReviewPlanAndSelectedVocabularyPracticeResume() throws {
        app.tabBars.buttons["復習"].tap()
        XCTAssertTrue(app.staticTexts["今日の復習"].waitForExistence(timeout: 25))
        captureLesson("ReviewPlan")
        tap("お気に入り・選んで練習")
        if app.buttons.matching(NSPredicate(format:"label CONTAINS %@","途中の自主練習を再開")).firstMatch.exists {
            tap("途中の自主練習を再開", contains:true)
        } else {
            if !app.buttons["自主練習の選択"].firstMatch.waitForExistence(timeout: 4) {
                app.tabBars.buttons["検索"].tap()
                let search = searchInput
                XCTAssertTrue(search.waitForExistence(timeout:10)); search.tap(); search.typeText("학교\n")
                tap("학교",contains:true)
                if app.buttons["保存する"].exists { tap("保存する") }
                XCTAssertTrue(app.buttons["保存を解除"].waitForExistence(timeout:10))
                app.tabBars.buttons["復習"].tap()
            }
            let choose = app.buttons["自主練習の選択"].firstMatch
            XCTAssertTrue(choose.waitForExistence(timeout: 15))
            choose.tap()
            captureLesson("SavedSelection")
            let start = app.buttons.matching(NSPredicate(format:"label CONTAINS %@","選んだ単語を練習 · 1 / 20")).firstMatch
            XCTAssertTrue(start.waitForExistence(timeout: 8))
            XCTAssertTrue(start.isEnabled)
            captureLesson("Selected")
            start.tap()
        }
        let revealMeaning = app.buttons["意味を見る"]
        let difficult = app.buttons["難しい"]
        XCTAssertTrue(revealMeaning.waitForExistence(timeout:15))
        XCTAssertFalse(difficult.exists)
        XCTAssertFalse(app.buttons["覚えた"].exists)
        captureLesson("Hidden")
        tap("意味を見る")
        XCTAssertTrue(difficult.waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["覚えた"].exists)
        captureLesson("Revealed")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["復習"].waitForExistence(timeout:30))
        app.tabBars.buttons["復習"].tap()
        tap("単語の練習を再開",contains:true)
        XCTAssertTrue(difficult.waitForExistence(timeout: 15))
        XCTAssertFalse(revealMeaning.exists)
        tap("難しい")
        XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout: 12))
        let again = app.buttons.matching(NSPredicate(format:"label CONTAINS %@","難しかった項目だけ練習")).firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 10))
        captureLesson("PracticeDone")
        tap("難しかった項目だけ練習",contains:true)
        XCTAssertTrue(revealMeaning.waitForExistence(timeout:15))
        XCTAssertFalse(app.buttons["覚えた"].exists)
        tap("意味を見る"); tap("覚えた")
        XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout: 10))
    }

    func test18ListeningWrongOnlyWithReplayStopAndColdFeedback() throws {
        let first = try XCTUnwrap(rows("""
            SELECT q.id,e.korean,e.japanese FROM listening_items l
            JOIN content_items i ON l.id=i.id JOIN examples e ON l.source_example_id=e.id
            JOIN questions q ON q.listening_id=l.id
            WHERE i.level='intro' ORDER BY l.learning_order,l.id LIMIT 1
            """).first)
        let qid = try XCTUnwrap(first["id"])
        let choices = try rows("SELECT c.text, (c.choice_id=json_extract(q.answer_json,'$.correct_choice_ids[0]')) AS valid FROM question_choices c JOIN questions q ON c.question_id=q.id WHERE q.id='\(qid)' ORDER BY c.choice_id")
        let right = try XCTUnwrap(choices.first { $0["valid"] == "1" }?["text"])
        let wrong = try XCTUnwrap(choices.first { $0["valid"] == "0" }?["text"])
        let transcript = app.staticTexts["韓国語の原文："+(try XCTUnwrap(first["korean"]))]
        let translation = app.staticTexts[try XCTUnwrap(first["japanese"])]
        func assertClosed() {
            XCTAssertFalse(transcript.exists)
            XCTAssertFalse(translation.exists)
            for choice in choices { if let answer = choice["text"] { XCTAssertFalse(app.buttons[answer].exists) } }
        }

        level("入門"); tap("リスニング・書き取り"); tap("練習 1 ·",contains:true)
        XCTAssertTrue(app.buttons["聞く"].waitForExistence(timeout:20))
        assertClosed()
        captureLesson("Listening")
        tap("聞く")
        XCTAssertTrue(app.buttons[right].waitForExistence(timeout:40))
        XCTAssertFalse(transcript.exists)
        captureLesson("Alternatives")
        tap(wrong)
        XCTAssertTrue(transcript.waitForExistence(timeout:15))
        XCTAssertTrue(translation.exists)
        XCTAssertTrue(app.staticTexts["正解："+right].exists)
        captureLesson("ListeningError")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["復習"].waitForExistence(timeout:30))
        app.tabBars.buttons["復習"].tap()
        tap("聞き取りの間違い ·",contains:true)
        tap("すべて選ぶ"); captureLesson("Matching")
        tap("選んだ1問を練習")
        XCTAssertTrue(app.buttons["聞く"].waitForExistence(timeout:15))
        assertClosed()
        tap("ゆっくり")
        XCTAssertTrue(app.buttons[right].waitForExistence(timeout:40))
        // Stop a short, real utterance while it is live. The generic tap()
        // helper polls enabled at one-second intervals, longer than the clip.
        let stop = app.buttons["停止"]
        XCTAssertTrue(stop.exists)
        tap("もう一度")
        XCTAssertTrue(stop.isEnabled)
        stop.tap()
        XCTAssertTrue(app.buttons["もう一度"].isEnabled)
        XCTAssertFalse(stop.isEnabled)
        tap(right)
        XCTAssertTrue(app.staticTexts["✓ 正解"].waitForExistence(timeout: 12))
        tap("次へ")
        XCTAssertTrue(app.staticTexts["練習完了"].waitForExistence(timeout:12))
        XCTAssertTrue(app.staticTexts["1 / 1 正解"].exists)
        captureLesson("DrillResult")
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        tap("リスニングの続き",contains:true)
        XCTAssertTrue(transcript.waitForExistence(timeout:15))
        XCTAssertTrue(app.staticTexts["正解："+right].exists)
    }

}

extension StudyJourneyTests {
    func test19ExampleFilterAudioHistoryAndSavedDetailSurviveRelaunch() throws {
        app.tabBars.buttons["検索"].tap()
        tap("例文")
        XCTAssertTrue(searchInput.waitForExistence(timeout:12))
        searchInput.tap()
        searchInput.typeText("택배를 받았어요.\n")
        tap("宅配便を受け取りました。",contains:true)
        XCTAssertTrue(app.navigationBars["例文詳細"].waitForExistence(timeout:15))
        let korean = app.staticTexts["sentence-original"]
        XCTAssertTrue(korean.waitForExistence(timeout:12))
        XCTAssertEqual(korean.label,"택배를 받았어요.")
        captureLesson("Sentence")
        tap("例文を聞く")
        if app.buttons["保存する"].exists { tap("保存する") }
        XCTAssertTrue(app.buttons["保存を解除"].waitForExistence(timeout:10))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["検索"].waitForExistence(timeout:30))
        app.tabBars.buttons["検索"].tap()
        XCTAssertTrue(app.buttons["택배를 받았어요."].waitForExistence(timeout:12))
        captureLesson("RecentSearch")
        tap("保存した例文")
        tap("宅配便を受け取りました。",contains:true)
        tap("保存を解除")
        XCTAssertTrue(app.buttons["保存する"].waitForExistence(timeout:8))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        tap("택배를 받았어요.")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"label CONTAINS %@","宅配便")).firstMatch.waitForExistence(timeout:10))
        captureLesson("Matches")
        tap("検索語を消す")
        searchInput.tap()
        searchInput.typeText("zzunlistedfourxyz\n")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","見つかりません")).firstMatch.waitForExistence(timeout:10))
        captureLesson("EmptySearch")
    }

    func test20ActualRecordsSwitchPeriodAndInspectCourse() throws {
        app.tabBars.buttons["記録"].tap()
        let anchor = app.staticTexts["学習アクション"]
        XCTAssertTrue(anchor.waitForExistence(timeout:45))
        captureLesson("Records")
        for label in ["今週","今月","累計","今日"] {
            tap(label)
            XCTAssertTrue(app.buttons[label].isSelected)
            XCTAssertTrue(app.staticTexts["records-period"].waitForExistence(timeout:10))
        }
        let scheduled = app.staticTexts["今できる復習"]
        XCTAssertTrue(reveal(scheduled))
        captureLesson("ReviewDue")
        let course = app.staticTexts["コース別の進み具合"]
        XCTAssertTrue(reveal(course))
        captureLesson("Courses")
    }

    func test21AppearanceSurvivesColdLaunchAndStoreExplainsRestore() throws {
        openSettings()
        captureLesson("Settings")
        tap("毎日の通知と時間")
        XCTAssertTrue(app.navigationBars["学習通知"].waitForExistence(timeout:12))
        XCTAssertTrue(app.switches["毎日通知する"].waitForExistence(timeout:10))
        captureLesson("Reminder")
        try app.performAccessibilityAudit()
        app.navigationBars.buttons.firstMatch.tap()
        tap("外観と文字サイズ")
        XCTAssertTrue(app.navigationBars["外観と文字サイズ"].waitForExistence(timeout:12))
        let dark = app.buttons["ダーク"]
        XCTAssertTrue(dark.waitForExistence(timeout:8))
        let original = try XCTUnwrap(["自動","ライト","ダーク"].first { app.buttons[$0].isSelected })
        let newValue = original == "ダーク" ? "ライト" : "ダーク"
        tap(newValue)
        XCTAssertTrue(app.buttons[newValue].isSelected)
        captureLesson("Appearance")
        app.terminate(); app.launch()
        openSettings()
        tap("外観と文字サイズ")
        XCTAssertTrue(app.buttons[newValue].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons[newValue].isSelected)
        tap(original)
        app.navigationBars.buttons.firstMatch.tap()
        tap("プライバシーとデータ")
        XCTAssertTrue(app.navigationBars["プライバシーとデータ"].waitForExistence(timeout:10))
        captureLesson("Privacy")
        tap("広告を削除・購入を復元")
        let restore = app.buttons["購入を復元"]
        XCTAssertTrue(restore.waitForExistence(timeout:15))
        XCTAssertTrue(reveal(restore))
        captureLesson("Store")
        XCTAssertTrue(app.buttons["購入を復元"].isEnabled)
        try app.performAccessibilityAudit()
    }
}

extension StudyJourneyTests {
    /// Follow a real placement across the course, practice and dictionary tabs. Never delete the
    /// saved course or make continuation depend on a perfect score.
    func test22PlacementThroughMaintenanceAndExampleGrammar() throws {
        openSettings()
        tap("開始位置・レベル診断")
        tap("韓国語は初めて")
        captureLesson("Placement")
        tap("レベル診断 · 最大8問")
        let unknown = app.buttons["分からない"]
        let skip = app.buttons["聞き取りを今回は飛ばす"]
        let result = app.staticTexts["おすすめの開始位置"]
        if result.waitForExistence(timeout:1) {
            tap("もう一度診断する")
            waitForDismissal(result)
        }
        for index in 1...8 {
            let counter = app.staticTexts["\(index) / 8"]
            if result.exists { break }
            XCTAssertTrue(counter.waitForExistence(timeout:12))
            if index == 1 { captureLesson("Diagnostic") }
            if unknown.exists { tap("分からない") }
            else { XCTAssertTrue(skip.exists); tap("聞き取りを今回は飛ばす") }
            waitForDismissal(counter)
        }
        XCTAssertTrue(result.waitForExistence(timeout:15))
        captureLesson("PlacementResult")
        tap("この位置を保存")
        XCTAssertTrue(app.buttons["保存しました"].waitForExistence(timeout:12))
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        app.tabBars.buttons["学習"].tap()
        tap("上級",contains:true)
        let empty = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","この段階の教材はまだ")).firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout:20))
        XCTAssertTrue(reveal(empty)); captureLesson("Unpublished")
        app.tabBars.buttons["復習"].tap()
        tap("維持学習")
        XCTAssertTrue(app.navigationBars["維持学習"].waitForExistence(timeout:12))
        captureLesson("Maintenance")
        app.tabBars.buttons["検索"].tap()
        XCTAssertTrue(searchInput.waitForExistence(timeout:12))
        if app.buttons["検索語を消す"].exists { tap("検索語を消す") }
        tap("文法")
        searchInput.tap(); searchInput.typeText("したい\n")
        tap("-고 싶다",contains:true)
        XCTAssertTrue(app.navigationBars["文法"].waitForExistence(timeout:12))
        let save = app.buttons["保存する"]
        XCTAssertTrue(save.waitForExistence(timeout:10) || app.buttons["保存を解除"].exists)
        if save.exists { tap("保存する") }
        XCTAssertTrue(app.buttons["保存を解除"].waitForExistence(timeout:8))
        captureLesson("GrammarLookup")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["記録"].tap()
        XCTAssertTrue(app.staticTexts["学習アクション"].waitForExistence(timeout:40))
        captureLesson("PlacementToRecords")
    }
}

extension StudyJourneyTests {
    func test23CourseInformationAndSavedLessonPicker() throws {
        level("入門")
        let words = app.buttons["course.words"]
        XCTAssertTrue(words.waitForExistence(timeout:15))
        words.tap()
        XCTAssertTrue(app.navigationBars["入門単語"].waitForExistence(timeout:30))
        captureLesson("ChapterList")
        tap("学習情報")
        XCTAssertTrue(app.buttons["章一覧に戻る"].waitForExistence(timeout:10))
        captureLesson("CourseInfo")
        tap("章一覧に戻る")
        XCTAssertTrue(app.buttons["次のセットを始める"].waitForExistence(timeout:15))
        level("ハングル")
        tap("第2章、基本母音①")
        if app.buttons["もう一度"].waitForExistence(timeout:1) { tap("もう一度") }
        XCTAssertTrue(app.staticTexts["母音"].waitForExistence(timeout:12))
        tap("次へ")
        let lessonPosition = app.staticTexts.matching(NSPredicate(format:"label MATCHES %@","^[0-9]+ / [0-9]+$")).firstMatch
        XCTAssertTrue(lessonPosition.waitForExistence(timeout:10))
        let saved = lessonPosition.label
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout:30))
        tap("途中の学習一覧")
        XCTAssertTrue(app.navigationBars["続きから"].waitForExistence(timeout:15))
        let first = app.buttons["文字・発音の続き"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout:12))
        captureLesson("ResumePicker")
        first.tap()
        XCTAssertTrue(app.staticTexts["母音"].waitForExistence(timeout:15))
        XCTAssertTrue(app.staticTexts[saved].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["次へ"].isHittable)
        captureLesson("RestoredPosition")
    }
}
