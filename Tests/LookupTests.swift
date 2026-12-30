import XCTest
@testable import HangulStudy

final class LookupTests: XCTestCase {
    private func content() throws -> SQLiteContentRepository {
        try SQLiteContentRepository(url:XCTUnwrap(Bundle.main.url(forResource:"content",withExtension:"sqlite")),allowFixture:false)
    }
    private func progress(_ url: URL) throws -> SQLiteProgressRepository {
        let schema = try String(contentsOf:XCTUnwrap(Bundle.main.url(forResource:"user-schema-v1",withExtension:"sql")),encoding:.utf8)
        return try SQLiteProgressRepository(url:url,schema:schema,datasetID:"ko-ja-core")
    }
    private func directory() throws -> URL {
        let p = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:p,withIntermediateDirectories:true); return p
    }
    func testMistakesUseTheLatestGradedAnswerAndIgnoreMereViews() async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at:folder) }
        let db = try progress(folder.appendingPathComponent("user.sqlite"))
        let item = ContentID(rawValue:UUID().uuidString)
        let day = Date(timeIntervalSince1970: 1700000000)
        func log(_ skill:String,_ outcome:StudyOutcome,_ seconds:Int) async throws {
            try await db.record(StudyEvent(id:UUID(),contentID:item,contentRevision:1,contentVersion:29,
                occurredAt:day.addingTimeInterval(Double(seconds)),timeZoneID:"Asia/Tokyo",
                skill:skill,outcome:outcome,durationMilliseconds:0,sessionID:UUID()))
        }
        try await log("grammar",.incorrect,0)
        try await log("grammar",.viewed,1)
        try await log("grammar_quiz_practice",.correct,2)
        let prior = try await db.recentMistakes(for:.grammar)
        XCTAssertEqual(prior,[item])
        try await log("grammar_quiz_review",.correct,3)
        let resolved = try await db.recentMistakes(for:.grammar)
        XCTAssertTrue(resolved.isEmpty)
        let other = try await db.recentMistakes(for:.listening)
        XCTAssertTrue(other.isEmpty)
    }

    func testSelectionLimitAndNoImplicitPracticeSubstitution() async throws {
        let ids = (0..<21).map { _ in ContentID(rawValue:UUID().uuidString) }
        var selected = PracticeSelection(ids+[ids[0]])
        XCTAssertEqual(selected.ids,Array(ids.prefix(20)))
        selected.toggle(ids[20])
        XCTAssertEqual(selected.ids.count,20)
        selected.toggle(ids[3]); selected.toggle(ids[20])
        XCTAssertEqual(selected.ids.last,ids[20])
        XCTAssertFalse(selected.ids.contains(ids[3]))
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at:folder) }
        let repo = try progress(folder.appendingPathComponent("user.sqlite"))
        let s = try await repo.beginLookupPractice(ids:selected.ids,kind:.vocabulary,now:Date())
        do {
            _ = try await repo.beginLookupPractice(ids:[ids[3]],kind:.vocabulary,now:Date())
            XCTFail("A different selection cannot overwrite or masquerade as the current practice.")
        } catch ReviewError.staleCard {}
        let active = try await repo.activePractice(kind:.vocabulary)
        XCTAssertEqual(active?.id,s.id)
        XCTAssertEqual(active?.ids,selected.ids)
    }

    func testScheduledWordsRevealColdResumeResultsAndIndependentRetry() async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at:folder) }
        let file = folder.appendingPathComponent("user.sqlite")
        let c = try content(), p = try progress(file)
        let matches = try await c.lookup("먹다",offset:0)
        let id = try XCTUnwrap(matches.first).reference.contentID
        let card = try await c.vocabularyCard(id:id)
        let set = try await p.createVocabularySet(level:.intro,ids:[id])
        var round = try await p.beginVocabularySet(set.id,contentVersion:29,restart:false)
        round = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:.expose(revision:card.revision,contentVersion:29))
        round = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:.reveal)
        _ = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:.decide(.known))
        let state = try await p.reviewState(for:id,skill:"vocabulary")
        let when = try XCTUnwrap(state).nextReviewAt
        let early = try await p.reviewPlan(now:when.addingTimeInterval(-1),timeZoneID:"Asia/Tokyo")
        XCTAssertEqual(early.next,when)
        XCTAssertTrue(early.words.isEmpty)
        let due = try await p.reviewPlan(now:when,timeZoneID:"Asia/Tokyo")
        XCTAssertEqual(due.words,[id])
        let s = try await p.beginReview(now:when,limit:20)
        _ = try await p.exposeReview(sessionID:s.id,contentID:id,contentRevision:card.revision,contentVersion:29,now:when,timeZoneID:"Asia/Tokyo")
        do {
            _ = try await p.submitReview(sessionID:s.id,contentID:id,rating:.remembered,now:when,timeZoneID:"Asia/Tokyo")
            XCTFail("Cannot rate a hidden answer")
        } catch ReviewError.staleCard {}
        _ = try await p.revealReview(sessionID:s.id,contentID:id,now:when)
        let cold = try progress(file)
        let resumed = try await cold.beginReview(now:when,limit:5)
        XCTAssertEqual(resumed.id,s.id)
        XCTAssertTrue(resumed.revealed)
        let final = try await cold.submitReview(sessionID:s.id,contentID:id,rating:.difficult,now:when,timeZoneID:"Asia/Tokyo")
        XCTAssertTrue(final.completed)
        let report = try await cold.reviewResults(final.id)
        XCTAssertEqual(report.again,[id]); XCTAssertEqual(report.remembered,0)
        let scheduled = try await cold.reviewState(for:id,skill:"vocabulary")
        XCTAssertNotEqual(scheduled,state)
        XCTAssertEqual(report.earliest,scheduled?.nextReviewAt)
        let practice = try await cold.beginLookupPractice(ids:report.again,kind:.vocabulary,now:when)
        _ = try await cold.exposeReview(sessionID:practice.id,contentID:id,contentRevision:card.revision,contentVersion:29,now:when,timeZoneID:"Asia/Tokyo")
        _ = try await cold.revealReview(sessionID:practice.id,contentID:id,now:when)
        _ = try await cold.submitReview(sessionID:practice.id,contentID:id,rating:.remembered,now:when,timeZoneID:"Asia/Tokyo")
        let after = try await cold.reviewState(for:id,skill:"vocabulary")
        let summary = try await cold.reviewPlan(now:when,timeZoneID:"Asia/Tokyo")
        XCTAssertEqual(after,scheduled)
        XCTAssertEqual(summary.completed,[id])
        XCTAssertEqual(summary.vocabulary.completedToday,1)
        XCTAssertTrue(summary.words.isEmpty)
        XCTAssertNil(summary.wordsPractice)
    }

    func testActualSearchRankingTypesAndEmptyInput() async throws {
        let c = try content()
        for query in ["학교","学校"," 学校 "] {
            let rows = try await c.lookup(query,offset:0)
            XCTAssertEqual(rows.first?.title,"학교"); XCTAssertEqual(rows.first?.reference.kind,.vocabulary)
        }
        let grammar = try await c.lookup("したい",offset:0)
        XCTAssertTrue(grammar.contains { $0.reference.kind == .grammar })
        for term in ["", "   ", "%", "' OR 1=1 --", String(repeating:"a",count:101)] {
            let rows = try await c.lookup(term,offset:0); XCTAssertTrue(rows.isEmpty)
        }
        let rows = try await c.lookup("학교",offset:0)
        let first = try XCTUnwrap(rows.first)
        let wrong = try await c.lookupEntry(LookupReference(contentID:first.reference.contentID,kind:.grammar))
        XCTAssertNil(wrong)
    }
    func testDetailUsesSameConjugationEngineAndOverridesAsLearning() async throws {
        let c = try content()
        for lemma in ["먹다","듣다","춥다","파랗다"] {
            let rows = try await c.lookup(lemma,offset:0)
            let entry = try XCTUnwrap(rows.first { $0.title == lemma && $0.reference.kind == .vocabulary })
            let detail = try await c.vocabularyDetail(id:entry.reference.contentID)
            XCTAssertFalse(detail.conjugations.isEmpty)
            // Production questions are authored only for a subset. Compare where supported.
            if let questions = try? await c.productionQuestions(id:entry.reference.contentID) {
                for q in questions {
                    if let form = detail.conjugations.first(where: { $0.form == q.form }) { XCTAssertEqual(form.result.form,q.generated) }
                }
            }
        }
        let nouns = try await c.lookup("학교",offset:0)
        let noun = try XCTUnwrap(nouns.first)
        let detail = try await c.vocabularyDetail(id:noun.reference.contentID)
        XCTAssertTrue(detail.conjugations.isEmpty)
    }
    func testTypedFavoriteRecentAndColdReopenDoNotCreateLearning() async throws {
        let folder = try directory(); defer { try? FileManager.default.removeItem(at:folder) }
        let c = try content(), p = try progress(folder.appendingPathComponent("user.sqlite"))
        let words = try await c.lookup("학교",offset:0), grammar = try await c.lookup("したい",offset:0)
        let refs = [try XCTUnwrap(words.first).reference,try XCTUnwrap(grammar.first { $0.reference.kind == .grammar }).reference]
        for ref in refs {
            try await p.setFavorite(ref,enabled:true); try await p.setFavorite(ref,enabled:true)
            try await p.rememberLookup(ref,now:Date())
            let state = try await p.reviewState(for:ref.contentID,skill:ref.kind.rawValue); XCTAssertNil(state)
        }
        let cold = try progress(folder.appendingPathComponent("user.sqlite"))
        let saved = try await cold.savedReferences(list:.favorites,kind:nil,offset:0,now:Date())
        XCTAssertEqual(Set(saved),Set(refs))
        let summary = try await cold.summary(now:Date()); XCTAssertEqual(summary.studyCount,0)
        try await cold.setFavorite(refs[1],enabled:false)
        let favorite = try await cold.isFavorite(refs[1]); XCTAssertFalse(favorite)
    }
    func testManualVocabularyReviewPreservesScheduleAndRoundResume() async throws {
        let folder = try directory(); defer { try? FileManager.default.removeItem(at:folder) }
        let c = try content(), p = try progress(folder.appendingPathComponent("user.sqlite"))
        let rows = try await c.lookup("먹다",offset:0); let ref = try XCTUnwrap(rows.first).reference
        let card = try await c.vocabularyCard(id:ref.contentID)
        let set = try await p.createVocabularySet(level:.intro,ids:[ref.contentID])
        var round = try await p.beginVocabularySet(set.id,contentVersion:13,restart:false)
        round = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:.expose(revision:card.revision,contentVersion:13))
        round = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:.reveal)
        round = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:.decide(.known))
        let before = try await p.reviewState(for:ref.contentID,skill:"vocabulary"); XCTAssertNotNil(before)
        let s = try await p.beginLookupPractice(ids:[ref.contentID],kind:.vocabulary,now:Date())
        XCTAssertTrue(s.isPractice)
        _ = try await p.exposeReview(sessionID:s.id,contentID:ref.contentID,contentRevision:card.revision,contentVersion:13,now:Date(),timeZoneID:"Asia/Tokyo")
        _ = try await p.revealReview(sessionID:s.id,contentID:ref.contentID,now:Date())
        let cold = try progress(folder.appendingPathComponent("user.sqlite"))
        let resumed = try await cold.beginLookupPractice(ids:[ref.contentID],kind:.vocabulary,now:Date())
        XCTAssertEqual(resumed.id,s.id); XCTAssertTrue(resumed.revealed)
        let done = try await cold.submitReview(sessionID:s.id,contentID:ref.contentID,rating:.difficult,now:Date(),timeZoneID:"Asia/Tokyo")
        XCTAssertTrue(done.completed)
        _ = try await cold.submitReview(sessionID:s.id,contentID:ref.contentID,rating:.remembered,now:Date(),timeZoneID:"Asia/Tokyo")
        let after = try await cold.reviewState(for:ref.contentID,skill:"vocabulary"); XCTAssertEqual(before,after)
        let restoredRound = try await cold.vocabularySession(round.id); XCTAssertEqual(round,restoredRound)
    }
    func testGrammarPracticeUsesQuizAndDoesNotMarkCourseComplete() async throws {
        let folder = try directory(); defer { try? FileManager.default.removeItem(at:folder) }
        let c = try content(), p = try progress(folder.appendingPathComponent("user.sqlite"))
        let rows = try await c.lookup("したい",offset:0)
        let ref = try XCTUnwrap(rows.first { $0.reference.kind == .grammar }).reference
        let card = try await c.grammarCard(id:ref.contentID), q = try XCTUnwrap(card.questions.first)
        let s = try await p.beginLookupPractice(ids:[ref.contentID],kind:.grammar,now:Date())
        _ = try await p.prepareGrammarReview(sessionID:s.id,contentID:ref.contentID,question:q)
        _ = try await p.exposeReview(sessionID:s.id,contentID:ref.contentID,contentRevision:card.revision,contentVersion:13,now:Date(),timeZoneID:"Asia/Tokyo")
        _ = try await p.answerGrammarReview(sessionID:s.id,contentID:ref.contentID,choice:q.correctID,contentRevision:card.revision,contentVersion:13)
        let done = try await p.submitReview(sessionID:s.id,contentID:ref.contentID,rating:.remembered,now:Date(),timeZoneID:"Asia/Tokyo")
        XCTAssertTrue(done.completed)
        let state = try await p.reviewState(for:ref.contentID,skill:"grammar"); XCTAssertNil(state)
        let count = try await p.curriculumCounts(ids:[ref.contentID],kind:"grammar"); XCTAssertEqual(count.0,0)
    }
    @MainActor
    func testReviewRejectsDelayedActionsForAnotherCard() async throws {
        let folder = try directory(); defer { try? FileManager.default.removeItem(at:folder) }
        let c = try content(), p = try progress(folder.appendingPathComponent("user.sqlite"))
        let rows = try await c.lookup("학교",offset:0), ref = try XCTUnwrap(rows.first).reference
        let session = try await p.beginLookupPractice(ids:[ref.contentID],kind:.vocabulary,now:Date())
        let services = AppContainer(content:c,progress:p,metadata:try await c.metadata())
        let model = ReviewViewModel(services:services,practiceID:session.id)
        await model.open()
        let stale = ContentID(rawValue:UUID().uuidString)
        await model.reveal(expectedID:stale); XCTAssertEqual(model.session?.revealed,false)
        await model.reveal(expectedID:ref.contentID); XCTAssertEqual(model.session?.revealed,true)
        await model.rate(.remembered,expectedID:stale); XCTAssertEqual(model.session?.completed,false)
        await model.rate(.remembered,expectedID:ref.contentID); XCTAssertEqual(model.session?.completed,true)
        let state = try await p.reviewState(for:ref.contentID,skill:"vocabulary"); XCTAssertNil(state)
    }

}

