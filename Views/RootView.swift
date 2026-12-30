import SwiftUI

@MainActor
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(StudyDisplay.start) private var start = 0
    @State private var tab = 0
    @State private var started = false
    var body: some View {
        Group {
            if let services = model.container {
                TabView(selection:$tab) {
                    NavigationStack { LearnView() }
                        .tabItem { Label("ホーム", systemImage: "house.fill") }.tag(0)
                    NavigationStack { CurriculumView(services: services) }
                        .tabItem { Label("学習", systemImage: "book") }.tag(1)
                    NavigationStack { CurriculumReviewView(services: services) }
                        .tabItem { Label("復習", systemImage: "arrow.triangle.2.circlepath") }.tag(2)
                    NavigationStack { LookupView() }
                        .tabItem { Label("検索", systemImage: "magnifyingglass") }.tag(3)
                    NavigationStack { RecordsView() }
                        .tabItem { Label("記録", systemImage: "chart.bar.fill") }.tag(4)
                }
                .onAppear {
                    if !started { tab = (0...4).contains(start) ? start : 0; started = true }
                }
                .tint(StudyTheme.primary)
                .environment(\.defaultMinListRowHeight, 44)
                .environment(\.defaultMinListHeaderHeight, 24)
                .navigationBarTitleDisplayMode(.inline)
                .listStyle(.plain)
                .buttonBorderShape(.roundedRectangle(radius: 10))
                .alert("確認", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
                    Button("閉じる", role: .cancel) { model.errorMessage = nil }
                } message: { Text(model.errorMessage ?? "") }
            } else if let error = model.errorMessage {
                StudyLoadFailure(message:error) { Task { await model.open() } }
            } else {
                ProgressView("読み込み中")
            }
        }.task { await model.open() }
    }
}

@MainActor
struct FixtureNotice: View {
    var body: some View {
        Label("開発用サンプルです。学習教材の完成版ではありません", systemImage: "info.circle")
            .font(.footnote).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Measured text for Japanese labels next to a changing value. UIKit's
/// preferred font includes the fallback glyphs when computing each line box.
struct StudyLabel: UIViewRepresentable {
    let text: String
    var style: UIFont.TextStyle = .body
    var color: Color = .primary
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        label.text = text
        label.textColor = UIColor(color)
        label.font = UIFont.preferredFont(forTextStyle: style, compatibleWith: label.traitCollection)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: min(width, ceil(size.width)), height: ceil(size.height))
    }
}

struct StudyNavigationLabel: View {
    let title: String

    var body: some View {
        HStack {
            StudyLabel(text: title)
            Spacer(minLength: 4)
            Image(systemName: "chevron.forward").accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A bounded group of rows. Unlike a reusable list cell, each label has its
/// own intrinsic height as the user changes the system text size.
struct StudyColumn<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) { content() }
                    .padding(16)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            .clipped()
            Divider()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .foregroundStyle(Color.primary)
    }
}

struct StudySection<Content: View>: View {
    private let heading: String?
    private let content: Content

    init(_ heading: String? = nil, @ViewBuilder content: () -> Content) {
        self.heading = heading
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let heading {
                StudyLabel(text: heading, style: .headline)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

extension View {
    /// Let system list links wrap and grow instead of keeping a single-line row.
    func learningRow() -> some View {
        font(.body).lineLimit(nil).fixedSize(horizontal:false,vertical:true)
    }
}

/// Keep audio actions in the same positions when playback starts or stops.
/// The vertical arrangement follows the learner's text size, not playback state.
struct LearningAudioControlRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content: () -> Content
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment:.leading,spacing:8))
            : AnyLayout(HStackLayout(alignment:.center,spacing:12))
        layout { content() }
            .font(.body).buttonStyle(.bordered).labelStyle(.titleAndIcon)
            .frame(maxWidth:600,alignment:.leading)
    }
}

enum StudyTheme {
    static let ink = adaptive(0x101E2E, 0xEDF5FC)
    static let secondary = adaptive(0x66717C, 0xB2BFCC)
    static let primary = adaptive(0x17678E, 0x83CDF4)
    static let dark = adaptive(0x175B80, 0x94D6FA)
    static let accent = adaptive(0x087D91, 0x58D4DC)
    static let border = adaptive(0xE0E6EB, 0x384858)
    static let pale = adaptive(0xF4F8FB, 0x172635)

    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

struct StudyProgress: View {
    let completed: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            StudyLabel(text: "進み具合   \(completed) / \(total)", style: .subheadline)
            ProgressView(value: Double(completed), total: Double(max(1, total)))
                .tint(StudyTheme.primary)
                .padding(.vertical, 8)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("進み具合")
        .accessibilityValue("\(completed) / \(total)")
    }
}

