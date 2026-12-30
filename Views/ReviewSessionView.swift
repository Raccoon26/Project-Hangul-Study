import SwiftUI

@MainActor
struct ReviewSessionView: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private var inlineActions: Bool {
        textSize.isAccessibilitySize && model.session?.completed == true
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var audio: KoreanAudioService
    private let services: AppContainer
    @StateObject private var model: ReviewViewModel
    init(services: AppContainer, practiceID: UUID? = nil, sessionLimit: Int = 20) { self.services = services; _model = StateObject(wrappedValue: ReviewViewModel(services: services, practiceID:practiceID, sessionLimit:sessionLimit)) }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { audio.stop(); dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("復習を閉じる。保存した位置から再開できます").disabled(model.busy)
                Text(model.practiceID == nil ? "今日の復習" : "選んだ単語の練習").font(.subheadline.weight(.medium))
                Spacer(minLength: 0)
                if let session = model.session {
                    Text("\(min(session.processedCount + 1, session.ids.count)) / \(session.ids.count)").font(.caption).monospacedDigit()
                }
            }.padding(.horizontal, 12).padding(.vertical, 8)
            if let session = model.session, !session.completed {
                ProgressView(value: Double(session.processedCount), total: Double(session.ids.count))
                    .padding(.horizontal, 24).accessibilityLabel("この復習の進み具合")
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if model.nothingDue {
                            Text("今の復習はありません").font(.title2.weight(.semibold))
                            Text("予定日になった単語は、ここに表示されます。").foregroundStyle(.secondary)
                        } else if let session = model.session, session.completed {
                            ReviewSummaryPanel(services:services,session:session,remaining:model.remainingDue).id(session.id)
                        } else if let card = model.card, let session = model.session {
                            Text(session.revealed ? "意味を確認して、思い出せたか選びましょう。" : "意味を思い出しましょう。")
                                .font(.subheadline.weight(.medium)).foregroundStyle(StudyTheme.dark)
                            VocabularyCardContentView(card: card, revealed: session.revealed).id(card.id)
                        } else if model.busy { ProgressView("読み込み中") }
                        if let error = model.errorMessage {
                            StudyRecovery(icon:"book.closed",title:model.unavailableID == nil ? "記録を読み込めません" : "教材を利用できません",message:error) {
                                Button("記録を読み直す") { Task { await model.reload() } }
                                    .buttonStyle(StudyActionStyle(primary:false)).disabled(model.busy)
                                if let id = model.unavailableID {
                                    StudyLabel(text:"学習済みにはせず、記録と復習予定を残します。教材が更新されたら、もう一度確認できます。",style:.footnote)
                                    Button("この教材を保留して続ける") { audio.stop(); Task { await model.deferUnavailable(expectedID:id) } }
                                        .buttonStyle(StudyActionStyle()).disabled(model.busy)
                                }
                            }
                        }
                        if inlineActions { actions }
                    }.frame(maxWidth: 600, alignment: .leading).padding(24).frame(maxWidth: .infinity).id("review-top")
                }.onChange(of: model.session?.currentID) { _ in proxy.scrollTo("review-top", anchor: .top) }
            }
        }.background(Color(uiColor: .systemBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !inlineActions { actions }
            }
            .interactiveDismissDisabled(model.busy)
            .task { await model.open() }
            .onDisappear { audio.stop() }
            .onChange(of: scenePhase) { if $0 != .active { audio.stop() } }
            .onChange(of: model.session?.currentID) { _ in audio.stop() }
    }
    private var actions: some View {
        VStack(spacing: 0) {
            Divider()
            Group {
                if model.errorMessage == nil {
                    if model.nothingDue || model.session?.completed == true {
                        Button {
                            audio.stop()
                            if !model.nothingDue && model.remainingDue > 0 { Task { await model.open() } }
                            else { dismiss() }
                        } label: {
                            Text(!model.nothingDue && model.remainingDue > 0 ? "次の復習へ" : "学習一覧へ").frame(maxWidth: .infinity, minHeight: 28)
                        }.buttonStyle(StudyActionStyle())
                    } else if let session = model.session, model.card != nil {
                        if session.revealed {
                            RecallRatings(practice: session.isPractice) { rating in
                                audio.stop()
                                Task { await model.rate(rating,expectedID:session.currentID) }
                            }
                        } else {
                            Button { audio.stop(); Task { await model.reveal(expectedID:session.currentID) } } label: {
                                Text("意味を見る")
                            }.buttonStyle(StudyActionStyle())
                        }
                    }
                }
            }.controlSize(.large).disabled(model.busy).frame(maxWidth: 600).padding(16)
        }.frame(maxWidth: .infinity).background(Color(uiColor: .systemBackground))
    }
}

