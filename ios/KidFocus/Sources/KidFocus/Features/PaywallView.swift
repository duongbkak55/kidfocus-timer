// PaywallView — màn gói Premium (I6). Mọi đường vào mua premium (Settings, AI chat) đều
// phải đi qua cổng phụ huynh khi bé đã đặt PIN (Kids Category compliance) — xem
// `ParentalGate` ở cuối file.

import SwiftUI

@MainActor
struct PaywallView: View {
    @Bindable var store: AppStore
    @Bindable var revenueCat: RevenueCatService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if !revenueCat.configured {
                        Label(String(localized: "premium.unconfigured"), systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    } else if revenueCat.premium {
                        Label(String(localized: "premium.active"), systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else {
                        Text("premium.hint")
                            .foregroundStyle(.secondary)
                    }
                    if let message = revenueCat.message {
                        Text(message).font(.footnote).foregroundStyle(.red)
                    }
                }

                if !revenueCat.plans.isEmpty {
                    Section(String(localized: "premium.plans")) {
                        ForEach(revenueCat.plans) { plan in
                            Button {
                                Task { _ = await revenueCat.purchase(plan) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(plan.title).font(.subheadline.bold())
                                        Text(plan.isAnnual
                                             ? String(localized: "premium.annual")
                                             : String(localized: "premium.monthly"))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(plan.price).font(.subheadline.bold())
                                }
                            }
                            .disabled(revenueCat.loading)
                        }
                    }
                }

                Section {
                    Button {
                        Task { await revenueCat.restore() }
                    } label: {
                        Label(String(localized: "premium.restore"), systemImage: "arrow.clockwise")
                    }
                    .disabled(!revenueCat.configured || revenueCat.loading)
                }
            }
            .navigationTitle(String(localized: "premium.title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.close")) { dismiss() }
                }
            }
        }
    }
}

/// Wrapper: mở Paywall chỉ sau khi qua cổng phụ huynh (nếu bé đã đặt PIN).
/// Dùng cho mọi entry point mua premium ngoài Settings (đã gate sẵn).
@MainActor
struct GatedPaywall: View {
    @Bindable var store: AppStore
    @Bindable var revenueCat: RevenueCatService
    @State private var showPin = false
    @State private var showPaywall = false

    var body: some View {
        Color.clear
            .onAppear { gate() }
            .fullScreenCover(isPresented: $showPin) {
                PinEntryView(store: store, mode: .unlock) {
                    store.parentUnlocked = true
                    showPin = false
                    showPaywall = true
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(store: store, revenueCat: revenueCat)
            }
    }

    private func gate() {
        if store.hasPin && !store.parentUnlocked {
            showPin = true
        } else {
            showPaywall = true
        }
    }
}
