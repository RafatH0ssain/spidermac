import Foundation
import StoreKit
import SpiderCore

/// StoreKit 2 manager for the one-time $2.99 SpiderMac Pro non-consumable IAP.
@MainActor
final class ProStoreManager: ObservableObject {
    @Published private(set) var isPro: Bool = false
    /// Nil until the App Store answers, so the wrong price or currency is never shown.
    @Published private(set) var displayPrice: String?
    @Published private(set) var isPurchasing: Bool = false
    @Published private(set) var isRestoring: Bool = false
    @Published var statusMessage: String? = nil

    var onEntitlementChanged: ((Bool) -> Void)?

    private var product: Product?
    private var updatesTask: Task<Void, Never>?
    private let previewProOverride: Bool
    /// Goes up with every purchase or refund, so a slower check that began before it cannot undo it.
    private var changes = 0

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

    func loadProduct() async {
        guard product == nil else { return }
        do {
            let products = try await Product.products(for: [ProEntitlements.productID])
            if let found = products.first {
                self.product = found
                self.displayPrice = found.displayPrice
            }
        } catch {
            // Offline or unsigned build. The upgrade window tries again when it opens.
        }
    }

    /// `refunded` is a transaction StoreKit has just reported as refunded.
    func refreshEntitlements(refunded: UInt64? = nil) async {
        if previewProOverride {
            setPro(true)
            return
        }
        func unlocksPro(_ result: VerificationResult<Transaction>) -> Bool {
            guard case .verified(let tx) = result else { return false }
            return tx.productID == ProEntitlements.productID && tx.revocationDate == nil && tx.id != refunded
        }
        let before = changes
        for await result in Transaction.currentEntitlements where unlocksPro(result) {
            if changes == before { setPro(true) }
            return
        }
        // StoreKit sometimes leaves a paid purchase out of currentEntitlements, so ask for it by name too.
        let latest = await Transaction.latest(for: ProEntitlements.productID)
        if changes == before { setPro(latest.map(unlocksPro) ?? false) }
    }

    func purchase() async {
        guard !isPurchasing else { return }
        statusMessage = nil
        isPurchasing = true
        defer { isPurchasing = false }

        await loadProduct()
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
                    changes += 1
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
        } catch StoreKitError.networkError {
            statusMessage = "Unable to reach the App Store. Please check your connection and try again."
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
            // The sync can fail while the purchase is already on this Mac.
            await refreshEntitlements()
            if isPro {
                statusMessage = "Purchases restored!"
            } else if case StoreKitError.userCancelled = error {
                statusMessage = nil
            } else {
                statusMessage = "Restore failed: \(error.localizedDescription)"
            }
        }
    }

    private func startListeningForTransactions() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let tx) = result,
                   tx.productID == ProEntitlements.productID {
                    self.changes += 1
                    await tx.finish()
                    // Go by the transaction itself. StoreKit's lists can take a moment to catch up with it.
                    if tx.revocationDate == nil {
                        self.setPro(true)
                    } else {
                        await self.refreshEntitlements(refunded: tx.id)
                    }
                    if self.isPro { self.statusMessage = nil }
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
