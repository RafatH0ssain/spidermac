import Foundation
import StoreKit
import SpiderCore

/// StoreKit 2 manager for the one-time $2.99 SpiderMac Pro non-consumable IAP.
@MainActor
final class ProStoreManager: ObservableObject {
    @Published private(set) var isPro: Bool = false
    @Published private(set) var displayPrice: String = ProEntitlements.fallbackDisplayPrice
    @Published private(set) var isPurchasing: Bool = false
    @Published private(set) var isRestoring: Bool = false
    @Published var statusMessage: String? = nil

    var onEntitlementChanged: ((Bool) -> Void)?
    var onInitialEntitlementResolved: ((Bool) -> Void)?
    private(set) var hasResolvedInitialEntitlement: Bool = false

    private var product: Product?
    private var updatesTask: Task<Void, Never>?
    private let previewProOverride: Bool

    init() {
        #if SPIDERMAC_LOCAL_PRO
        self.previewProOverride = true
        #elseif DEBUG
        self.previewProOverride = (ProcessInfo.processInfo.environment["SPIDERMAC_PREVIEW_PRO"] == "1")
        #else
        self.previewProOverride = false
        #endif
        if previewProOverride {
            self.isPro = true
        }
        startListeningForTransactions()
        Task { [weak self] in
            await self?.refreshProductsAndEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    func refreshProductsAndEntitlements() async {
        // Resolve local on-device StoreKit entitlements first so paid Pro users unlock instantly even offline.
        await refreshEntitlements()
        await loadProduct()
    }

    private func loadProduct() async {
        do {
            let products = try await Product.products(for: [ProEntitlements.productID])
            if let found = products.first {
                self.product = found
                self.displayPrice = found.displayPrice
            }
        } catch {
            // Offline or unsigned local dev build — keep fallback "$2.99" price cleanly.
        }
    }

    func refreshEntitlements() async {
        if previewProOverride {
            setPro(true)
            if !hasResolvedInitialEntitlement {
                hasResolvedInitialEntitlement = true
                onInitialEntitlementResolved?(isPro)
            }
            return
        }
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               tx.productID == ProEntitlements.productID,
               tx.revocationDate == nil {
                unlocked = true
                break
            }
        }
        setPro(unlocked)
        if !hasResolvedInitialEntitlement {
            hasResolvedInitialEntitlement = true
            onInitialEntitlementResolved?(isPro)
        }
    }

    func purchase() async {
        guard !isPurchasing else { return }
        statusMessage = nil
        isPurchasing = true
        defer { isPurchasing = false }

        if product == nil {
            await loadProduct()
        }
        guard let product else {
            #if DEBUG
            statusMessage = "StoreKit product unavailable in this unsigned debug build."
            #else
            statusMessage = "Unable to reach the App Store. Please check your connection and try again."
            #endif
            return
        }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let tx):
                    await tx.finish()
                    setPro(true)
                    statusMessage = "SpiderMac Pro unlocked!"
                case .unverified:
                    statusMessage = "Purchase could not be verified."
                }
            case .userCancelled:
                break
            case .pending:
                statusMessage = "Purchase is pending approval."
            @unknown default:
                break
            }
        } catch {
            statusMessage = "Purchase failed: \(error.localizedDescription)"
        }
    }

    func restorePurchases() async {
        guard !isRestoring else { return }
        statusMessage = nil
        isRestoring = true
        defer { isRestoring = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            statusMessage = isPro ? "Purchases restored!" : "No previous Pro purchase found."
        } catch {
            statusMessage = "Restore failed: \(error.localizedDescription)"
        }
    }

    private func startListeningForTransactions() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let tx) = result,
                   tx.productID == ProEntitlements.productID {
                    await tx.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }

    private func setPro(_ unlocked: Bool) {
        guard isPro != unlocked else { return }
        isPro = unlocked
        onEntitlementChanged?(unlocked)
    }
}
