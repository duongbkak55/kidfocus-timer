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
    @State private var isConfirmStep = false
    @State private var error: String?
    @State private var showForgotReset = false
    @State private var mathA = Int.random(in: 17...49)
    @State private var mathB = Int.random(in: 16...48)
    @State private var mathInput = ""
    @State private var mathError = false
    @Environment(\.dismiss) private var dismiss

    private var activeCount: Int {
        isConfirmStep ? confirmDigits.count : digits.count
    }

    private var headerTitle: String {
        switch mode {
        case .unlock: return String(localized: "pin.unlock.title")
        case .setNew: return isConfirmStep ? String(localized: "pin.set.confirm") : String(localized: "pin.set.title")
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 46))
                    .foregroundStyle(.tint)
                Text(headerTitle)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text(mode == .unlock
                     ? String(localized: "pin.unlock.body")
                     : String(localized: "pin.set.body"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                PinDots(count: 4, filled: activeCount)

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
                            backspace()
                        } label: {
                            Image(systemName: "delete.left")
                                .font(.title2)
                                .frame(width: 72, height: 72)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if mode == .unlock {
                    Button {
                        mathA = Int.random(in: 17...49)
                        mathB = Int.random(in: 16...48)
                        mathInput = ""
                        mathError = false
                        showForgotReset = true
                    } label: {
                        Text("Quên mã PIN? Đặt lại")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.close")) { dismiss() }
            }
        }
        .sheet(isPresented: $showForgotReset) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 20) {
                        Image(systemName: "key.radiowaves.forward")
                            .font(.system(size: 48))
                            .foregroundStyle(.tint)
                        Text("Đặt lại mã PIN phụ huynh")
                            .font(.title3.bold())
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Giải phép tính dành cho phụ huynh để xoá mã PIN cũ:")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(mathA) + \(mathB) = ?")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        TextField("Nhập kết quả", text: $mathInput)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.center)
                            .font(.title3)
                            .frame(maxWidth: 180)
                        if mathError {
                            Text("Kết quả chưa đúng, vui lòng thử lại.")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        Button {
                            if Int(mathInput.trimmingCharacters(in: .whitespaces)) == mathA + mathB {
                                store.clearPin()
                                store.parentUnlocked = true
                                showForgotReset = false
                                onSuccess()
                                dismiss()
                            } else {
                                mathError = true
                                mathA = Int.random(in: 17...49)
                                mathB = Int.random(in: 16...48)
                                mathInput = ""
                            }
                        } label: {
                            Text("Xác nhận xoá PIN cũ")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "common.close")) { showForgotReset = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func backspace() {
        error = nil
        if isConfirmStep {
            if !confirmDigits.isEmpty { confirmDigits.removeLast() }
        } else {
            if !digits.isEmpty { digits.removeLast() }
        }
    }

    private func append(_ d: String) {
        error = nil
        if isConfirmStep {
            guard confirmDigits.count < 4 else { return }
            confirmDigits.append(d)
            if confirmDigits.count == 4 { submit() }
        } else {
            guard digits.count < 4 else { return }
            digits.append(d)
            if digits.count == 4 { submit() }
        }
    }

    private func submit() {
        switch mode {
        case .unlock:
            guard digits.count == 4 else { return }
            if store.verifyPin(digits) {
                store.parentUnlocked = true
                onSuccess()
                dismiss()
            } else {
                error = String(localized: "pin.error.wrong")
                digits = ""
            }
        case .setNew:
            if !isConfirmStep {
                guard digits.count == 4 else { return }
                isConfirmStep = true
                confirmDigits = ""
            } else {
                guard confirmDigits.count == 4 else { return }
                if digits == confirmDigits {
                    store.setPin(confirmDigits)
                    store.parentUnlocked = true
                    onSuccess()
                    dismiss()
                } else {
                    error = String(localized: "pin.error.mismatch")
                    digits = ""
                    confirmDigits = ""
                    isConfirmStep = false
                }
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
