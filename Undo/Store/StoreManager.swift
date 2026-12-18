import Foundation
import StoreKit

enum StoreError: Error {
    case failedVerification
}

/// Source of truth for Undo Pro entitlement (Task 8).
///
/// StoreKit 2 model: `Transaction.currentEntitlements` only yields active,
/// non-refunded, non-revoked transactions, so `isPro` is simply "holds any
/// entitlement". Expired subscriptions fall off automatically — no receipt
/// parsing, no UserDefaults flags, no server.
@MainActor
final class StoreManager: ObservableObject {
    static let shared = StoreManager()

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var isLoadingProducts = false
    @Published private(set) var productsError: String?

    /// Paywall display order: yearly, monthly, lifetime.
    var orderedProducts: [Product] {
        let order = [Configuration.yearlyID, Configuration.monthlyID, Configuration.lifetimeID]
        return products.sorted {
            (order.firstIndex(of: $0.id) ?? Int.max) < (order.firstIndex(of: $1.id) ?? Int.max)
        }
    }

    private var transactionListener: Task<Void, Error>?

    private init() {
        // Picks up purchases, renewals, refunds and revocations made outside
        // this session (including on other devices).
        transactionListener = Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                await self?.refreshEntitlements()
            }
        }
    }

    // MARK: - Products

    func loadProducts(force: Bool = false) async {
        guard force || products.isEmpty else { return }
        isLoadingProducts = true
        productsError = nil
        defer { isLoadingProducts = false }
        do {
            products = try await Product.products(for: Configuration.allProductIDs)
            if products.isEmpty {
                productsError = "No products found — they need to be created in App Store Connect first (see README)."
            }
        } catch {
            productsError = error.localizedDescription
        }
    }

    // MARK: - Purchase / restore

    @discardableResult
    func purchase(_ product: Product) async -> PurchaseOutcome {
        do {
            switch try await product.purchase() {
            case .success(let verification):
                let transaction = try verified(verification)
                await transaction.finish()
                await refreshEntitlements()
                return .purchased
            case .userCancelled:
                return .cancelled
            case .pending:
                // Ask-to-buy / parental approval — entitlement arrives later
                // via the transaction listener.
                return .pending
            @unknown default:
                return .cancelled
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func restore() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }

    // MARK: - Entitlements

    func refreshEntitlements() async {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if Configuration.allProductIDs.contains(transaction.productID) {
                isPro = true
                return
            }
        }
        isPro = false
    }

    private func verified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified:
            throw StoreError.failedVerification
        }
    }
}

enum PurchaseOutcome {
    case purchased
    case cancelled
    case pending
    case failed(String)
}