extension LookupTests {
    func testDictionaryCategoriesAndExamplesInBothLanguages() async throws {
        let repo = try content()
        let words = try await repo.dictionaryPage("学校",filter:.words,offset:0)
        XCTAssertTrue(words.contains { $0.title == "학교" })
        XCTAssertTrue(words.allSatisfy { $0.reference.kind == .vocabulary })
        let grammar = try await repo.dictionaryPage("したい",filter:.grammar,offset:0)
        XCTAssertFalse(grammar.isEmpty)
        XCTAssertTrue(grammar.allSatisfy { $0.reference.kind == .grammar })
        let korean = try await repo.examples(matching:"택배를 받았어요.",ids:[],offset:0)
        let japanese = try await repo.examples(matching:"宅配便を受け取りました。",ids:[],offset:0)
        let sample = try XCTUnwrap(korean.first)
        XCTAssertTrue(japanese.contains { $0.id == sample.id })
        let page = try await repo.examples(matching:"다",ids:[],offset:0)
        let next = try await repo.examples(matching:"다",ids:[],offset:30)
        XCTAssertEqual(page.count,30)
        XCTAssertFalse(next.isEmpty)
        XCTAssertTrue(Set(page.map(\.id)).isDisjoint(with:next.map(\.id)))
        let saved = try await repo.examples(matching:"",ids:[sample.id.rawValue,page[0].id.rawValue],offset:0)
        XCTAssertEqual(saved.map(\.id),[sample.id,page[0].id])
        let wildcard = try await repo.examples(matching:"%' OR 1=1 --",ids:[],offset:0)
        XCTAssertTrue(wildcard.isEmpty)
    }

