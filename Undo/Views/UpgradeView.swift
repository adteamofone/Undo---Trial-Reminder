import SwiftUI
import StoreKit

/// Undo Pro paywall — shown when a free-tier user hits the
/// `Configuration.freeDeadlineLimit` active-deadline cap (add, reactivate)
/// or taps a Pro-gated control (receipt photo). Real StoreKit 2 purchase
/// flow (Task 8): yearly / monthly subscription plus a lifetime unlock,
/// in the "Undo Pro" subscription group for the subscriptions.
struct UpgradeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: StoreManager

    @State private var selectedProductID: String?
    @State private var isPurchasing = false
    @State private var isRestoring = false
    @State private var purchaseError: String?
    @State private var showingPurchaseError = false
    @State private var showingNoPurchases = false

    private let benefits = [
        ("infinity", "Unlimited deadlines", "Every return and free trial, tracked — no cap"),
        ("photo.badge.plus", "Receipt photos", "Proof attached to the deadline, there when you need it"),
        ("bell.badge.fill", "Refund check-backs", "A nudge when a refund should have landed but hasn't"),
        ("arrow.uturn.backward", "Every reminder, every deadline", "7, 3, 1 and 0-day alerts plus the day-after nudge, uncapped"),
    ]

    private var selectedProduct: Product? {
        store.orderedProducts.first { $0.id == selectedProductID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    benefitsList
                    Text("One saved return pays for a year of Pro.")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    productOptions
                    purchaseButton
                    legalRow
                    finePrint
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                await store.loadProducts()
                selectDefaultProduct()
            }
            .alert("Purchase failed", isPresented: $showingPurchaseError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(purchaseError ?? "Something went wrong.")
            }
            .alert("No purchases found", isPresented: $showingNoPurchases) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("We couldn't find any Undo Pro purchases on this Apple ID.")
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "crown.fill")
                .font(.system(size: 48))
                .foregroundStyle(.yellow)
            Text("Never pay for a deadline you forgot")
                .font(.title2)
                .bold()
                .multilineTextAlignment(.center)
            Text("Undo Pro keeps every return window and trial deadline protected.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var benefitsList: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(benefits, id: \.0) { icon, title, detail in
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .foregroundStyle(.blue)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.headline)
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var productOptions: some View {
        if store.isLoadingProducts {
            ProgressView("Loading plans…")
                .padding()
        } else if let error = store.productsError {
            VStack(spacing: 12) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Try again") {
                    Task {
                        await store.loadProducts(force: true)
                        selectDefaultProduct()
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding()
        } else {
            VStack(spacing: 12) {
                ForEach(store.orderedProducts) { product in
                    productRow(for: product)
                }
            }
        }
    }

    private var purchaseButton: some View {
        Button(action: buySelected) {
            Group {
                if isPurchasing {
                    ProgressView()
                } else {
                    Text(ctaTitle)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(selectedProduct == nil || isPurchasing || store.isLoadingProducts)
    }

    private var legalRow: some View {
        HStack(spacing: 24) {
            Button(isRestoring ? "Restoring…" : "Restore purchases") {
                restorePurchases()
            }
            .disabled(isRestoring)
            // TODO-DOMAIN: Configuration.termsURL / privacyURL are
            // "TODO-DOMAIN/…" placeholder strings until a real domain
            // exists — replace them there before App Store submission.
            // URL(string:) on the placeholder yields at best a relative
            // URL that opens nothing; the buttons are inert until then.
            Button("Terms") {
                if let url = URL(string: Configuration.termsURL) { openURL(url) }
            }
            Button("Privacy") {
                if let url = URL(string: Configuration.privacyURL) { openURL(url) }
            }
        }
        .font(.footnote)
    }

    @ViewBuilder
    private var finePrint: some View {
        if let product = selectedProduct, product.type != .nonConsumable {
            Text("Payment is charged to your Apple ID at confirmation. The subscription auto-renews unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in Settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        } else if selectedProduct != nil {
            Text("One-time payment charged to your Apple ID. Undo Pro is yours forever on this Apple ID.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Product rows

    private func productRow(for product: Product) -> some View {
        let isSelected = product.id == selectedProductID
        return Button {
            selectedProductID = product.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(product.displayName)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        if product.id == Configuration.yearlyID, let savings = yearlySavings() {
                            Text(savings)
                                .font(.caption)
                                .bold()
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.15))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }
                    }
                    Text(productSubtitle(for: product))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(product.displayPrice)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    // Both branches must be Color: .secondary alone is a
                    // HierarchicalShapeStyle, which can't ternary with Color.
                    .foregroundStyle(isSelected ? Color.blue : Color.secondary)
            }
            .padding()
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private func productSubtitle(for product: Product) -> String {
        if product.type == .nonConsumable {
            return "One payment, yours forever"
        }
        guard let period = product.subscription?.subscriptionPeriod else {
            return "Auto-renews"
        }
        switch period.unit {
        case .day:
            return period.value == 1 ? "Billed daily" : "Billed every \(period.value) days"
        case .week:
            return period.value == 1 ? "Billed weekly" : "Billed every \(period.value) weeks"
        case .month:
            return period.value == 1 ? "Billed monthly" : "Billed every \(period.value) months"
        case .year:
            return period.value == 1 ? "Billed yearly" : "Billed every \(period.value) years"
        @unknown default:
            return "Auto-renews"
        }
    }

    /// "Save 37%" badge on yearly, computed live from StoreKit prices.
    private func yearlySavings() -> String? {
        guard let yearly = store.orderedProducts.first(where: { $0.id == Configuration.yearlyID }),
              let monthly = store.orderedProducts.first(where: { $0.id == Configuration.monthlyID })
        else { return nil }
        let yearlyPrice = (yearly.price as NSDecimalNumber).doubleValue
        let monthlyPrice = (monthly.price as NSDecimalNumber).doubleValue
        guard monthlyPrice > 0, yearlyPrice < monthlyPrice * 12 else { return nil }
        let pct = Int(round((1 - yearlyPrice / (monthlyPrice * 12)) * 100))
        guard pct > 0 else { return nil }
        return "Save \(pct)%"
    }

    // MARK: - Actions

    private var ctaTitle: String {
        guard let product = selectedProduct else { return "Choose a plan above" }
        if product.type == .nonConsumable {
            return "Pay \(product.displayPrice) once"
        }
        return "Subscribe — \(product.displayPrice)"
    }

    private func selectDefaultProduct() {
        if selectedProductID == nil {
            selectedProductID = store.orderedProducts.first?.id
        }
    }

    private func buySelected() {
        guard let product = selectedProduct else { return }
        isPurchasing = true
        Task {
            let outcome = await store.purchase(product)
            isPurchasing = false
            switch outcome {
            case .purchased:
                dismiss()
            case .cancelled, .pending:
                break
            case .failed(let message):
                purchaseError = message
                showingPurchaseError = true
            }
        }
    }

    private func restorePurchases() {
        isRestoring = true
        Task {
            await store.restore()
            isRestoring = false
            if store.isPro {
                dismiss()
            } else {
                showingNoPurchases = true
            }
        }
    }
}
