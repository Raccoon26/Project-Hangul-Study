import SwiftUI

/// Shared production vocabulary presentation for passes and spaced review.
@MainActor
struct VocabularyCardContentView: View {
    let card: VocabularyCard
    let revealed: Bool
    var previewExample = false
    @Environment(\.dynamicTypeSize) private var textSize
    private var showDefinitionFirst: Bool { previewExample && textSize.isAccessibilitySize }
    @EnvironmentObject private var audio: KoreanAudioService
    @ScaledMetric(relativeTo: .largeTitle) private var wordSize: CGFloat = 46
    @AccessibilityFocusState private var wordFocused: Bool
    @AccessibilityFocusState private var meaningFocused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(spacing: 12) {
                Text(card.headword).font(.system(size: wordSize, weight: .semibold)).environment(\.locale, Locale(identifier: "ko-KR"))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityFocused($wordFocused).accessibilityAddTraits(.isHeader)
                Text(card.partOfSpeech).font(.subheadline).foregroundStyle(.secondary)
                if revealed && showDefinitionFirst, let first = card.meanings.first {
                    definition(first)
                }
                audioControls(card.audio, label: "単語を聞く")
            }.frame(maxWidth: .infinity).padding(.vertical, 12)
            if revealed {
                if let first = card.meanings.first {
                    if !showDefinitionFirst { definition(first) }
                    meaning(first, showText: false)
                }
                if card.meanings.count > 1 {
                    DisclosureGroup("ほかの意味") {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(Array(card.meanings.dropFirst())) { meaning($0) }
                        }.padding(.top, 12)
                    }
                }
                if let note = card.notes.first {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ポイント").font(.subheadline.weight(.semibold))
                        Text(note.text).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            } else if previewExample, let first = card.meanings.first, first.example != nil {
                exampleBlock(first, translated: false)
            } else {
                Text("意味を思い出してから、確認しましょう。")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
        }.onAppear {
            if revealed { meaningFocused = true } else { wordFocused = true }
        }.onChange(of:revealed) { visible in
            if visible { meaningFocused = true }
        }
    }
    private func definition(_ first: VocabularyMeaning) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("意味").font(.caption.bold()).foregroundStyle(StudyTheme.accent)
            Text(first.text).font(.title3.weight(.semibold))
                .fixedSize(horizontal:false,vertical:true)
                .accessibilityFocused($meaningFocused)
                .accessibilityIdentifier("card.firstMeaning")
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(StudyTheme.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder private func meaning(_ meaning: VocabularyMeaning, showText: Bool = true) -> some View {
        if showText { Text(meaning.text).font(.title2.weight(.medium)) }
        if let usage = meaning.usage { Text(usage).font(.subheadline).foregroundStyle(.secondary) }
        if let nuance = meaning.nuance { Text(nuance).font(.subheadline).foregroundStyle(.secondary) }
        exampleBlock(meaning, translated: true)
    }
    @ViewBuilder private func exampleBlock(_ meaning: VocabularyMeaning, translated: Bool) -> some View {
        if let example = meaning.example {
            VStack(alignment: .leading, spacing: 8) {
                Text(example.korean).environment(\.locale, Locale(identifier: "ko-KR")).font(.title3).fixedSize(horizontal: false, vertical: true)
                if translated { Text(example.japanese).foregroundStyle(.secondary) }
                if let request = meaning.exampleAudio { audioControls(request, label: "例文を聞く") }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .background(StudyTheme.pale, in: RoundedRectangle(cornerRadius: 8))
        }
    }
    @ViewBuilder private func audioControls(_ request: LearningAudio, label: String) -> some View {
        if audio.availability(for: request) == .available {
            LearningAudioControlRow { audioButtons(request, label:label) }
            Text(request.source == .systemTTS ? "システム音声" : "確認用の録音音声").font(.caption).foregroundStyle(.secondary)
        } else if let message = audio.availability(for: request).message {
            Text(message).font(.footnote).foregroundStyle(.secondary)
        }
        if let message = audio.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
    }
    @ViewBuilder private func audioButtons(_ request: LearningAudio, label: String) -> some View {
        Button { audio.play(request, speed: StudyDisplay.speed()) } label: {
            Label(label, systemImage: "speaker.wave.2").fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,minHeight:44)
        }.accessibilityLabel(label + "。通常の速さ")
        Button { audio.play(request,speed:.slow) } label: { Text("ゆっくり").fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,minHeight:44) }
            .accessibilityLabel(label + "。ゆっくり")
        Button { audio.stop() } label: { Text("停止").frame(maxWidth:.infinity,minHeight:44) }.disabled(!audio.isPlaying)
    }
}

