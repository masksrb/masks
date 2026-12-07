# Changelog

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
