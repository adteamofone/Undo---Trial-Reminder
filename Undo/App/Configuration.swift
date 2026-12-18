import Foundation

/// App-wide constants. Single source of truth for the free/paid gate and
/// the StoreKit product catalog.
///
/// The product IDs must match the products created in App Store Connect
/// EXACTLY — a typo here means products silently won't load. Prices are
/// set in App Store Connect: $2.99/mo, $19.99/yr, $49.99 lifetime.
enum Configuration {
    /// Free tier: max number of active deadlines. Paid = unlimited.
    static let freeDeadlineLimit = 5

    static let monthlyID = "com.undo.app.pro.monthly"
    static let yearlyID = "com.undo.app.pro.yearly"
    static let lifetimeID = "com.undo.app.pro.lifetime"

    static var allProductIDs: [String] { [monthlyID, yearlyID, lifetimeID] }

    // TODO-DOMAIN: no real domain exists yet. Replace these placeholder
    // strings with real URLs (hosting /terms and /privacy on that domain)
    // before App Store submission — the app is NOT submittable while the
    // TODO-DOMAIN marker is present. (Lesson from Duezy: never ship a
    // paywall pointing at a domain you don't own.)
    static let termsURL = "TODO-DOMAIN/terms"
    static let privacyURL = "TODO-DOMAIN/privacy"
}
