// RevenueCatService — gói Premium trên iOS (I6), port SubscriptionManager.kt của Android.
// - API key đọc từ Info.plist (build setting REVENUECAT_IOS_API_KEY, mặc định rỗng =
//   chưa cấu hình -> app chạy bình thường ở trạng thái "unconfigured", không crash).
// - App User ID = Firebase UID khi đã đăng nhập (đồng bộ với webhook server-side).
// - Entitlement "premium"; gói ở offering "default": $rc_monthly / $rc_annual.
// - Mọi entry point mua đều phải đi qua parental gate (xem PaywallView + Settings/AiChat).

import Foundation
import Observation
import RevenueCat

@MainActor
@Observable
final class RevenueCatService {
    /// Thông tin gói hiển thị (struct thuần, Sendable) — Package thật giữ riêng bên dưới.
    struct Plan: Identifiable, Equatable, Sendable {
        let id: String // "$rc_monthly" / "$rc_annual"
        let title: String
        let price: String
        let isAnnual: Bool
    }

    private(set) var configured = false
    private(set) var premium = false
    var loading = false
    var message: String?
    var plans: [Plan] = []

    /// Package thật của RevenueCat theo identifier ($rc_monthly/$rc_annual).
    private var packages: [String: Package] = [:]
    private var didConfigure = false
    private var identifiedUID: String?

    /// Đọc key từ Info.plist; rỗng thì bỏ qua (unconfigured).
    var apiKey: String {
        (Bundle.main.infoDictionary?["REVENUECAT_IOS_API_KEY"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isConfigured: Bool { configured }

    func configure(firebase: FirebaseManager) {
        guard !didConfigure else { return }
        didConfigure = true
        let key = apiKey
        guard !key.isEmpty else { return } // chưa cấu hình — không crash
        let uid = firebase.currentUID
        Purchases.configure(with: PurchasesConfiguration(withAPIKey: key, appUserID: uid, observerMode: false))
        #if DEBUG
        Purchases.logLevel = .debug
        #endif
        configured = true
        identifiedUID = uid
        Task { await refresh(firebase: firebase) }
    }

    /// Đồng bộ appUserID khi trạng thái đăng nhập Firebase thay đổi.
    func syncAppUserID(_ uid: String?, firebase: FirebaseManager) async {
        guard configured else { return }
        if let uid, identifiedUID != uid {
            _ = try? await Purchases.shared.logIn(uid)
            identifiedUID = uid
            await refresh(firebase: firebase)
        } else if uid == nil, identifiedUID != nil {
            try? await Purchases.shared.logOut()
            identifiedUID = nil
            await refresh(firebase: firebase)
        }
    }

    func refresh(firebase: FirebaseManager) async {
        guard configured else { return }
        loading = true
        message = nil
        do {
            let offerings = try await Purchases.shared.offerings()
            if let current = offerings.current {
                let available = current.availablePackages
                packages = Dictionary(uniqueKeysWithValues: available.map { ($0.identifier, $0) })
                plans = available
                    .filter { $0.identifier == "$rc_monthly" || $0.identifier == "$rc_annual" }
                    .sorted { lhs, rhs in
                        if lhs.identifier == "$rc_annual" { return false }
                        if rhs.identifier == "$rc_annual" { return true }
                        return lhs.identifier < rhs.identifier
                    }
                    .map { pkg in
                        Plan(
                            id: pkg.identifier,
                            title: pkg.storeProduct.localizedTitle,
                            price: pkg.storeProduct.localizedPriceString,
                            isAnnual: pkg.identifier == "$rc_annual"
                        )
                    }
            }
            let info = try await Purchases.shared.customerInfo
            premium = info.entitlements["premium"]?.isActive == true
        } catch {
            message = error.localizedDescription
        }
        loading = false
    }

    func purchase(_ plan: Plan) async -> Bool {
        guard configured, let package = packages[plan.id] else { return false }
        loading = true
        message = nil
        defer { loading = false }
        do {
            let result = try await Purchases.shared.purchase(package: package)
            premium = result.customerInfo.entitlements["premium"]?.isActive == true
            if result.userCancelled { message = String(localized: "premium.cancelled") }
            return premium
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func restore() async {
        guard configured else { return }
        loading = true
        message = nil
        defer { loading = false }
        do {
            let info = try await Purchases.shared.restorePurchases()
            premium = info.entitlements["premium"]?.isActive == true
            if !premium { message = String(localized: "premium.restoredNone") }
        } catch {
            message = error.localizedDescription
        }
    }
}