    func testExplicitSearchHistoryDoesNotDiscardSavedExamples() throws {
        var value = SearchLibrary()
        value.toggle("one")
        for n in 1...12 { value.remember("検索\(n)") }
        value.remember("  検索8 ")
        XCTAssertEqual(value.searches.count,10)
        XCTAssertEqual(value.searches.first,"検索8")
        XCTAssertEqual(Set(value.searches).count,10)
        value.searches = []
        let reopened = SearchLibrary.read(try JSONEncoder().encode(value))
        XCTAssertEqual(reopened.examples,["one"])
        XCTAssertEqual(reopened.searches,[])
        value.toggle("one"); XCTAssertTrue(value.examples.isEmpty)
    }
}

#if targetEnvironment(simulator)
import SwiftUI
import UIKit

extension XCTestCase {
    /// Host the real SwiftUI hierarchy without writing a QA route into the app.
    @MainActor
    func captureNative<Screen: View>(_ name: String, _ screen: Screen) async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive })
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene:scene)
        window.rootViewController = UIHostingController(rootView:screen.tint(StudyTheme.primary))
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await Task.sleep(for:.milliseconds(850))
        let image = UIGraphicsImageRenderer(bounds:window.bounds).image { _ in
            XCTAssertTrue(window.drawHierarchy(in:window.bounds,afterScreenUpdates:true))
        }
        let shot = XCTAttachment(image:image)
        shot.name = "Native05-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

