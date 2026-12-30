import SwiftUI
import StoreKit

@MainActor
struct RemoveAdsView: View {
    @EnvironmentObject private var purchases: PurchaseService
    @EnvironmentObject private var ads: AdService
    @Environment(\.scenePhase) private var phase
    var body: some View {
        StudyColumn {
            StudySection {
                Image(systemName:purchases.state.protectsPurchase ? "checkmark.circle" : "rectangle.slash")
                    .font(.largeTitle).foregroundStyle(StudyTheme.primary).accessibilityHidden(true)
                Text("広告を削除").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                StudyLabel(text:"買い切りの一度きりの購入です。すべての広告を削除します。学習内容や機能は無料でも同じように利用できます。")
                switch purchases.state {
                case .verified:
                    Label("広告削除済み", systemImage:"checkmark")
                case .offlineProtected:
                    StudyLabel(text:"以前確認した購入を保護しています。現在、広告は表示しません。購入状態は「購入を復元」から確認できます。")
                case .checking:
                    ProgressView("購入状態を確認中")
                    StudyLabel(text:"確認中も学習を続けられます。")
                case .free, .verificationFailed:
                    if purchases.state == .verificationFailed {
                        Label("購入状態を確認できません。購入済みの場合は下の「購入を復元」をお試しください。",systemImage:"exclamationmark.circle")
                    }
                    if let product = purchases.product {
                        Button("広告を削除 — \(product.displayPrice)") { Task { await purchases.purchase() } }
                            .buttonStyle(StudyActionStyle()).disabled(purchases.busy)
                    } else {
                        if purchases.loadingProduct {
                            ProgressView("価格を読み込んでいます")
                        } else {
                            Button("価格を読み込む") { Task { await purchases.loadProduct() } }
                                .buttonStyle(StudyActionStyle(primary:false)).disabled(purchases.busy)
                        }
                    }
                }
                if purchases.busy { ProgressView("App Storeで確認中です…") }
                Button("購入を復元") { Task { await purchases.restore() } }
                    .buttonStyle(StudyActionStyle(primary:false)).disabled(purchases.busy || purchases.loadingProduct)
                if let message = purchases.message {
                    StudyLabel(text:message).accessibilityIdentifier("purchase-status")
                }
            }
            if ads.configuration.enabled {
                StudySection("広告のプライバシー") {
                    Button("プライバシー設定を確認・変更") { Task { await ads.showPrivacyOptions() } }
                        .frame(minHeight:44).disabled(ads.privacyBusy || purchases.busy)
                    StudyLabel(text:"必要な同意を確認できない場合、広告は表示しません。学習機能には影響しません。")
                        .font(.footnote).foregroundStyle(.primary)
                    if let message = ads.privacyMessage { StudyLabel(text:message,style:.footnote) }
                }
            }
        }.navigationTitle("広告を削除").navigationBarTitleDisplayMode(.inline)
            .onDisappear { ads.cancelPrivacyPresentation() }
            .onChange(of:phase) { if $0 != .active { ads.cancelPrivacyPresentation() } }
            .task {
                if !purchases.state.protectsPurchase { await purchases.loadProduct() }
                if !purchases.state.protectsPurchase { await ads.updatePrivacyInformation() }
            }
    }
}
