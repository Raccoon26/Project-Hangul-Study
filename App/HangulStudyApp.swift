import SwiftUI

@main
@MainActor
struct HangulStudyApp: App {
    @AppStorage(StudyDisplay.appearance) private var appearance = "system"
    @AppStorage(StudyDisplay.text) private var text = "system"
    @StateObject private var model = AppModel()
    @StateObject private var preferences = LearningPreferencesStore()
    @StateObject private var audio = KoreanAudioService()
    @StateObject private var purchases: PurchaseService
    @StateObject private var ads: AdService
    init() {
        let purchases = PurchaseService()
        _purchases = StateObject(wrappedValue:purchases)
        _ads = StateObject(wrappedValue:AdService(purchases:purchases))
    }
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .dynamicTypeSize((text == "larger" ? DynamicTypeSize.xxLarge : text == "large" ? .xLarge : .xSmall)...(.accessibility5))
                .environmentObject(model)
                .environmentObject(audio).environmentObject(preferences)
                .environmentObject(purchases).environmentObject(ads)
                .tint(StudyTheme.primary)
                .task {
                    #if DEBUG && targetEnvironment(simulator)
                    // The hosted unit bundle installs its own SKTestSession.
                    // Opening a sandbox listener first binds the cold client
                    // to a different storefront for the life of the process.
                    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                        purchases.start()
                    }
                    #else
                    purchases.start()
                    #endif
                    await preferences.reconcile()
                }
                .onChange(of:phase) { if $0 == .active { Task { await preferences.reconcile() } } }
        }
    }
}
