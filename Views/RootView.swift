import SwiftUI

@MainActor
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Group {
            if let services = model.container {
                TabView {
                    NavigationStack { LearnView() }
                        .tabItem { Label("ホーム", systemImage: "house.fill") }
                    NavigationStack { CurriculumView(services: services) }
                        .tabItem { Label("学習", systemImage: "book") }
                    NavigationStack { CurriculumReviewView(services: services) }
                        .tabItem { Label("復習", systemImage: "arrow.triangle.2.circlepath") }
                    NavigationStack { LookupView() }
                        .tabItem { Label("検索", systemImage: "magnifyingglass") }
                    NavigationStack { RecordsView() }
                        .tabItem { Label("記録", systemImage: "chart.bar.fill") }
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
                VStack(spacing: 24) {
                    Image(systemName: "exclamationmark.circle").font(.largeTitle)
                    Text("データを開けませんでした").font(.headline)
                    Text(error).font(.body)
                    Button("もう一度試す") { Task { await model.open() } }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }.padding(24)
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
        ProgressView(value: Double(completed), total: Double(max(1, total)))
            .tint(StudyTheme.accent)
            .accessibilityValue("\(completed) / \(total)")
    }
}
