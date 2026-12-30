import XCTest
import StoreKitTest
import StoreKit
import Security
@testable import HangulStudy

/// Runs only on macOS/Xcode with an iOS 17+ test destination. No real payment.
@available(iOS 17.0, *)
@MainActor
final class StoreKitPurchaseTests: XCTestCase {
    private struct FailedCache: PurchaseCacheStoring {
        func load() -> PurchaseCacheRead { .unavailable(errSecNotAvailable) }
        func write(_ value: VerifiedPurchaseCache?) -> OSStatus { errSecNotAvailable }
    }
    func testFirstCatalogResponseDistinguishesUnavailableProductAndTransportError() async {
        var requests: [[String]] = []
        let missing = PurchaseService(cache: FailedCache()) { ids in
            requests.append(ids)
            return []
        }
        await missing.loadProduct()
        XCTAssertEqual(requests, [[MonetizationConfiguration.productID]])
        XCTAssertNil(missing.product)
        XCTAssertFalse(missing.loadingProduct)
        XCTAssertTrue(missing.message?.contains("商品が見つかりません") == true)
        XCTAssertFalse(missing.state.permitsAds)

        let offline = PurchaseService(cache: FailedCache()) { ids in
            requests.append(ids)
            throw URLError(.notConnectedToInternet)
        }
        await offline.loadProduct()
        XCTAssertEqual(requests, Array(repeating: [MonetizationConfiguration.productID], count: 2))
        XCTAssertNil(offline.product)
        XCTAssertFalse(offline.loadingProduct)
        XCTAssertTrue(offline.message?.contains("接続を確認") == true)
        XCTAssertFalse(offline.state.permitsAds)
    }

    // A new Simulator initially has no local store configured for the host.
    // Establish the local server in a separate process before the purchase
    // client starts. No product request, purchase or restore occurs here.
    func testLocalStorefrontConfiguration() async throws {
        let session = try await localSession()
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    private func localSession() async throws -> SKTestSession {
        let url = try XCTUnwrap(Bundle(for:Self.self).url(forResource:"RemoveAds",withExtension:"storekit"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf:url)) as? [String:Any])
        let entries = try XCTUnwrap(catalog["products"] as? [[String:Any]])
        XCTAssertEqual(entries.count,1)
        XCTAssertEqual(entries.first?["productID"] as? String,MonetizationConfiguration.productID)
        XCTAssertEqual(entries.first?["type"] as? String,"NonConsumable")
        let store = try SKTestSession(contentsOf:url)
        store.resetToDefaultState()
        store.clearTransactions()
        // Configure the storefront before any service reads entitlements.
        // StoreKitTest and the app's StoreKit client live in separate processes.
        let settings = try XCTUnwrap(catalog["settings"] as? [String: Any])
        let expected = try XCTUnwrap(settings["_storefront"] as? String)
        XCTAssertEqual(expected,"JPN")
        let ready = expectation(description: "StoreKit client switched to the local configuration")
        let observe = Task {
            // Subscribe before changing the session, then check the current
            // value too. A warm client need not publish a redundant change.
            var changes = Storefront.updates.makeAsyncIterator()
            if await Storefront.current?.countryCode == expected {
                ready.fulfill()
                return
            }
            while let region = await changes.next() {
                if Task.isCancelled { return }
                if region.countryCode == expected {
                    ready.fulfill()
                    return
                }
            }
        }
        defer { observe.cancel() }
        store.storefront = expected
        XCTAssertEqual(store.storefront, expected)
        await fulfillment(of: [ready], timeout: 15)
        let storefront = await Storefront.current
        XCTAssertEqual(storefront?.countryCode, expected, "The app must see the local test storefront before its first catalog request")
        // Configure dialogs on the active local storefront, after its switch.
        store.disableDialogs = true
        XCTAssertTrue(store.disableDialogs)
        print("StoreKitTest: local storefront ready")
        return store
    }

