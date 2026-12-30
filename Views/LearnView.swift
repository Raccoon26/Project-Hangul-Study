import SwiftUI

@MainActor
struct LearnView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var preferences: LearningPreferencesStore
    @State private var shortReview = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var profile: CurriculumProfile?
    @State private var unfinished: [CurriculumRoute] = []
    @State private var launch: CurriculumRoute?
    @State private var error: String?
    @State private var loaded = false
    private var due: Int { model.reviews.due + model.grammarReviews.due + model.listeningDue }
    @State private var streak: Int?
    @Environment(\.dynamicTypeSize) private var typeSize
    private var level: LearningLevel { profile?.level ?? .hangul }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("こんにちは").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text("今日も韓国語を\n学習しましょう。").font(.headline).lineSpacing(5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 68)
                .background(alignment: .bottom) { HomeWave().frame(height: 102) }
                .background(StudyTheme.pale)

                if let services = model.container {
                    VStack(spacing: 0) {
                        if let resume = unfinished.first {
                            Button { launch = resume } label: {
                                HomeRow(icon: "play.fill", title: "学習を続ける", detail: resume.title)
                            }
                        } else if due > 0 || model.reviews.hasActiveSession || model.grammarReviews.hasActiveSession || model.listeningReviewActive {
                            NavigationLink { CurriculumReviewView(services: services) } label: {
                                HomeRow(icon: "play.fill", title: "学習を続ける", detail: "今日の復習")
                            }
                        } else {
                            NavigationLink { CurriculumLevelView(services: services, level: level) } label: {
                                HomeRow(icon: "play.fill", title: "学習を始める", detail: level.japaneseName)
                            }.disabled(!loaded)
                        }
                        Divider()
                        NavigationLink { CurriculumReviewView(services: services) } label: {
                            HomeRow(icon: "calendar", title: "今日の復習", value: "\(due)項目")
                        }
                        Divider()
                        NavigationLink { RecordsView() } label: {
                            HomeRow(icon: "flame.fill", title: "連続学習", value: streak.map { "\($0)日" } ?? "—")
                        }
                    }
                    .buttonStyle(.plain)
                    .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudyTheme.border))
                    .padding(.horizontal, 16).padding(.top, -20)

                    if model.reviews.due > 0 || model.reviews.hasActiveSession {
                        Button(model.reviews.hasActiveSession ? "短く復習 · 保存した続きから" : "短く復習 · \(preferences.value.amount.count)語") {
                            shortReview = true
                        }.frame(minHeight: 44)
                    }
                    let shortcutLayout = typeSize >= .xLarge
                        ? AnyLayout(VStackLayout(spacing: 4))
                        : AnyLayout(HStackLayout(spacing: 12))
                    shortcutLayout { shortcuts(services) }
                        .buttonStyle(HomeShortcutStyle())
                        .tint(StudyTheme.dark).padding(.horizontal, 12).padding(.vertical, 8)
                }
                if let error {
                    Text(error)
                    Button("読み直す") { Task { await refresh() } }.frame(minHeight: 44)
                }
            }.foregroundStyle(StudyTheme.ink)
        }.background(StudyTheme.pale.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text("Hangul Study").font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(StudyTheme.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    NavigationLink { SettingsView() } label: {
                        Image(systemName: "gearshape").font(.title3).frame(width: 44, height: 44)
                    }.accessibilityLabel("設定")
                }.padding(.horizontal, 18).padding(.vertical, 4)
                Divider()
            }.background(Color(uiColor: .systemBackground))
        }
            .task { await refresh() }
            .fullScreenCover(isPresented:$shortReview,onDismiss:{Task { await refresh() }}) {
                if let services = model.container { ReviewSessionView(services:services,sessionLimit:preferences.value.amount.count) }
            }
            .onChange(of:scenePhase) { if $0 == .active { Task { await refresh() } } }
            .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in Task { await refresh() } }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)) { _ in Task { await refresh() } }
            .fullScreenCover(item:$launch,onDismiss:{Task { await refresh() }}) { route in
                if let services = model.container { CurriculumResumeView(services:services,route:route) }
            }
    }
    @ViewBuilder private func shortcuts(_ services: AppContainer) -> some View {
        if !unfinished.isEmpty {
            NavigationLink("途中の学習一覧") {
                UnfinishedStudiesView(services:services,routes:unfinished)
            }
            .font(.subheadline).frame(minHeight:44).fixedSize(horizontal:false,vertical:true)
        }
        NavigationLink("学習コース") { CurriculumView(services: services) }
            .font(.subheadline).frame(minHeight: 44).fixedSize(horizontal: false, vertical: true)
        NavigationLink("開始位置・レベル診断") { PlacementView(services: services) }
            .font(.subheadline).frame(minHeight: 44).fixedSize(horizontal: false, vertical: true)
        NavigationLink("維持学習") { MaintenanceView(services: services) }
            .font(.subheadline).frame(minHeight: 44).fixedSize(horizontal: false, vertical: true)
    }

    private func refresh() async {
        await model.refreshSummary()
        guard let services = model.container else { return }
        do {
            profile = try await services.progress.curriculumProfile()
            unfinished = try await services.progress.unfinishedRoutes()
            streak = try await services.progress.statistics(now: Date(), timeZone: .current).consecutiveDays
            loaded = true; error = nil
        } catch { self.error = LearningErrorMessage.message(for: error) }
    }
}

private struct HomeShortcutStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(StudyTheme.dark)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct HomeRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let icon: String
    let title: String
    var detail: String? = nil
    var value: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2)
                .foregroundStyle(icon == "flame.fill" ? Color.orange : StudyTheme.primary)
                .frame(width: 32).accessibilityHidden(true)
            let layout = textSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    StudyLabel(text: title, style: .headline)
                    if let detail {
                        StudyLabel(text: detail, style: .subheadline, color: StudyTheme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    StudyLabel(text:value,style:.headline,color:StudyTheme.ink)
                        .fixedSize(horizontal:!textSize.isAccessibilitySize,vertical:true)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true)
        }.padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 76)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

private struct HomeWave: View {
    var body: some View {
        Canvas { context, size in
            let width = size.width
            for (index, opacity) in [0.18, 0.24, 0.32].enumerated() {
                var wave = Path()
                let y = CGFloat(index) * 16
                wave.move(to: CGPoint(x: 0, y: 40 + y))
                wave.addCurve(to: CGPoint(x: width, y: y),
                              control1: CGPoint(x: width * 0.35, y: 8 + y),
                              control2: CGPoint(x: width * 0.56, y: 112 - y))
                wave.addLine(to: CGPoint(x: width, y: size.height))
                wave.addLine(to: CGPoint(x: 0, y: size.height))
                wave.closeSubpath()
                context.fill(wave, with: .color(StudyTheme.accent.opacity(opacity)))
            }
        }.accessibilityHidden(true)
    }
}
