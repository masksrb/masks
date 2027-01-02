# Changelog

## [0.23.0](https://github.com/masksrb/masks/compare/gem/v0.22.0...gem/v0.23.0) (2027-01-02)


### Features

* **server:** an app creates an organization for a person it has signed in ([0aadc83](https://github.com/masksrb/masks/commit/0aadc83b223e2c42312ae29116507293da498730))

## [0.22.0](https://github.com/masksrb/masks/compare/gem/v0.21.0...gem/v0.22.0) (2026-12-31)


### Features

* an app with an address for each organization gets a front door, machines, and logout for each one ([fc288b0](https://github.com/masksrb/masks/commit/fc288b085d5841d5780df010f2ca4ceb707f12fd)), refs [#324](https://github.com/masksrb/masks/issues/324) [#325](https://github.com/masksrb/masks/issues/325)
* **server:** one connection serves every organization at an address of its own ([de7b00d](https://github.com/masksrb/masks/commit/de7b00dc509bf7ac63f2a5d97922da4ed2ffe771))


### Fixes

* **client:** a Rails sign-in for one organization is nobody where the app asks for another ([a3d4c17](https://github.com/masksrb/masks/commit/a3d4c1779a117b41fdf2831430f5df34dad1cf57))
* **client:** a Rails sign-in is tied to the issuer that made it ([e200cf6](https://github.com/masksrb/masks/commit/e200cf6592c5f16b8b123b478dc4633b66c640ce))
* signing out reaches an app's front door, and the front door reads memberships fresh ([576af6d](https://github.com/masksrb/masks/commit/576af6d201693af1dd07ed00cbb55ec768b4350c))

## [0.21.0](https://github.com/masksrb/masks/compare/gem/v0.20.3...gem/v0.21.0) (2026-12-30)


### Features

* **client:** config.replay names the store a Rails resource server remembers DPoP proofs in ([4fa271b](https://github.com/masksrb/masks/commit/4fa271bd12c734fb6c9b710af24d60f0e42cb80b))


### Refactoring

* **client:** five Rails options that repeated another way of doing the same thing are gone ([2099a88](https://github.com/masksrb/masks/commit/2099a884bf1f6f88d4eb2da070836b1b9d1852e5))
* **client:** one Visit object holds a request's sign-in state, and controllers get six methods ([e622218](https://github.com/masksrb/masks/commit/e6222185a2d87258ad383b902791012818a9c946))
* **client:** session cookies and shared refresh results are sealed by Rails' encryptor ([3123ae0](https://github.com/masksrb/masks/commit/3123ae02491fa892a5d3c41e98b50e4339089de6))
* **client:** the Rails engine renders its errors and handles an unreachable cache in one place ([3a46a90](https://github.com/masksrb/masks/commit/3a46a900e058be66b76c6c6bc2a7e276b48ffbb1))

## [0.20.3](https://github.com/masksrb/masks/compare/gem/v0.20.2...gem/v0.20.3) (2026-12-20)


### Fixes

* **client:** the two install generators never mount at the same path ([4e82357](https://github.com/masksrb/masks/commit/4e823576cb47ebbee2a1dd27872905cc9284f242)), refs [#309](https://github.com/masksrb/masks/issues/309)

## [0.20.2](https://github.com/masksrb/masks/compare/gem/v0.20.1...gem/v0.20.2) (2026-12-20)


### Fixes

* **client:** the install generator writes masks_client.rb, so an app's own masks keeps its settings ([67f2e60](https://github.com/masksrb/masks/commit/67f2e60737ab2f3b8490e3311db06851c9ed9ec3))

## [0.20.1](https://github.com/masksrb/masks/compare/gem/v0.20.0...gem/v0.20.1) (2026-12-15)


### Refactoring

* the code spells in American English, and ./dev fmt refuses the British forms ([2bd0f8d](https://github.com/masksrb/masks/commit/2bd0f8d285d9a2b25b58ce833999d50afd3c19ad)), refs [#153](https://github.com/masksrb/masks/issues/153)

## [0.20.0](https://github.com/masksrb/masks/compare/gem/v0.19.0...gem/v0.20.0) (2026-12-14)


### Features

* **client:** a Rails app signs people up on a form of its own ([5c91fd0](https://github.com/masksrb/masks/commit/5c91fd053bda3f7d24d90d9f536091c2cd839cfd))


### Fixes

* **client:** a signup refusal without a field lands on base instead of vanishing ([91f2277](https://github.com/masksrb/masks/commit/91f22778a2d1158a93e0ba5b2d3ff11eac0b0f44))


### Refactoring

* **client:** the signup form keeps masks' refusals and words them as masks does ([7862e5b](https://github.com/masksrb/masks/commit/7862e5b4139a0fea102d4d4edab10973e2a785cb))

## [0.19.0](https://github.com/masksrb/masks/compare/gem/v0.18.0...gem/v0.19.0) (2026-12-14)


### Features

* **client:** config.signed_in hears each sign-in and each refresh that changed the claims ([6fe3809](https://github.com/masksrb/masks/commit/6fe3809a5fd743fec362c62bfa754b997c11aa03))

## [0.18.0](https://github.com/masksrb/masks/compare/gem/v0.17.0...gem/v0.18.0) (2026-12-13)


### Features

* **client:** offline mode runs a fake masks inside the app for development ([ed38f67](https://github.com/masksrb/masks/commit/ed38f67f2850c7ea129b247797ef15611caf5443))

## [0.17.0](https://github.com/masksrb/masks/compare/gem/v0.16.0...gem/v0.17.0) (2026-12-11)


### Features

* **server:** bin/rails generate masks:install sets up the database and the tenant in one command ([ca5a84d](https://github.com/masksrb/masks/commit/ca5a84d8378de3246146d670eb5c85f22690e651))


### Documentation

* the Ruby client reference leaves the install generator out ([4e03e50](https://github.com/masksrb/masks/commit/4e03e502235a82e05baed0a2f45360cda2e73e1a))

## [0.16.0](https://github.com/masksrb/masks/compare/gem/v0.15.0...gem/v0.16.0) (2026-12-09)


### Features

* every SDK accepts tokens signed with ES384 on P-384 ([b0c2235](https://github.com/masksrb/masks/commit/b0c22353c3b878600ae4c9bd85d47e56ee6ed3a8))
* every SDK checks ID, access, and logout tokens signed with ML-DSA-65 where the platform can ([1d8f8de](https://github.com/masksrb/masks/commit/1d8f8de974e5cb33f20de0726af2d5f0eda5ccc0)), closes [#271](https://github.com/masksrb/masks/issues/271)
* new SDK keys for client assertions and DPoP proofs are P-384 ([ee81d8f](https://github.com/masksrb/masks/commit/ee81d8f033487ea142e584e219088c7947ad59d8))
* the masks gem is the server and masks-client is the client ([24243ee](https://github.com/masksrb/masks/commit/24243ee6b42d5f772dc6c601b19a4a643955ab75))

## [0.15.0](https://github.com/masksrb/masks/compare/gem/v0.14.1...gem/v0.15.0) (2026-12-07)


### Features

* **engine:** a native app opens a web app signed in as the same person through a session transfer ([a84d47e](https://github.com/masksrb/masks/commit/a84d47ec03b9f577576f01a593dc37cec86e7e49))

## [0.14.1](https://github.com/masksrb/masks/compare/gem/v0.14.0...gem/v0.14.1) (2026-12-06)


### Fixes

* **client:** keys are refetched at most once in thirty seconds, and the avatar proxy serves only images from the issuer ([cbfa63d](https://github.com/masksrb/masks/commit/cbfa63d32d255bb8631dc2049c5ab504bb40e4c4))

## [0.14.0](https://github.com/masksrb/masks/compare/gem/v0.13.0...gem/v0.14.0) (2026-11-29)


### Features

* **client:** the gem ships Masks::Client::Fake, a fake masks for an app's tests, and the client suite runs against it ([5b487f6](https://github.com/masksrb/masks/commit/5b487f610bfb7477c261360f4ab2055a5d0103ae))


### Fixes

* every package runs on this month's dependencies, Ruby 4.0.10, Node 26.13.1, and biome 2.6 ([3fbbe01](https://github.com/masksrb/masks/commit/3fbbe01ae9ef6b31e2aa167bc7b8377ab06faa20))

## [0.13.0](https://github.com/masksrb/masks/compare/gem/v0.12.2...gem/v0.13.0) (2026-11-02)


### Features

* **client:** the Ruby client checks every token against the shared contract, and an ID token's nonce, authorized party, at_hash, and max_age are checked where it is verified ([6025b73](https://github.com/masksrb/masks/commit/6025b736ef83819890dd8f6372293fd993ce328e))
* **client:** the Ruby client raises Refused, InvalidToken, Forbidden, Unavailable, Insecure, and Foreign, the names every other SDK uses ([7d78435](https://github.com/masksrb/masks/commit/7d78435eed9b40f8da156c89890c104f23f3b70b))
* **client:** the Ruby client words every failure from the shared error table, and a refusal or a challenge reads masks: code: description ([9674a55](https://github.com/masksrb/masks/commit/9674a5543d8154830330f49e4ba20da886d42e5e))


### Fixes

* **client:** a back-channel logout that the cache cannot keep answers JSON again, and every error_description reads without the masks: code: prefix ([30fbdec](https://github.com/masksrb/masks/commit/30fbdec0796fc5ebc7f85e421a7609267729ab45))

## [0.12.2](https://github.com/masksrb/masks/compare/gem/v0.12.1...gem/v0.12.2) (2026-10-20)


### Fixes

* **client:** a sign-in older than the max_age the app asked for is refused ([7116e24](https://github.com/masksrb/masks/commit/7116e24e73dedcca6ce54aa4347100b7d4714e3a)), closes [#161](https://github.com/masksrb/masks/issues/161)
* **client:** the last good issuer and keys are served while masks is down ([1423d1e](https://github.com/masksrb/masks/commit/1423d1ea6b7968aa66ad2a2ca63180effa4c1002)), closes [#162](https://github.com/masksrb/masks/issues/162)

## [0.12.1](https://github.com/masksrb/masks/compare/gem/v0.12.0...gem/v0.12.1) (2026-10-19)


### Fixes

* **client:** a Rails sign-out link followed by a browser that names no site asks before signing out ([c62c6c1](https://github.com/masksrb/masks/commit/c62c6c1854bb2f7a60339468f6db1b408d6786b9))
* **client:** one Rails guard decides where a sign-out came from, so a POST that names no site is refused and the Sign out page carries everywhere in its address ([ed86c45](https://github.com/masksrb/masks/commit/ed86c45692dc4d8a0614697ccc832fe1358bd58d))

## [0.12.0](https://github.com/masksrb/masks/compare/gem/v0.11.0...gem/v0.12.0) (2026-10-14)


### Features

* **client:** config.cache shares refreshes, back-channel logouts, and DPoP proofs across a Rails app's processes ([1019324](https://github.com/masksrb/masks/commit/1019324f74d44aa9df62d860082c529f5effda44))


### Fixes

* **client:** a back-channel logout token must carry exp, and its jti is remembered until two minutes after it expires ([ffbf534](https://github.com/masksrb/masks/commit/ffbf53485583d342f0d6e147077b0c7df05c911f))
* **client:** a cache outage is told apart from a repeat, so masks and DPoP clients get 503 instead of a refusal ([8884cb6](https://github.com/masksrb/masks/commit/8884cb680e802521a413ea17a96eedfec58cae35))
* **client:** a page on another site can no longer sign somebody out of a Rails app ([96a084f](https://github.com/masksrb/masks/commit/96a084fe0172b27c1affe9461199335fe2b1bbba))
* **client:** a Rails sign-in keeps its tokens in its own cookies, split across up to eight, so a large access token no longer overflows the session ([88325fb](https://github.com/masksrb/masks/commit/88325fbee0d54bd90ffe3e7286dfa1553582ff2d))
* **client:** a sign-in callback this browser did not start no longer repeats the error text in its URL ([60574f2](https://github.com/masksrb/masks/commit/60574f263f11420933956354f3e1cae222cf0418))
* **client:** HTTP.fetch reads at most 8 MB, so the avatar proxy cannot be made to hold an endless answer ([541c0b5](https://github.com/masksrb/masks/commit/541c0b56d648d8bee2eb7cb82ca5ac061adfc350))
* **client:** signing out of masks returns to /auth/logout/return, which the handshake registers as the app's post-logout address ([d1dbc05](https://github.com/masksrb/masks/commit/d1dbc05e6bcbe41a4143b1efde901495dd6dbcae))
* **client:** the challenge for a request with no token carries no error description ([b030959](https://github.com/masksrb/masks/commit/b030959d6fd1b2e32be7f8173b17cde4282d43cc))
* **engine:** a handshake registers only the post-logout address it names, and keeps its return_to apart, so a new return_to is still asked about ([47a8988](https://github.com/masksrb/masks/commit/47a898874ee2c00f9763a57624cc3cb207a7e48f))
* **engine:** a refused token is described in masks' own words, not the JWT library's ([dae249d](https://github.com/masksrb/masks/commit/dae249d348c65e83bf96f680746d60ba4642c58d))


### Documentation

* **client:** the to-do list records how close a Rails session sits to the cookie limit ([deedb14](https://github.com/masksrb/masks/commit/deedb144ba9458904348fa7482303d21691aefbf))
* comments and pages no longer claim what masks stopped doing ([e0b1ba0](https://github.com/masksrb/masks/commit/e0b1ba0b71ccae8683b605f9442ee16c4afb5dd4))
* every guide, SDK reference, and README says what masks does now, in fewer words ([7046f86](https://github.com/masksrb/masks/commit/7046f862c774f05407d92cd19779f53bf0b62595))


### Refactoring

* **client:** HTTP.fetch is a GET through deliver with no read limit, and an embedded request's Host comes from Nonces.origin ([0398e13](https://github.com/masksrb/masks/commit/0398e135ba1a41fd56007709bb35aef900f14e57))

## [0.11.0](https://github.com/masksrb/masks/compare/gem/v0.10.0...gem/v0.11.0) (2026-10-13)


### Features

* **client:** a session holds its tokens to a DPoP key and proves it on every token request ([be3732c](https://github.com/masksrb/masks/commit/be3732cec2873fed75d8c70591f9bb1a2dcfb93c))
* **client:** a session runs the device flow and polls until somebody approves the code ([cd96836](https://github.com/masksrb/masks/commit/cd96836a9d97049f80b9efcf6eec8335e7650a6a))
* **client:** config.replay names one store of seen DPoP proofs for every process of a Rails app ([e3baf5a](https://github.com/masksrb/masks/commit/e3baf5a04b652ec2205bbc88004cb37b78ac9b0e))
* **client:** Masks::Client.embed answers an issuer's requests inside the process, for an app that mounts masks and signs in through it ([7473031](https://github.com/masksrb/masks/commit/74730318cd335a74207b1fea0156b646e61d74c1))
* **client:** Session#enroll asks masks for an enrollment token that a machine spends once to register its own key ([be52734](https://github.com/masksrb/masks/commit/be52734f7d470140749bf2f2d208d81ca85bc42d))
* **client:** Session#unenroll archives a machine the app enrolled and revokes its tokens ([2743890](https://github.com/masksrb/masks/commit/2743890063f1e3818f8acb29048bb549f1b94220))
* **server:** /manage, the sign-in pages, and the docs share one palette and one font stack ([17efe87](https://github.com/masksrb/masks/commit/17efe87c81c14d7541a37292bf58ba242836eca5))


### Fixes

* **client:** signing out everywhere returns through the handshake callback masks registered, so masks no longer refuses it ([6eb6e70](https://github.com/masksrb/masks/commit/6eb6e7067d43803f0ac8dcfbc04e2d8057ac2ca0))
* **client:** the gem speaks only https off loopback, reads at most 1 MB, and answers 503 when its replay store is down ([6c03a43](https://github.com/masksrb/masks/commit/6c03a430a500d3476e018cf650bf093ad2aca102))


### Documentation

* each language has a group under Reference, with an overview, a page per framework, and its API reference ([64b7837](https://github.com/masksrb/masks/commit/64b7837e0484d11ddd5b4d926fc4aa800c06ed81))
* each SDK keeps a TODO of the cleanups, security follow-ups, and testing left from the framework integrations ([4c4353b](https://github.com/masksrb/masks/commit/4c4353b63713700034c78f3d3c0b3b45ac7b50b3))


### Refactoring

* **server:** /manage derives its surfaces from the shared palette, and --label folds into --brass ([c00d32b](https://github.com/masksrb/masks/commit/c00d32b821cc99b8cbc2903a7a4c0c08aa2770bd))

## [0.10.0](https://github.com/masksrb/masks/compare/gem/v0.9.2...gem/v0.10.0) (2026-10-11)


### Features

* **client:** a sign-in can ask for a step-up scope the app offers, and masks grants it only to people whose scopes cover it ([84b43d8](https://github.com/masksrb/masks/commit/84b43d8c091440a5a9b75721b56f9ced27c9f82f))
* **client:** masked is the signed-in person in one object, read the same way from a session or a bearer token ([c2ad60c](https://github.com/masksrb/masks/commit/c2ad60cb5d2c795f2bf711e8650af5e1893aa0d2))
* **client:** masks_require_scope! guards an action with a step-up scope, sending its holder through masks once and refusing everyone else ([fce327e](https://github.com/masksrb/masks/commit/fce327edae9d6166e8bc163d85c4ca8e6548e1eb))
* **client:** privileges name what an action needs, and masked! checks them for a browser session or a bearer token alike ([97e998a](https://github.com/masksrb/masks/commit/97e998a68bf3365fc5ba72a99ca21cf66c6e500a))

## [0.9.2](https://github.com/masksrb/masks/compare/gem/v0.9.1...gem/v0.9.2) (2026-10-10)


### Documentation

* the examples name xixo, the resource server once called uris ([ca80f20](https://github.com/masksrb/masks/commit/ca80f20c9aea4ee6a3e7cd6c76c69425e4c800e3))

## [0.9.1](https://github.com/masksrb/masks/compare/gem/v0.9.0...gem/v0.9.1) (2026-10-04)


### Fixes

* **client:** an error the issuer sends back is shown rather than retried, and the engine tests hold the new callback behaviour ([36adb9b](https://github.com/masksrb/masks/commit/36adb9b57a2379b8d7ce1d16f2e04e8c244baa7d))

## [0.9.0](https://github.com/masksrb/masks/compare/gem/v0.8.0...gem/v0.9.0) (2026-10-04)


### ⚠ BREAKING CHANGES

* **client:** a connected app refuses reconnecting and disconnecting until config.manages is set, for example config.manages = ->(request, identity) { identity["sub"] == ENV["OWNER_SUB"] }.

### Fixes

* **client:** a resource server refuses a DPoP-bound token presented as Bearer, and checks the proof one presented as DPoP ([9a3fe8a](https://github.com/masksrb/masks/commit/9a3fe8adac09fd70a7059674d8c34333c8f3ff92))
* **client:** a return_to a browser would read as another host is refused, and signing out revokes the refresh token ([de27168](https://github.com/masksrb/masks/commit/de2716872955ba124a8a3ec1dbe07cb043fd0260))
* **client:** a sign-in callback this browser no longer holds goes on to the app or starts sign-in again, instead of ending on an error ([a1ba84c](https://github.com/masksrb/masks/commit/a1ba84c4a974897bdb80b1f32da5c0b72f83ca79))
* **client:** every resource in a process shares one store of seen DPoP proofs, and a refused proof is challenged with the DPoP scheme ([f8d1fe2](https://github.com/masksrb/masks/commit/f8d1fe2487e0705c914ea3d3ae7f686152cad6b3))
* **client:** only somebody config.manages approves can reconnect or disconnect a connected app ([5665129](https://github.com/masksrb/masks/commit/566512979dc00a36148de57b4ea9954fc68db10b))


### Documentation

* every guide, the reference prose, and the READMEs are checked against the code, shortened, and corrected ([94782d1](https://github.com/masksrb/masks/commit/94782d1fbfe363e90c40f0c728a241de9738e138))
* the plan holds only what is left, and the READMEs match the engine layout and the code ([1615722](https://github.com/masksrb/masks/commit/1615722f88ae5f7d19955ff686dcef9f64a6326f))


### Refactoring

* **client:** the issuer version check nothing called, Registry#urls and Verifier#tenant go ([6b8cf05](https://github.com/masksrb/masks/commit/6b8cf0550b96f6b1b3b415ff27f655f90614bdfe))
* **engine:** deleting and downloading an account share one check for a fresh sign-in, and PKCE uses the client's one base64url digest ([6c08fcf](https://github.com/masksrb/masks/commit/6c08fcf709a08dbafd0a551801eaf43a4c325b75))
* **engine:** one partial carries a tenant's email wording, one query loads it, and authorization_details narrow in one place ([1b2df29](https://github.com/masksrb/masks/commit/1b2df29380b2c2c8dc6b87d45d60b4ef23255b26))

## [0.8.0](https://github.com/masksrb/masks/compare/gem/v0.7.0...gem/v0.8.0) (2026-09-28)


### ⚠ BREAKING CHANGES

* a resource server on an older gem still accepts the new tokens, but this gem refuses access tokens from a server that does not type them.

### Features

* an access token is typed at+jwt, and nothing takes a token of another type in its place ([d0b4cfd](https://github.com/masksrb/masks/commit/d0b4cfdf802053359695495d417225e3a1578302))
* **client:** a Rails app lists the organizations a person belongs to and links them to another ([7f0d223](https://github.com/masksrb/masks/commit/7f0d2237799e04551d2c403de695c704e5455db8))
* **client:** a Rails app names the organization a person signs in to, reads their role, and keeps pages and APIs to members in a role ([579cecc](https://github.com/masksrb/masks/commit/579ceccac1c0137dfa1ed7a3894dea61e5cdd67e))
* **client:** a session signs its own client assertions, and asks for a token of its own ([614248b](https://github.com/masksrb/masks/commit/614248b70a3ee517fbd3c1f7151b66ec6406b487))
* **client:** an exchange hands over an ID token or an actor token ([6b67766](https://github.com/masksrb/masks/commit/6b67766ce275b9578d575349256638adddd5a599))
* **client:** the session says where the person manages their account, as account_url ([1d36e1d](https://github.com/masksrb/masks/commit/1d36e1d4daa8c5acfc9133a1896aa9384771dbd6))


### Documentation

* Rails apps covers client, server, and engine mode ([41454a2](https://github.com/masksrb/masks/commit/41454a242438e4df246dcbc4dce94b6d8a022239))


### Refactoring

* **client:** an organization key is checked in one place, and a refresh renews the whole identity from userinfo ([b349aae](https://github.com/masksrb/masks/commit/b349aaec4dd5c9790c72dd1dc8f91016a2adceea))

## [0.7.0](https://github.com/masksrb/masks/compare/gem/v0.6.0...gem/v0.7.0) (2026-09-13)


### ⚠ BREAKING CHANGES

* **client:** Masks::Client::Introspection#username is now #nickname.

### Features

* **client:** an app can act on a logout the issuer tells it about ([4d0b7f7](https://github.com/masksrb/masks/commit/4d0b7f77a74b0e416dda3e90413ad989a909f344))
* **client:** an app that delegates asks its handshake for masks:delegate: and the token exchange ([912e856](https://github.com/masksrb/masks/commit/912e856b00a9f27d59af861cdb35da518fa862bc))
* **client:** an app that delegates registers where connecting a person's account comes back to ([738fba6](https://github.com/masksrb/masks/commit/738fba67e544f7c8a9a15cd55befbd66696b707b))
* **client:** an unconnected app walks straight into the handshake ([040388e](https://github.com/masksrb/masks/commit/040388e188653f67ef7a59bc0aa9aef02ec351b2))
* **server:** an application is let use somebody's account elsewhere through a delegation ([4b7048c](https://github.com/masksrb/masks/commit/4b7048cb8ac4e174b9359a070b7a2d942a1c410d))


### Fixes

* **client:** back-channel logout says 501 when the app does nothing about it ([60e1125](https://github.com/masksrb/masks/commit/60e1125c02adec7c822c6d3757210e825bb66cfc))


### Documentation

* hold the copyright as the masks authors ([cffdeb5](https://github.com/masksrb/masks/commit/cffdeb59f14eb02f6a9513d5f7cda21ebaee2171))
* READMEs that match the code, and a server one that is not the scaffold ([e0148e1](https://github.com/masksrb/masks/commit/e0148e14e0092731bcd095bc0fc22a1589c3acc0))
* references are generated from the code that defines them ([ba74550](https://github.com/masksrb/masks/commit/ba745501e651b797948e5abd5640a1825616100c))
* the gem reference survives rdoc 8, and lists what a Concern adds ([36df12e](https://github.com/masksrb/masks/commit/36df12e72cc52f5db650d16778ecc501bf9db14a))
* the rose window is the site's logo, favicon and hero, and heads every README ([72176e4](https://github.com/masksrb/masks/commit/72176e49c81bc0a5d6730f3b9e5eaa693db8a659))


### Refactoring

* **client:** an introspection answers a nickname, not a username ([f23dff5](https://github.com/masksrb/masks/commit/f23dff537320982d42a8e4823bea784a3d80ec33))
* comments are gone; the code says what it does ([0fc8e6a](https://github.com/masksrb/masks/commit/0fc8e6a4692e3f09831514b6d167c3e23d7db419))
* every suite is named for what it proves, under one test directory ([315b371](https://github.com/masksrb/masks/commit/315b371e64baa4441014669744a61c88341d27c7))
* rename the example tenant from jons to demo ([aef32a6](https://github.com/masksrb/masks/commit/aef32a670b4b3c696089c07bf15103e1d981eb00))
* **server:** delegation shares what sign-in and linking already had, and asks the database less ([44b8c4d](https://github.com/masksrb/masks/commit/44b8c4d303dfcc6de60f98d7824c544bd67e347c))
* take the owner's domain out of the boundary check ([df580ee](https://github.com/masksrb/masks/commit/df580ee1fb5820d30a57a88f3aa9825c97682725))

## [0.6.0](https://github.com/masksrb/masks/compare/gem-v0.5.0...gem/v0.6.0) (2026-09-05)


### Features

* **server:** a namespace is a grant, so an app can grow its own scopes ([4e816e4](https://github.com/masksrb/masks/commit/4e816e4456de9cc05601b8eaa03773788e3178bb))
* **server:** people, avatars, and one page instead of three ([d50c444](https://github.com/masksrb/masks/commit/d50c4440812fc1c3a92e926ff6d533b9a69dae2a))


### Fixes

* **client:** an app whose issuer forgot it asks to be reconnected ([6956972](https://github.com/masksrb/masks/commit/695697233ca1ce35fa8b29ea74e58dd0d762b0a5))

## 0.5.0 — unreleased

First release carrying the consumer half in full. 0.4.0 predates the split described in
`plans/019` and should not be used.

- Discovery, PKCE authorization, token exchange, and token verification against a masks issuer.
- Rack middleware for a resource server.
- A Rails engine, mounted by the consuming app, covering the consumer half of the code flow.
- `rails generate masks:install`.
- `config.store` falls back to a default credential store instead of raising.

## 0.4.0

Withdrawn. An earlier design, published 2024-04-11 and marked "DO NOT USE".
