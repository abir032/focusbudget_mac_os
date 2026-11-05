import Foundation
import StoreKit

/// Where "is Pro bought" comes from. StoreKit in the store build; a licence-key implementation can plug in later (spec 10.2).
@MainActor
protocol PurchaseProvider: AnyObject {
    var isPurchased: Bool { get }
    var displayPrice: String? { get }
    var onChange: (() -> Void)? { get set }
    func refresh() async
    func purchase() async -> PurchaseResult
    func restore() async
}

enum PurchaseResult: Equatable { case purchased, cancelled, pending, unavailable(String) }

@MainActor
final class StoreKitPurchaseProvider: PurchaseProvider {
    static let productID = "com.focusbudget.app.pro"
    private(set) var isPurchased = false
    private(set) var displayPrice: String?
    var onChange: (() -> Void)?
    private var product: Product?
    private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
    }

    deinit { updates?.cancel() }

    func refresh() async {
        // StoreKit 2 verifies the signed transaction on the Mac and caches it, so this works offline.
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil { owned = true }
        }
        if let p = try? await Product.products(for: [Self.productID]).first {
            product = p
            displayPrice = p.displayPrice
        }
        if owned != isPurchased { isPurchased = owned }
        onChange?()
    }

    func purchase() async -> PurchaseResult {
        if product == nil { await refresh() }
        guard let product else { return .unavailable("Purchases are not available in this build. Install Focus Budget from the Mac App Store to buy Pro.") }
        do {
            switch try await product.purchase() {
            case .success(let v):
                if case .verified(let t) = v { await t.finish(); await refresh(); return .purchased }
                return .unavailable("The purchase could not be verified.")
            case .userCancelled: return .cancelled
            case .pending: return .pending
            @unknown default: return .cancelled
            }
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    func restore() async {
        try? await AppStore.sync()
        await refresh()
    }
}

/// Used by `--demo` so every state can be seen without the App Store.
@MainActor
final class SimulatedPurchaseProvider: PurchaseProvider {
    var isPurchased = false
    var displayPrice: String? = "$39.00"
    var onChange: (() -> Void)?
    func refresh() async {}
    func purchase() async -> PurchaseResult { isPurchased = true; onChange?(); return .purchased }
    func restore() async {}
}
