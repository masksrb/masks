# masks for Swift

`Masks` signs a person in to an iOS or Mac app through a masks server and calls an API with their
token. The app registers itself with masks, so it ships no client secret.

It needs iOS 18, macOS 15, and Swift 6.

```swift
dependencies: [
    .package(url: "https://github.com/masksrb/masks", branch: "main"),
],
targets: [
    .target(name: "App", dependencies: [
        .product(name: "Masks", package: "masks"),
        .product(name: "MasksUI", package: "masks"),
    ]),
]
```

`MasksUI` has SwiftUI buttons and form sections for signing in, signing out, and adding permissions.
Open [`Example/Example.xcodeproj`](Example) to see them in an app.
[Swift apps](https://masks.pages.dev/reference/swift/) describes both products.

## Sign a person in

```swift
import Masks

let authorization = Authorization()
let pending = try await authorization.connect(
    issuer: URL(string: "https://id.example.com")!,
    clientName: "Catalog on iPhone",
    redirectURI: URL(string: "catalog://oauth/callback")!,
    scopes: ["openid", "profile", "offline_access", "catalog:read"],
    resource: URL(string: "https://catalog.example.com/api")
)
let callback = try await WebAuthentication.signIn(at: pending.url, callbackScheme: "catalog")
let account = try await authorization.finish(pending, callback: callback)
```

`connect` reads the issuer's metadata, registers the app as a public native client with dynamic
registration, and builds the authorization URL with PKCE, a state, a nonce, and the resource.
`WebAuthentication.signIn` opens it in `ASWebAuthenticationSession` and returns the callback.
`finish` checks the state and the issuer, exchanges the code with the verifier, verifies the ID
token against the issuer's keys, and stores the account in the keychain. Pass `maxAge` to `connect`
to ask for a recent sign-in.

The person's name and email come from the verified ID token as `account.person`.

## Call an API

```swift
let session = Session(account: account)
var request = URLRequest(url: URL(string: "https://catalog.example.com/api/items")!)
let (data, response) = try await session.send(request)
```

`Session` adds the access token, refreshes the access token a minute before it expires, and
retries a request once after a `401`. It stores each refreshed token in the keychain before anything
else, since masks rotates the refresh token. A refresh the issuer refuses, or a second `401`, throws
`MasksError.signedOut` and erases the keychain.

A refresh that returns an ID token is verified like the one from sign-in, without the nonce. One that
fails a check, or names another person, also throws `MasksError.signedOut`. When the issuer's keys
cannot be fetched, the session keeps the new tokens and the person it had.

| Call                        |                                                                                      |
| --------------------------- | ------------------------------------------------------------------------------------ |
| `Session.restore()`         | The session stored in the keychain, or `nil` when nobody is signed in.               |
| `session.accessToken()`     | A token good for at least a minute, refreshed when needed.                           |
| `session.signOut()`         | Revokes the refresh token, deletes the app's registration, and erases the keychain.  |
| `Discovery().resource(at:)` | The authorization server and scopes an API names in its protected resource metadata. |
| `Discovery.scopes(for:)`    | `openid profile email offline_access` and every scope the resource supports.         |

## Testing your app

`Transport` is the one protocol everything sends through, and `Vault` is where the account is kept.
Pass your own to `Authorization` and `Session` in tests. `MemoryVault` stands in for the keychain.

```swift
let session = Session(account: account, transport: fake, vault: MemoryVault())
```

## Development

```sh
swift test
```

The tests sign every ID token case in `test/contract/tokens.json` and check the SDK ends each one
as the contract says. `swift/Sources/Masks/Failures.swift` is generated from
`test/contract/errors.json` by `./dev reference`.

`Example/Example.xcodeproj` is made from `Example/project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen). Run `xcodegen generate` in `swift/Example` after a
change to it.

The package manifest is at the root of the repository, so Swift Package Manager can fetch it by URL.
The sources are under `swift/`. With only the command line tools installed, `swift test` needs the
Testing framework they ship:

```sh
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F$F -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

## License

MIT.
