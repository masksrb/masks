# Changelog

## [0.10.0](https://github.com/masksrb/masks/compare/swift-v0.9.0...swift-v0.10.0) (2027-01-02)


### Features

* an app signs in once above its organizations and reaches each one with its refresh token ([3ee6e87](https://github.com/masksrb/masks/commit/3ee6e87d50b4bce73e8abc40fd31e74db2d3607a))
* **swift:** a sign-in plan can name the app ([937c1a1](https://github.com/masksrb/masks/commit/937c1a1425731de17dd51771c80aa9a81031aab0))

## [0.9.0](https://github.com/masksrb/masks/compare/swift-v0.8.0...swift-v0.9.0) (2026-12-20)


### Features

* **swift:** MasksUI has the buttons and sections for signing in, and an example app uses them ([bcc3070](https://github.com/masksrb/masks/commit/bcc30702a4c6d24826528a0add97559d042400c2))
* **swift:** tokens are tied to a key that stays on the device ([0c94bf0](https://github.com/masksrb/masks/commit/0c94bf00f3a984dd5a2fd8184a56ba34fe37c381))


### Fixes

* **swift:** a failed keychain write no longer signs a person out at the next refresh ([26f3240](https://github.com/masksrb/masks/commit/26f3240b74d44019aa185298658b564520bebec0))

## [0.8.0](https://github.com/masksrb/masks/compare/swift-v0.7.0...swift-v0.8.0) (2026-12-19)


### Features

* an app adds permissions with Face ID, without opening a page ([706be2c](https://github.com/masksrb/masks/commit/706be2c838cc90f80f788b20cb4368cfdcac3530))
* **swift:** a session gains scopes without signing out ([b4238a8](https://github.com/masksrb/masks/commit/b4238a8511b64eb8073bbd378000218414712a40))

## [0.7.0](https://github.com/masksrb/masks/compare/swift-v0.6.0...swift-v0.7.0) (2026-12-14)


### Features

* **swift:** a person carries their picture, read from the picture claim or the avatars in the ID token ([58ace0a](https://github.com/masksrb/masks/commit/58ace0ab757177f9f60b6ac4683bb63e3f49816a))

## [0.6.0](https://github.com/masksrb/masks/compare/swift-v0.5.0...swift-v0.6.0) (2026-12-14)


### Features

* **swift:** a person the ID token leaves bare is filled in from userinfo ([3393b92](https://github.com/masksrb/masks/commit/3393b921535bb819575d5d72720458bd5897e02f))
* **swift:** a session introduces a stored person who is still bare ([7d25123](https://github.com/masksrb/masks/commit/7d25123a120bf4984a59c23e795f216deb011dd1))

## [0.5.0](https://github.com/masksrb/masks/compare/swift-v0.4.0...swift-v0.5.0) (2026-12-13)


### Features

* **swift:** connect and begin take a loginHint that is sent as login_hint ([e9e8926](https://github.com/masksrb/masks/commit/e9e89269dd6746d33bcf4d2a14194380ee063867))

## [0.4.0](https://github.com/masksrb/masks/compare/swift-v0.3.0...swift-v0.4.0) (2026-12-09)


### Features

* every SDK accepts tokens signed with ES384 on P-384 ([b0c2235](https://github.com/masksrb/masks/commit/b0c22353c3b878600ae4c9bd85d47e56ee6ed3a8))
* every SDK checks ID, access, and logout tokens signed with ML-DSA-65 where the platform can ([1d8f8de](https://github.com/masksrb/masks/commit/1d8f8de974e5cb33f20de0726af2d5f0eda5ccc0)), closes [#271](https://github.com/masksrb/masks/issues/271)

## [0.3.0](https://github.com/masksrb/masks/compare/swift-v0.2.0...swift-v0.3.0) (2026-12-07)


### Features

* **engine:** a native app opens a web app signed in as the same person through a session transfer ([a84d47e](https://github.com/masksrb/masks/commit/a84d47ec03b9f577576f01a593dc37cec86e7e49))

## [0.2.0](https://github.com/masksrb/masks/compare/swift-v0.1.0...swift-v0.2.0) (2026-12-07)


### Features

* **swift:** a session reuses tokens another process of the app stored before refreshing ([a72ecfc](https://github.com/masksrb/masks/commit/a72ecfc5f557915f8a3f990bd8465d6fe71cd69d))
* **swift:** a Swift app verifies each ID token against the issuer's keys and the shared token cases ([5e19c6c](https://github.com/masksrb/masks/commit/5e19c6c0fe76be0f2ca1b61a123fa67ea8bfa8ac))


### Fixes

* **swift:** a refresh keeps masks' rotated tokens even when its ID token cannot be checked ([3d7abdd](https://github.com/masksrb/masks/commit/3d7abdd2823544c950911524f2a39bcb35c4d0ad))


### Refactoring

* **swift:** unreachable keys raise MasksError.unavailable, and every sign-out goes through one path ([1fb9ec3](https://github.com/masksrb/masks/commit/1fb9ec37a785eb158202e9fb1da2a8c19d59693c))

## 0.1.0 (2026-12-07)


### Features

* **swift:** a Swift SDK signs a person in to an iOS or Mac app and calls an API with their token ([abe3f71](https://github.com/masksrb/masks/commit/abe3f71c5f9a8318f0770f968948814c59923873))