/// Coordinates are fractions of the page so rotation and split view preserve
/// the learner's strokes. The scratchpad never submits a recall decision.
struct WritingPage {
    private(set) var strokes: [[CGPoint]] = []

    mutating func append(_ point: CGPoint, in bounds: CGSize, beginsStroke: Bool) {
        guard bounds.width > 0, bounds.height > 0, point.x.isFinite, point.y.isFinite else { return }
        let sample = CGPoint(x: min(1, max(0, point.x / bounds.width)),
                             y: min(1, max(0, point.y / bounds.height)))
        if beginsStroke || strokes.isEmpty { strokes.append([]) }
        if strokes.last?.last != sample { strokes[strokes.count - 1].append(sample) }
    }

    mutating func undo() { _ = strokes.popLast() }
    mutating func clear() { strokes.removeAll() }
}

struct HandwritingPractice: View {
    let word: String
    let request: LearningAudio?
    @EnvironmentObject private var audio: KoreanAudioService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page = WritingPage()
    @State private var tracing = true
    @State private var drawing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(word).font(.largeTitle.bold()).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    if let request {
                        if audio.availability(for: request) == .available {
                            Button { audio.play(request, speed: StudyDisplay.speed()) } label: {
                                Label("音を聞く", systemImage: "speaker.wave.2").frame(minHeight: 44)
                            }
                        } else if let note = audio.availability(for: request).message {
                            Text(note).font(.footnote)
                        }
                    }
                    if let message = audio.message { Text(message).font(.footnote) }
                    Toggle("お手本を表示", isOn: $tracing)
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                    layout {
                        surface
                        VStack(spacing: 10) {
                            Button { page.undo() } label: { Label("一画消す", systemImage: "arrow.uturn.backward") }
                                .disabled(page.strokes.isEmpty)
                            Button { page.clear() } label: { Label("すべて消す", systemImage: "trash") }
                                .disabled(page.strokes.isEmpty)
                        }
                        .buttonStyle(StudyActionStyle(primary: false))
                        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 128)
                    }
                    Text("指で文字をなぞるか、お手本を隠して書きましょう。採点はありません。閉じると筆跡は消えます。")
                        .font(.subheadline).foregroundStyle(StudyTheme.ink)
                }
                .padding(18).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .navigationTitle("書いて覚える").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("確認") { dismiss() }
                    .buttonStyle(StudyActionStyle()).padding(16)
                    .background(Color(uiColor: .systemBackground))
            }
        }
        .onDisappear { audio.stop() }
        .onChange(of: phase) { if $0 != .active { audio.stop(); drawing = false } }
    }

    private var surface: some View {
        GeometryReader { proxy in
            ZStack {
                if tracing {
                    Text(word).font(.system(size: 72, weight: .medium)).minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center).padding(6).foregroundStyle(StudyTheme.border)
                }
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    var guides = Path()
                    guides.move(to: CGPoint(x: 0, y: center.y))
                    guides.addLine(to: CGPoint(x: size.width, y: center.y))
                    guides.move(to: CGPoint(x: center.x, y: 0))
                    guides.addLine(to: CGPoint(x: center.x, y: size.height))
                    context.stroke(guides, with: .color(StudyTheme.secondary), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                    for stroke in page.strokes {
                        var line = Path()
                        for (i, point) in stroke.enumerated() {
                            let p = CGPoint(x: point.x * size.width, y: point.y * size.height)
                            if i == 0 { line.move(to: p) }
                            line.addLine(to: p)
                        }
                        context.stroke(line, with: .color(StudyTheme.ink),
                                       style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            .background(StudyTheme.pale)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudyTheme.secondary))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                page.append(event.location, in: proxy.size, beginsStroke: !drawing)
                drawing = true
            }.onEnded { _ in drawing = false })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("手書き練習欄。指で文字を書けます。")
            .accessibilityValue("\(page.strokes.count)画")
            .accessibilityAddTraits(.allowsDirectInteraction)
            .accessibilityIdentifier("writing.pad")
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
