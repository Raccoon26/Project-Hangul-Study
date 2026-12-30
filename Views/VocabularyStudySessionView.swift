import SwiftUI

@MainActor
struct VocabularyStudySessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var audio: KoreanAudioService
    @EnvironmentObject private var purchases: PurchaseService
    @EnvironmentObject private var ads: AdService
    @State private var openedAt = Date()
    @State private var activeSince = ProcessInfo.processInfo.systemUptime
    @State private var interrupted = false
    @State private var visible = false
    @StateObject private var model: VocabularyStudyViewModel
    init(services: AppContainer, set: VocabularyStudySet) {
        _model = StateObject(wrappedValue: VocabularyStudyViewModel(services: services, set: set))
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            if let state = model.session, !state.completed {
                StudyProgress(completed: state.position, total: state.order.count)
                    .padding(.horizontal, 24).accessibilityLabel("この周の進み具合")

            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if let state = model.session {
                            if state.completed { completion(state) }
                            else if state.needsNextRound { roundSummary(state) }
                            else if let card = model.card { VocabularyCardContentView(card: card, revealed: state.revealed, previewExample: true).id(card.id) }
                        }
                        if model.busy && model.card == nil { ProgressView("読み込み中") }
                        if let error = model.errorMessage {
                            Text(error).foregroundStyle(.secondary)
                            Button("記録を読み直す") { Task { await model.reload() } }
                                .buttonStyle(.bordered).controlSize(.large).disabled(model.busy)
                        }
                    }.frame(maxWidth: 600, alignment: .leading).padding(24)
                        .frame(maxWidth: .infinity).id("word-top")
                }.onChange(of: model.session?.revealed) { visible in
                    // The stable scroll target is already mounted when the
                    // definition replaces the preview, including after writing.
                    if visible == true { proxy.scrollTo("word-top",anchor:.top) }
                }.onChange(of: model.session?.currentID) { _ in
                    proxy.scrollTo("word-top", anchor: .top)
                }.onChange(of: model.session?.id) { _ in proxy.scrollTo("word-top", anchor: .top) }
            }
        }.background(Color(uiColor: .systemBackground))
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .interactiveDismissDisabled(model.busy)
            .task { visible = true; await model.open(); await ads.prepare() }
            .onDisappear { visible = false; interrupted = true; audio.stop() }
            .onChange(of: scenePhase) { if $0 != .active { interrupted = true; audio.stop() } }
            .onChange(of: model.session?.currentID) { _ in audio.stop() }
            .onChange(of: model.session?.id) { _ in
                activeSince = ProcessInfo.processInfo.systemUptime
                if model.session?.completed == false { Task { await ads.prepare() } }
            }
            .onChange(of:purchases.state) { state in
                if visible && state.permitsAds && model.session?.completed == false { Task { await ads.prepare() } }
            }
    }
    @State private var practicing = false
    private var header: some View {
        HStack(spacing: 12) {
            Button { audio.stop(); dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .accessibilityLabel("学習を閉じる。保存した位置から再開できます").disabled(model.busy)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.set.level.japaneseName + "単語 · 第\(model.set.number)セット").font(.subheadline.weight(.medium))
                if let state = model.session { Text("\(state.round)周目").font(.caption).foregroundStyle(.secondary) }
            }
            if let card = model.card, let state = model.session, !state.completed, state.currentID != nil {
                Button {
                    audio.stop()
                    practicing = true
                } label: {
                    Image(systemName: "pencil.line").frame(width: 44, height: 44)
                }
                .accessibilityLabel("書いて覚える")
                .disabled(model.busy)
                .sheet(isPresented: $practicing) {
                    HandwritingPractice(word: card.headword, request: card.audio)
                }
            }
            Spacer(minLength: 0)
            if let state = model.session, !state.completed {
                Text("\(min(state.position + 1, state.order.count)) / \(state.order.count)").font(.caption).monospacedDigit()
            }
        }.padding(.horizontal, 12).padding(.vertical, 8)
    }
    private func roundSummary(_ state: VocabularySession) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName:"arrow.triangle.2.circlepath").font(.largeTitle)
                .foregroundStyle(StudyTheme.primary).frame(maxWidth:.infinity).accessibilityHidden(true)
            Text("\(state.round)周目を終えました").font(.title.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment:.leading,spacing:14) {
                Text("覚えている  \(state.order.count - state.deferred.count)語").font(.headline)
                Divider()
                Text("まだ覚えていない  \(state.deferred.count)語").font(.title2.bold())
            }
            .monospacedDigit().frame(maxWidth:.infinity,alignment:.leading)
            .padding(16).background(StudyTheme.pale, in: RoundedRectangle(cornerRadius: 8))
            Text("「まだ覚えていない」を選んだ単語だけを、もう一度確認しましょう。").foregroundStyle(.secondary)
            if state.deferred.count == 1 {
                Text("最後の1語です。少し間を置いてから続けても大丈夫です。").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
    private func completion(_ state: VocabularySession) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(StudyTheme.accent).accessibilityHidden(true)
            Text("学習完了！").font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("\(state.round)周で\(state.vocabularyIDs.count)語を確認しました").font(.title2)
            Text("今回の確認は完了です。復習予定に登録しました。「今日の復習」でまた確認しましょう。").foregroundStyle(.secondary)
            if !model.hasNext { Text("収録中の単語はすべてセットに追加されています。").foregroundStyle(.secondary) }
            Button("もう一度見る") { audio.stop(); Task { await model.open(restart: true) } }
                .buttonStyle(.bordered).controlSize(.large).disabled(model.busy)
        }
    }
    private var actions: some View {
        VStack(spacing: 0) {
            Divider()
            VStack(spacing: 8) {
                if let state = model.session, model.errorMessage == nil {
                    if state.completed {
                        Button { audio.stop(); if model.hasNext { Task { await model.nextSet() } } else { dismiss() } } label: {
                            Text(model.hasNext ? "次のセットへ" : "学習一覧へ").frame(maxWidth: .infinity, minHeight: 28)
                        }.buttonStyle(.borderedProminent)
                    } else if state.needsNextRound {
                        Button { perform(.nextRound, revision:state.revision) } label: {
                            Text("\(state.round + 1)周目へ").frame(maxWidth: .infinity, minHeight: 32)
                        }.buttonStyle(.borderedProminent)
                    } else if model.card != nil {
                        if !state.revealed {
                            Button { perform(.reveal, revision: state.revision) } label: {
                                Text("意味を見る").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            }.buttonStyle(.plain).foregroundStyle(StudyTheme.dark)
                                .background(StudyTheme.pale, in: RoundedRectangle(cornerRadius: 8))
                                .padding(.bottom, 8)
                        }
                        Group {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 12) { decisionButtons(revision:state.revision) }
                                VStack(spacing: 10) { decisionButtons(revision:state.revision) }
                            }
                        }.disabled(!state.revealed)
                    }
                }
            }.buttonBorderShape(.roundedRectangle(radius: 10)).controlSize(.large).disabled(model.busy).frame(maxWidth: 600).padding(16)
        }.frame(maxWidth: .infinity).background(Color(uiColor: .systemBackground))
    }
    @ViewBuilder private func decisionButtons(revision: Int) -> some View {
        Button { perform(.decide(.known), revision: revision) } label: {
            Text("覚えている").frame(maxWidth: .infinity, minHeight: 48)
        }.buttonStyle(StudyDecisionStyle(filled: false))
            .accessibilityHint("この回読を通過し、長期復習に残します")
        Button { perform(.decide(.learn), revision: revision) } label: {
            Text("まだ覚えていない").frame(maxWidth: .infinity, minHeight: 48)
        }.buttonStyle(StudyDecisionStyle(filled: true))
            .accessibilityHint("次の周でもう一度確認します")
    }
    private func perform(_ action: VocabularyAction, revision: Int) {
        audio.stop()
        let previous = model.session
        Task {
            await model.act(action, expectedRevision:revision)
            guard visible, model.errorMessage == nil, let before = previous,
                  before.revision == revision, !before.completed,
                  let completed = model.session, completed.id == before.id,
                  completed.completed else { return }
            ads.completed(AdBoundary(sessionID:completed.id, uniqueItems:completed.vocabularyIDs.count,
                foregroundSeconds:ProcessInfo.processInfo.systemUptime - activeSince,
                resumed:interrupted || completed.startedAt < openedAt), stopAudio:audio.stop)
        }
    }
}

private struct StudyDecisionStyle: ButtonStyle {
    let filled: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.bold())
            .foregroundStyle(filled ? Color(uiColor: .systemBackground) : StudyTheme.dark)
            .background(filled ? StudyTheme.primary : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudyTheme.primary))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
    }
}