// Shared controls for the lesson, grammar and Korean input screens.
struct StudyActionStyle: ButtonStyle {
    var primary = true
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 49)
            .foregroundStyle(!enabled ? StudyTheme.secondary : primary ? (scheme == .dark ? Color.black : .white) : StudyTheme.primary)
            .background(enabled && primary ? StudyTheme.primary : StudyTheme.pale, in: shape)
            .overlay(shape.stroke(enabled ? StudyTheme.primary : StudyTheme.border, lineWidth: 1))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct StudyFormula: View {
    let content: String

    var body: some View {
        Text(content)
            .font(.title2.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10).padding(.vertical, 20)
            .background(StudyTheme.pale, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudyTheme.border))
    }
}

struct StudyFeedback<Explanation: View>: View {
    let correct: Bool
    let title: String
    @ViewBuilder let explanation: () -> Explanation

    var body: some View {
        let tone = correct ? StudyTheme.accent : StudyTheme.ink
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: correct ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill")
                .font(.headline).accessibilityAddTraits(.isHeader)
            explanation()
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(tone.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .leading) { Rectangle().fill(tone).frame(width: 3) }
    }
}

struct StudyResult: View {
    let title: String
    let detail: String
    let rows: [(String, String)]
    var finished = true

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: finished ? "checkmark.circle" : "arrow.triangle.2.circlepath")
                .font(.largeTitle).foregroundStyle(StudyTheme.primary).accessibilityHidden(true)
            Text(title).font(.title.bold()).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(detail).foregroundStyle(StudyTheme.ink).multilineTextAlignment(.center)
            VStack(spacing: 14) {
                ForEach(rows.indices, id: \.self) { i in
                    if i > 0 { Divider() }
                    LearningValueRow(rows[i].0, value: rows[i].1)
                }
            }
            .frame(maxWidth: .infinity).padding(16)
            .background(StudyTheme.pale, in: RoundedRectangle(cornerRadius: 8))
        }
        .padding(.top, 16)
    }
}

struct LearningTurnHeader: View {
    let title: String
    let progress: String
    let completed: Int
    let total: Int

    var body: some View {
        VStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack { Text(title).fixedSize(); Spacer(); Text(progress).fixedSize() }
                VStack(alignment: .leading, spacing: 6) { Text(title); Text(progress) }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline.weight(.medium)).monospacedDigit()
            ProgressView(value: Double(min(completed, total)), total: Double(max(total, 1)))
                .tint(StudyTheme.primary).accessibilityLabel("問題の進み具合").accessibilityValue(progress)
        }
    }
}

/// Recovery always keeps the item title, explanation and real action in one
/// reading order. No fixed-height alert or destructive reset at large text sizes.
struct StudyRecovery<Actions: View>: View {
    let icon: String
    let title: String
    let message: String
    @ViewBuilder let actions: () -> Actions
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Image(systemName:icon).font(.title).foregroundStyle(StudyTheme.primary)
                .accessibilityHidden(true)
            StudyLabel(text:title,style:.title2).accessibilityAddTraits(.isHeader)
            StudyLabel(text:message)
            actions()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct StudyLoadFailure: View {
    let message: String
    let retry: () -> Void
    var body: some View {
        StudyColumn {
            StudyRecovery(icon:"exclamationmark.circle",title:"データを開けませんでした",message:message) {
                Button("もう一度試す",action:retry)
                    .buttonStyle(StudyActionStyle())
                    .accessibilityHint("データを消さずに読み込み直します。")
            }
        }.accessibilityIdentifier("storage-error")
    }
}

struct UnavailableSoundNote: View {
    let message: String
    let requiresListening: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Label("音声を利用できません",systemImage:"speaker.slash").font(.headline)
            StudyLabel(text:message)
            StudyLabel(text:requiresListening
                ? "途中の記録は保存されています。音声が使えるようになってから、この問題を再開してください。"
                : "音声がなくても説明を読んで学習を続けられます。",style:.footnote)
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .accessibilityElement(children:.combine)
        .accessibilityIdentifier("audio-unavailable")
    }
}
