import Foundation
import Combine
import StoreKit

@MainActor
final class PurchaseManager: ObservableObject {
    var objectWillChange = ObservableObjectPublisher()
    
    static let shared = PurchaseManager()

    @Published private(set) var premiumProduct: Product?
    @Published private(set) var isPurchased: Bool = false
    @Published var lastError: String?

    private var updatesTask: Task<Void, Never>?

    private init() {
        print("[PurchaseManager] Initialized")
    }

    func configure(productID: String) async {
        print("[PurchaseManager] Configuring with product ID: \(productID)")
        await loadProducts(productIDs: [productID])
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            await self?.listenForTransactions()
        }
        // Also check current entitlements at launch
        await refreshEntitlements()
        print("[PurchaseManager] Configuration complete. Product loaded: \(premiumProduct != nil)")
    }

    func loadProducts(productIDs: [String]) async {
        print("[PurchaseManager] Loading products: \(productIDs)")
        do {
            let products = try await Product.products(for: productIDs)
            print("[PurchaseManager] ✅ Successfully loaded \(products.count) products")
            for product in products {
                print("[PurchaseManager]   - \(product.id): \(product.displayName) - \(product.displayPrice)")
            }
            self.premiumProduct = products.first
            self.lastError = nil
        } catch {
            print("[PurchaseManager] ❌ Failed to load products: \(error)")
            self.lastError = error.localizedDescription
        }
    }

    func purchasePremium() async throws {
        guard let product = premiumProduct else {
            throw NSError(domain: "Purchase", code: -1, userInfo: [NSLocalizedDescriptionKey: "Product not loaded. Please try again in a moment."])
        }

        print("[PurchaseManager] Starting purchase for product: \(product.id)")

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                print("[PurchaseManager] Purchase successful, verifying transaction...")
                do {
                    let transaction = try checkVerified(verification)
                    print("[PurchaseManager] ✅ Transaction verified: \(transaction.id)")
                    await transaction.finish()
                    await refreshEntitlements()
                    print("[PurchaseManager] Transaction finished and entitlements refreshed")
                } catch {
                    // Verification can fail in certain App Review/TestFlight edge cases.
                    print("[PurchaseManager] ❌ Transaction verification error: \(error)")
                    // Attempt a defensive entitlement refresh before surfacing the error.
                    await refreshEntitlements()
                    // Provide a friendlier error back to UI while preserving original cause in logs.
                    throw NSError(
                        domain: "Purchase",
                        code: -2,
                        userInfo: [
                            NSLocalizedDescriptionKey: "We couldn't verify your purchase right now. Please try Restore Purchases or try again shortly.",
                            NSLocalizedFailureReasonErrorKey: error.localizedDescription
                        ]
                    )
                }

            case .userCancelled:
                print("[PurchaseManager] Purchase cancelled by user")
                throw NSError(domain: "Purchase", code: -3, userInfo: [NSLocalizedDescriptionKey: "Purchase was cancelled"])

            case .pending:
                // Family approval or other pending state. Refresh entitlements so UI can reflect state later.
                print("[PurchaseManager] Purchase is pending approval. Refreshing entitlements defensively.")
                await refreshEntitlements()
                throw NSError(
                    domain: "Purchase",
                    code: -4,
                    userInfo: [NSLocalizedDescriptionKey: "Purchase is pending approval. We'll unlock premium once it's approved."]
                )

            @unknown default:
                print("[PurchaseManager] Unknown purchase result. Performing entitlement refresh as a safeguard.")
                await refreshEntitlements()
                throw NSError(domain: "Purchase", code: -5, userInfo: [NSLocalizedDescriptionKey: "Unknown purchase result. Please try again."])
            }
        } catch {
            // Network or StoreKit errors before result handling.
            print("[PurchaseManager] ❌ Purchase call failed: \(error)")
            await refreshEntitlements()
            throw NSError(
                domain: "Purchase",
                code: (error as NSError).code,
                userInfo: [
                    NSLocalizedDescriptionKey: "Purchase failed. Please check your network connection and try again.",
                    NSLocalizedFailureReasonErrorKey: error.localizedDescription
                ]
            )
        }
    }

    func restore() async {
        print("[PurchaseManager] Restoring purchases (refreshing entitlements)...")
        await refreshEntitlements()
        print("[PurchaseManager] Restore complete. Premium: \(isPurchased)")
    }

    private func listenForTransactions() async {
        print("[PurchaseManager] Listening for transaction updates...")
        for await result in Transaction.updates {
            do {
                let transaction = try checkVerified(result)
                print("[PurchaseManager] ✅ Transaction update verified: \(transaction.id)")
                await transaction.finish()
                await refreshEntitlements()
            } catch {
                print("[PurchaseManager] ❌ Transaction verification failed: \(error)")
                // Still refresh entitlements to ensure UI is in sync
                await refreshEntitlements()
            }
        }
    }

    private func refreshEntitlements() async {
        print("[PurchaseManager] Refreshing entitlements...")
        var hasPremium = false
        
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                print("[PurchaseManager] ✅ Verified entitlement for product: \(transaction.productID)")
                // If your premium is a non-consumable or auto-renewing subscription, mark purchased
                if transaction.productID == AISettingsViewModel.premiumProductID {
                    hasPremium = true
                    print("[PurchaseManager] Premium entitlement found!")
                }
            } catch {
                print("[PurchaseManager] ⚠️ Entitlement verification failed: \(error)")
                // In case of verification issues (e.g., sandbox in production build),
                // we still check the product ID from the unverified transaction
                if case .unverified(let unverifiedTransaction, _) = result {
                    print("[PurchaseManager] Checking unverified transaction product: \(unverifiedTransaction.productID)")
                    if unverifiedTransaction.productID == AISettingsViewModel.premiumProductID {
                        print("[PurchaseManager] ⚠️ Found matching premium product in unverified transaction")
                        // Consider logging this for review but don't automatically grant access
                        // Only for debugging purposes
                    }
                }
            }
        }
        
        self.isPurchased = hasPremium
        print("[PurchaseManager] Entitlements refreshed. Premium status: \(hasPremium)")
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            print("[PurchaseManager] ❌ Transaction unverified. Error: \(error)")
            // Log the verification failure reason
            print("[PurchaseManager] Verification failure reason: \(error.localizedDescription)")
            throw NSError(
                domain: "Purchase",
                code: -2,
                userInfo: [
                    NSLocalizedDescriptionKey: "We couldn't verify the transaction. Please try Restore Purchases or try again shortly.",
                    NSLocalizedFailureReasonErrorKey: error.localizedDescription
                ]
            )
        case .verified(let safe):
            return safe
        }
    }
}