extension LookupTests {
    @MainActor
    func testReviewPresentationPersistsRevealAndSchedulesExactlyOnce() async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at:folder) }
        let url = folder.appendingPathComponent("user.sqlite")
        let c = try content(), p = try progress(url)
        let services = AppContainer(content:c,progress:p,metadata:try await c.metadata())
        let rows = try await c.lookup("학교",offset:0)
        let id = try XCTUnwrap(rows.first { $0.reference.kind == .vocabulary }).reference.contentID
        let card = try await c.vocabularyCard(id:id)
        let version = services.metadata.contentVersion
        try await p.configureReviewContentVersion(version)
        let set = try await p.createVocabularySet(level:.intro,ids:[id])
        var round = try await p.beginVocabularySet(set.id,contentVersion:version,restart:false)
        for action: VocabularyAction in [.expose(revision:card.revision,contentVersion:version), .reveal, .decide(.known)] {
            round = try await p.updateVocabularySession(round.id,expectedRevision:round.revision,action:action)
        }
        let state = try await p.reviewState(for:id,skill:"vocabulary")
        let due = try XCTUnwrap(state).nextReviewAt
        let session = try await p.beginReview(now:due,limit:20)
        let routes = try await p.unfinishedRoutes()
        XCTAssertEqual(routes.first?.kind,"review")
        try await captureNative("08",NavigationStack { UnfinishedStudiesView(services:services,routes:routes) })
        let model = ReviewViewModel(services:services)
        await model.open()
        XCTAssertEqual(model.session?.id,session.id)
        XCTAssertEqual(model.session?.revealed,false)
        XCTAssertNotNil(model.card)
        try await captureNative("36",ReviewSessionView(services:services).environmentObject(KoreanAudioService()))
        await model.reveal(expectedID:id)
        let cold = try progress(url)
        let resumed = try await cold.reviewSession(session.id)
        XCTAssertTrue(resumed.revealed)
        try await captureNative("37",ReviewSessionView(services:services).environmentObject(KoreanAudioService()))
        await model.rate(.remembered,expectedID:id)
        await model.rate(.remembered,expectedID:id)
        let finished = try await cold.reviewSession(session.id)
        XCTAssertTrue(finished.completed)
        let after = try await cold.reviewState(for:id,skill:"vocabulary")
        XCTAssertEqual(after?.reviewCount,1)
        try await captureNative("38",ReviewSummaryPanel(services:services,session:finished,remaining:0))
    }

    @MainActor
    func testSelectedGrammarQuizDoesNotCountAsScheduledReview() async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at:folder) }
        let c = try content(), p = try progress(folder.appendingPathComponent("user.sqlite"))
        let services = AppContainer(content:c,progress:p,metadata:try await c.metadata())
        let rows = try await c.lookup("したい",offset:0)
        let id = try XCTUnwrap(rows.first { $0.reference.kind == .grammar }).reference.contentID
        let session = try await p.beginLookupPractice(ids:[id],kind:.grammar,now:Date())
        try await captureNative("39",GrammarReviewView(services:services,practiceID:session.id).environmentObject(KoreanAudioService()))
        let restored = try await p.reviewSession(session.id)
        XCTAssertTrue(restored.exposed)
        XCTAssertFalse(restored.completed)
        let state = try await p.reviewState(for:id,skill:"grammar")
        XCTAssertNil(state)
    }

    @MainActor
    func testMissingResourcesCanBeRetriedWithOriginalContent() async throws {
        do {
            _ = try await AppContainer.open(bundle:Bundle(for:LookupTests.self))
            XCTFail("The isolated test bundle must lack the app database")
        } catch {
            var requested = false
            let failure = StudyLoadFailure(message:LearningErrorMessage.message(for:error)) { requested = true }
            try await captureNative("58",failure)
            failure.retry()
            XCTAssertTrue(requested)
            let restored = try await content().metadata()
            XCTAssertGreaterThan(restored.contentVersion,0)
        }
    }
}
#endif
