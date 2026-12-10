// LearningTabView — tab Learning Hub: nút mở Interview native + host WKWebView full màn hình.

import SwiftUI

@MainActor
struct LearningTabView: View {
    @Bindable var store: AppStore
    @Binding var showInterview: Bool
    @State private var showHub = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("learning.hub.title")
                    .font(.title.bold())
                Text("hub.hint")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Button {
                    showHub = true
                } label: {
                    Label(String(localized: "home.openHub"), systemImage: "arrow.up.right.square")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.tint, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
                Button {
                    showInterview = true
                } label: {
                    Label(String(localized: "interview.open"), systemImage: "mic.circle")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.purple.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
            }
            .padding(.top, 48)
            .navigationTitle(String(localized: "tab.hub"))
            .navigationDestination(isPresented: $showHub) {
                LearningHubView(store: store, onOpenInterview: { showInterview = true })
            }
        }
    }
}
