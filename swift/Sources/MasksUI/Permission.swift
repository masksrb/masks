import Masks
import SwiftUI

public struct PermissionButton: View {
    let title: String
    let scopes: [String]
    let reason: String
    let refusal: String?
    let store: SignInStore
    @Binding var failure: String?
    let gained: () async -> Void

    public init(_ title: String, scopes: [String], reason: String, refusal: String? = nil, store: SignInStore,
                failure: Binding<String?>, gained: @escaping () async -> Void = {}) {
        self.title = title
        self.scopes = scopes
        self.reason = reason
        self.refusal = refusal
        self.store = store
        _failure = failure
        self.gained = gained
    }

    public var body: some View {
        Button(title) { Task { await ask() } }
            .disabled(store.busy)
    }

    private func ask() async {
        failure = nil

        do {
            try await store.gain(scopes, reason: reason)
            await gained()
        } catch MasksError.signInCancelled, MasksError.approvalCancelled {
        } catch MasksError.scopesRefused(let refused) {
            failure = refusal ?? MasksError.scopesRefused(refused).localizedDescription
        } catch {
            failure = error.localizedDescription
        }
    }
}

public struct PermissionSection: View {
    let title: String
    let scopes: [String]
    let reason: String
    let about: String
    let refusal: String?
    let store: SignInStore
    let gained: () async -> Void

    @State private var failure: String?

    public init(_ title: String, scopes: [String], reason: String, about: String, refusal: String? = nil, store: SignInStore,
                gained: @escaping () async -> Void = {}) {
        self.title = title
        self.scopes = scopes
        self.reason = reason
        self.about = about
        self.refusal = refusal
        self.store = store
        self.gained = gained
    }

    public var body: some View {
        Section {
            PermissionButton(title, scopes: scopes, reason: reason, refusal: refusal, store: store, failure: $failure, gained: gained)
        } footer: {
            Text(failure ?? about)
        }
    }
}