    func testLocalNonConsumablePurchaseColdEntitlementAndRestore() async throws {
        let store = try await localSession()
        let unavailable = PurchaseService(cache:FailedCache())
        await unavailable.refresh()
        XCTAssertEqual(unavailable.state,.verificationFailed)
        XCTAssertFalse(unavailable.state.permitsAds)
        XCTAssertEqual(PurchaseCacheStore().write(nil),errSecSuccess,"Keychain cleanup must succeed in the signed Simulator host")
        defer { store.clearTransactions(); PurchaseCacheStore().write(nil) }
        let service = PurchaseService()
        service.start()
        await service.refresh(authoritativeSync:true)
        XCTAssertEqual(service.state,.free)
        await service.loadProduct()
        let product = try XCTUnwrap(service.product, service.message ?? "First StoreKit response contained no matching non-consumable")
        XCTAssertEqual(product.type,.nonConsumable)
        XCTAssertEqual(product.id,MonetizationConfiguration.productID)
        XCTAssertFalse(product.displayPrice.isEmpty)
        print("StoreKitTest: local catalog validated, beginning purchase")
        await service.purchase()
        XCTAssertEqual(service.state,.verified)
        XCTAssertFalse(service.state.permitsAds)
        XCTAssertFalse(service.busy)
        let saved = PurchaseCacheStore().load()
        if case .unavailable(let status) = saved { XCTFail("Keychain read failed: OSStatus \(status)") }
        XCTAssertNotNil(saved.value,"Verified purchase must survive a cold service instance")
        let cold = PurchaseService()
        XCTAssertEqual(cold.state,.offlineProtected)
        await cold.refresh()
        XCTAssertEqual(cold.state,.verified)
        print("StoreKitTest: verified entitlement after restart, beginning restore")
        await cold.restore()
        XCTAssertEqual(cold.state,.verified)
        #if targetEnvironment(simulator)
        try await captureNative("53",RemoveAdsView().environmentObject(cold).environmentObject(AdService(purchases:cold)))
        XCTAssertEqual(cold.state,.verified)
        #endif
        // A real locally verified transaction remains authoritative even when
        // persisting the offline cache fails. Restore must retain the warning.
        let unwritable = PurchaseService(cache:FailedCache())
        await unwritable.refresh()
        XCTAssertEqual(unwritable.state,.verified)
        XCTAssertFalse(unwritable.state.permitsAds)
        XCTAssertTrue(unwritable.message?.contains("保存できませんでした") == true)
        await unwritable.restore()
        XCTAssertEqual(unwritable.state,.verified)
        XCTAssertTrue(unwritable.message?.contains("保存できませんでした") == true)
    }
}

extension StoreKitPurchaseTests {
    func testCatalogExplicitRetryUsesLocalPriceAndNeverGrantsEntitlement() async throws {
        let session = try await localSession()
        var calls = 0
        let service = PurchaseService(cache:FailedCache()) { ids in
            calls += 1
            if calls == 1 { throw URLError(.notConnectedToInternet) }
            return try await Product.products(for:ids)
        }
        await service.loadProduct()
        XCTAssertEqual(calls,1)
        XCTAssertNil(service.product)
        XCTAssertNotNil(service.message)
        XCTAssertEqual(service.state,.verificationFailed)
        await service.loadProduct()
        let product = try XCTUnwrap(service.product)
        XCTAssertEqual(product.id,MonetizationConfiguration.productID)
        XCTAssertFalse(product.displayPrice.isEmpty)
        XCTAssertNil(service.message)
        XCTAssertFalse(service.loadingProduct)
        XCTAssertEqual(calls,2)
        XCTAssertTrue(session.allTransactions().isEmpty)
        XCTAssertFalse(service.state.permitsAds)
    }
}

extension StoreKitPurchaseTests {
    func testLocalCatalogCancellationPendingAndFailureKeepEntitlementUnchanged() async throws {
        let session = try await localSession()
        #if targetEnvironment(simulator)
        XCTAssertEqual(PurchaseCacheStore().write(nil),errSecSuccess)
        defer { session.clearTransactions(); PurchaseCacheStore().write(nil) }
        #endif
        let products = try await Product.products(for:[MonetizationConfiguration.productID])
        let product = try XCTUnwrap(products.first)
        for outcome in ["cancel","pending","error"] {
            let service = PurchaseService(placeOrder: { item in
                XCTAssertEqual(item.id,product.id)
                switch outcome {
                case "cancel": return .userCancelled
                case "pending": return .pending
                default: throw URLError(.cannotConnectToHost)
                }
            },fetchProducts:{ _ in [product] })
            await service.refresh(authoritativeSync:true)
            XCTAssertEqual(service.state,.free)
            await service.loadProduct()
            await service.purchase()
            XCTAssertFalse(service.state.protectsPurchase)
            XCTAssertFalse(service.busy)
            let text = try XCTUnwrap(service.message)
            XCTAssertTrue(text.contains(outcome == "cancel" ? "キャンセル" : outcome == "pending" ? "承認" : "完了できません"))
            XCTAssertTrue(session.allTransactions().isEmpty)
        }
    }
}
