// PinGate — cổng phụ huynh (port PinEntryScreen + ParentSession của Android).
// PIN được băm SHA-256 hex lưu trong Keychain (xem KeychainPin), plaintext không bao giờ lưu.

import SwiftUI

@MainActor
struct PinEntryView: View {
    let store: AppStore
    var mode: Mode
    var onSuccess: () -> Void

    enum Mode {
        case unlock // mở khoá phiên hiện tại
        case setNew // đặt PIN mới (nhập 2 lần)
    }

    @State private var digits = ""
    @State private var confirmDigits = ""
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "lock.shield")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text(mode == .unlock
                 ? String(localized: "pin.unlock.title")
                 : String(localized: "pin.set.title"))
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(mode == .unlock
                 ? String(localized: "pin.unlock.body")
                 : String(localized: "pin.set.body"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            PinDots(count: 4, filled: mode == .setNew && !confirmDigits.isEmpty ? confirmDigits.count : digits.count)

            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            VStack(spacing: 12) {
                ForEach(0..<3) { row in
                    HStack(spacing: 20) {
                        ForEach(1...3, id: \.self) { col in
                            let digit = row * 3 + col
                            PinButton(digit: "\(digit)") { append("\(digit)") }
                        }
                    }
                }
                HStack(spacing: 20) {
                    Spacer().frame(width: 72)
                    PinButton(digit: "0") { append("0") }
                    Button {
                        if mode == .setNew && !confirmDigits.isEmpty || mode == .unlock {
                            submit()
                        } else {
                            digits = ""
                        }
                    } label: {
                        Image(systemName: digits.isEmpty ? "delete.left" : "checkmark.circle.fill")
                            .font(.title2)
                            .frame(width: 72, height: 72)
                    }
                    .buttonStyle(.bordered)
                }
            }
            Spacer()
        }
        .padding()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.close")) { dismiss() }
            }
        }
    }

    private func append(_ d: String) {
        error = nil
        if mode == .setNew && !confirmDigits.isEmpty {
            confirmDigits.append(d)
            if confirmDigits.count == 4 { submit() }
        } else {
            digits.append(d)
            if digits.count == 4 { submit() }
        }
    }

    private func submit() {
        let value = mode == .setNew && !confirmDigits.isEmpty ? confirmDigits : digits
        guard value.count == 4 else { return }
        switch mode {
        case .unlock:
            if store.verifyPin(value) {
                store.parentUnlocked = true
                onSuccess()
                dismiss()
            } else {
                error = String(localized: "pin.error.wrong")
                digits = ""
            }
        case .setNew:
            if digits.isEmpty {
                digits = value
                confirmDigits = ""
                error = String(localized: "pin.set.confirm")
            } else if digits == value {
                store.setPin(value)
                onSuccess()
                dismiss()
            } else {
                error = String(localized: "pin.error.mismatch")
                digits = ""
                confirmDigits = ""
            }
        }
    }
}

private struct PinButton: View {
    let digit: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(digit)
                .font(.title)
                .frame(width: 72, height: 72)
        }
        .buttonStyle(.bordered)
    }
}

private struct PinDots: View {
    let count: Int
    let filled: Int
    var body: some View {
        HStack(spacing: 16) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index < filled ? Color.primary : Color.secondary.opacity(0.3))
                    .frame(width: 16, height: 16)
            }
        }
    }
}

/// View bọc yêu cầu mở khoá phụ huynh: nếu đã đặt PIN mà chưa unlock thì hiện PinEntryView.
@MainActor
struct ParentalGateModifier: ViewModifier {
    @Environment(AppStore.self) private var store
    @State private var showPin = false
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear {
                if store.hasPin && !store.parentUnlocked { showPin = true }
            }
            .sheet(isPresented: $showPin) {
                NavigationStack {
                    PinEntryView(store: store, mode: .unlock) {
                        action()
                    }
                }
            }
    }
}

extension View {
    /// Chạy `action` qua cổng phụ huynh nếu đã đặt PIN (giống SmartScheduleGate/parental gate Android).
    /// AppStore lấy từ environment (RootView đã .environment(store)).
    func parentalGate(action: @escaping () -> Void) -> some View {
        modifier(ParentalGateModifier(action: action))
    }
}
