import SwiftUI

public struct SignInButton: View {
    let title: String
    let store: SignInStore
    let action: () async -> Void

    public init(_ title: String = "Sign in", store: SignInStore, action: @escaping () async -> Void) {
        self.title = title
        self.store = store
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 12) {
            Button {
                Task { await action() }
            } label: {
                Text(title)
                    .opacity(store.busy ? 0 : 1)
                    .frame(maxWidth: .infinity)
                    .overlay { if store.busy { ProgressView() } }
            }
            .disabled(store.busy)
            .accessibilityLabel(store.busy ? "Signing in" : title)

            if let failure = store.failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

public struct SignOutButton: View {
    let title: String
    let app: String
    let busy: Bool
    let action: () async -> Void

    @State private var asking = false

    public init(_ title: String = "Sign out", of app: String, busy: Bool = false, action: @escaping () async -> Void) {
        self.title = title
        self.app = app
        self.busy = busy
        self.action = action
    }

    public init(_ title: String = "Sign out", store: SignInStore) {
        self.init(title, of: store.app, busy: store.busy) { await store.signOut() }
    }

    public var body: some View {
        Button(title, role: .destructive) { asking = true }
            .disabled(busy)
            .confirmationDialog("Sign out of \(app)?", isPresented: $asking, titleVisibility: .visible) {
                Button(title, role: .destructive) {
                    Task { await action() }
                }
            }
    }
}
