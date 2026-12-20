import Masks
import SwiftUI

public struct AccountSection: View {
    let store: SignInStore

    public init(store: SignInStore) {
        self.store = store
    }

    public var body: some View {
        if let account = store.account {
            Section {
                HStack(spacing: 12) {
                    PersonBadge(account.person, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name(of: account.person)).font(.headline)
                        if let email = account.person?.email, email != name(of: account.person) {
                            Text(email).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                LabeledContent("Signs in through", value: account.issuer.issuer.host() ?? account.issuer.issuer.absoluteString)
                SignOutButton(store: store)
            }
            .task { await store.reload() }
        }
    }

    private func name(of person: Person?) -> String {
        person?.name ?? person?.nickname ?? person?.email ?? "Signed in"
    }
}
