import Masks
import MasksUI
import SwiftUI

@main
struct ExampleApp: App {
    @State private var store = SignInStore(app: "Example", redirectURI: URL(string: "masks-example://callback")!)

    var body: some Scene {
        WindowGroup {
            if store.session == nil {
                WelcomeView(store: store)
            } else {
                HomeView(store: store)
            }
        }
    }
}

struct WelcomeView: View {
    let store: SignInStore

    @AppStorage("issuer") private var issuer = "http://masks.localhost:12345"

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("Example").font(.largeTitle.bold())
            TextField("Address of masks", text: $issuer)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SignInButton(store: store) {
                guard let issuer = URL(string: issuer) else { return }
                await store.signIn(SignInPlan(issuer: issuer, scopes: ["openid", "offline_access"]))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Spacer()
        }
        .padding(24)
    }
}

struct HomeView: View {
    let store: SignInStore

    @State private var tied = false

    var body: some View {
        NavigationStack {
            Form {
                AccountSection(store: store)

                if store.person?.name == nil {
                    PermissionSection("Show my name and email", scopes: ["profile", "email"], reason: "Show your name and email",
                                      about: "You stay signed in.", store: store)
                }

                Section("This sign-in") {
                    LabeledContent("Tied to this device", value: tied ? "Yes" : "No")
                    LabeledContent("Permissions", value: store.account?.tokens.scopes.joined(separator: ", ") ?? "")
                }
            }
            .navigationTitle("Example")
            .task { tied = await store.session?.isDPoP ?? false }
        }
    }
}