struct RecallRatings: View {
    let practice: Bool
    var canRemember = true
    let choose: (ReviewRating) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            ForEach(ReviewRating.allCases,id:\.self) { rating in
                Button(rating.title) { choose(rating) }
                    .buttonStyle(StudyActionStyle(primary: rating == .remembered))
                    .disabled(rating == .remembered && !canRemember)
                    .accessibilityHint(practice ? "今回の自主練習です。復習予定は変更しません。" : rating.hint)
            }
        }
        .padding(.vertical,8)
    }
}

@MainActor
struct ReviewSummaryPanel: View {
    let services: AppContainer
    let session: ReviewSession
    let remaining: Int
    @State private var report: ReviewResults?
    @State private var practice: LookupPractice?
    @State private var error: String?
    @State private var preparing = false

    private var kind: LookupKind { session.skill == "grammar" ? .grammar : .vocabulary }
    private var values: [(String,String)] {
        var rows = [("確認した項目","\(session.completedCount)項目")]
        if let report {
            rows.append(("覚えた","\(report.remembered)項目"))
            rows.append(("もう一度確認","\(report.again.count)項目"))
            if let date = report.earliest {
                rows.append(("今回の次回予定（最短）",date.formatted(date:.abbreviated,time:.shortened)))
            }
        }
        if session.deferredCount > 0 { rows.append(("教材の保留","\(session.deferredCount)項目")) }
        if !session.isPractice { rows.append(("残りの復習","\(remaining)項目")) }
        return rows
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            StudyResult(title:session.isPractice ? "練習完了" : "復習完了",
                detail:session.isPractice ? "練習結果を保存しました。復習予定は変更していません。" : "次の復習予定を保存しました。",
                rows:values)
            if session.deferredCount > 0 && session.skill == "vocabulary" { Text("保留した項目は学習済みにせず、教材の更新後に再確認します。") }
            if let report, !report.again.isEmpty {
                Button("難しかった項目だけ練習 · \(min(20,report.again.count))項目") {
                    guard !preparing else { return }
                    preparing = true
                    Task {
                        defer { preparing = false }
                        do {
                            let next = try await services.progress.beginLookupPractice(ids:Array(report.again.prefix(20)),kind:kind,now:Date())
                            practice = LookupPractice(id:next.id,kind:kind)
                        } catch { self.error = "同じ種類の練習を途中で閉じた場合は、復習一覧からその練習を再開してください。" }
                    }
                }.buttonStyle(StudyActionStyle(primary:false)).disabled(preparing)
                Text("「難しい」「もう少し」の項目を自主練習します。復習予定はそのままです。").font(.footnote)
            }
            if let error { Text(error); Button("結果を読み直す") { Task { await fetch() } } }
        }
        .task { await fetch() }
        .fullScreenCover(item:$practice) { p in
            if p.kind == .vocabulary { ReviewSessionView(services:services,practiceID:p.id) }
            else { GrammarReviewView(services:services,practiceID:p.id) }
        }
    }
    private func fetch() async {
        do { report = try await services.progress.reviewResults(session.id); error = nil }
        catch { self.error = LearningErrorMessage.message(for:error) }
    }
}
