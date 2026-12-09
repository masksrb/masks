# Changelog

## [2.7.0](https://github.com/masksrb/masks/compare/client-v2.6.1...client-v2.7.0) (2026-12-09)


### Features

* every SDK accepts tokens signed with ES384 on P-384 ([b0c2235](https://github.com/masksrb/masks/commit/b0c22353c3b878600ae4c9bd85d47e56ee6ed3a8))
* every SDK checks ID, access, and logout tokens signed with ML-DSA-65 where the platform can ([1d8f8de](https://github.com/masksrb/masks/commit/1d8f8de974e5cb33f20de0726af2d5f0eda5ccc0)), closes [#271](https://github.com/masksrb/masks/issues/271)
* new SDK keys for client assertions and DPoP proofs are P-384 ([ee81d8f](https://github.com/masksrb/masks/commit/ee81d8f033487ea142e584e219088c7947ad59d8))


### Fixes

* a token whose algorithm does not fit the published key ends as not_signed_by in every SDK ([a937c91](https://github.com/masksrb/masks/commit/a937c919b2b490641e210a90bb171448500708ea))

## [2.6.1](https://github.com/masksrb/masks/compare/client-v2.6.0...client-v2.6.1) (2026-11-29)


### Fixes

* every package runs on this month's dependencies, Ruby 4.0.10, Node 26.13.1, and biome 2.6 ([3fbbe01](https://github.com/masksrb/masks/commit/3fbbe01ae9ef6b31e2aa167bc7b8377ab06faa20))

## [2.6.0](https://github.com/masksrb/masks/compare/client-v2.5.1...client-v2.6.0) (2026-11-02)


### Features

* **web:** @masks/client checks every ID token case in the shared contract, and accepts ES256 ID tokens ([ed1f7a2](https://github.com/masksrb/masks/commit/ed1f7a22704dad5cbb876732fe5ad7f095a19f5b))
* **web:** @masks/client raises Refused, InvalidToken, and Insecure from the shared error table, and hasCode replaces the per-code classes ([d7378f4](https://github.com/masksrb/masks/commit/d7378f4790fea6b9d601a3941babbb1c27e98682))


### Documentation

* the Errors page lists the shared token checks, and the parity grid proves every SDK passes them ([b4dc3ad](https://github.com/masksrb/masks/commit/b4dc3ad1285464a1a54d4281b2b9ae4af05820e1))

## [2.5.1](https://github.com/masksrb/masks/compare/client-v2.5.0...client-v2.5.1) (2026-10-19)


### Fixes

* **web:** an error code from the server picks only a known error kind, never a property inherited by every object ([0039c85](https://github.com/masksrb/masks/commit/0039c853c684818c4e63ac6d4682e8821a174e07))

## [2.5.0](https://github.com/masksrb/masks/compare/client-v2.4.1...client-v2.5.0) (2026-10-14)


### Features

* **web:** a static site signs people in with no server, naming itself to masks through a client metadata document the Vite plugin writes ([02c0695](https://github.com/masksrb/masks/commit/02c0695ba26c287e30c6885be83b52cab81c8dac))


### Documentation

* comments and pages no longer claim what masks stopped doing ([e0b1ba0](https://github.com/masksrb/masks/commit/e0b1ba0b71ccae8683b605f9442ee16c4afb5dd4))
* every guide, SDK reference, and README says what masks does now, in fewer words ([7046f86](https://github.com/masksrb/masks/commit/7046f862c774f05407d92cd19779f53bf0b62595))
* **web:** the README names every backend that serves session mode and the SDKs that cover server work ([23da132](https://github.com/masksrb/masks/commit/23da132201c24318bcd11e547b81d973212cdaca))


### Refactoring

* **web:** Person is Actor in @masks/client, as masks names it everywhere else ([f356bd6](https://github.com/masksrb/masks/commit/f356bd64785e5ddb43baf7764b824f044beb3a49))
* **web:** session.ts drops an unused import and the browser test sorts its imports, so the lint job passes ([e59902b](https://github.com/masksrb/masks/commit/e59902b390d6667e11ad4ab3e5ad61c3139017ea))
* **web:** the client document is always at /oauth/client.json, logout touches IndexedDB only for DPoP, and one connection holds the key ([570dd80](https://github.com/masksrb/masks/commit/570dd80739c007b691a246a19ce8cb76bb0c0154))

## [2.4.1](https://github.com/masksrb/masks/compare/client-v2.4.0...client-v2.4.1) (2026-10-13)


### Documentation

* each language has a group under Reference, with an overview, a page per framework, and its API reference ([64b7837](https://github.com/masksrb/masks/commit/64b7837e0484d11ddd5b4d926fc4aa800c06ed81))

## [2.4.0](https://github.com/masksrb/masks/compare/client-v2.3.0...client-v2.4.0) (2026-10-11)


### Features

* **web:** the browser client binds tokens to a DPoP key it cannot export, calls APIs through fetch(), and raises errors with a class per kind ([4d03eca](https://github.com/masksrb/masks/commit/4d03eca3c1eae3a01f88c929cb289f1a55ec6275))

## [2.3.0](https://github.com/masksrb/masks/compare/client-v2.2.0...client-v2.3.0) (2026-10-11)


### ⚠ BREAKING CHANGES

* a resource server on an older gem still accepts the new tokens, but this gem refuses access tokens from a server that does not type them.

### Features

* an access token is typed at+jwt, and nothing takes a token of another type in its place ([d0b4cfd](https://github.com/masksrb/masks/commit/d0b4cfdf802053359695495d417225e3a1578302))
* **client:** the session says where the person manages their account, as account_url ([1d36e1d](https://github.com/masksrb/masks/commit/1d36e1d4daa8c5acfc9133a1896aa9384771dbd6))
* **server:** managers can hold read, support, or security roles instead of every permission, and each mutation names the least it needs ([9757385](https://github.com/masksrb/masks/commit/9757385c1ca2860a0680f98f4bc80ac646dbd1ae))
* **web:** a Person component renders who is signed in, for React and Svelte ([2fab015](https://github.com/masksrb/masks/commit/2fab015632044f8b14a0bb799b73e23a21500605))
* **web:** an app lists every organization a person belongs to and switches them to another ([b80f9ea](https://github.com/masksrb/masks/commit/b80f9eaae30b996acce7a46dbd2f16c7d8089b05))
* **web:** an app names the organization a person signs in to, and reads their role from the account ([7a1da42](https://github.com/masksrb/masks/commit/7a1da427ca99063be39ec95708a94308654150b0))


### Fixes

* **web:** refreshes made at the same time share one request, so the browser client no longer signs a person out by presenting a refresh token twice ([1879feb](https://github.com/masksrb/masks/commit/1879feb72a2268fd8793a123917bb46b36ca0a29))


### Documentation

* every guide, the reference prose, and the READMEs are checked against the code, shortened, and corrected ([94782d1](https://github.com/masksrb/masks/commit/94782d1fbfe363e90c40f0c728a241de9738e138))
* Rails apps covers client, server, and engine mode ([41454a2](https://github.com/masksrb/masks/commit/41454a242438e4df246dcbc4dce94b6d8a022239))
* the examples name xixo, the resource server once called uris ([ca80f20](https://github.com/masksrb/masks/commit/ca80f20c9aea4ee6a3e7cd6c76c69425e4c800e3))
* the plan holds only what is left, and the READMEs match the engine layout and the code ([1615722](https://github.com/masksrb/masks/commit/1615722f88ae5f7d19955ff686dcef9f64a6326f))


### Refactoring

* **web:** session.ts stops re-exporting types index.ts takes from types.ts ([a5cb37c](https://github.com/masksrb/masks/commit/a5cb37c98f0da132f7d423197f937e755ed85a4e))

## [2.2.0](https://github.com/masksrb/masks/compare/client-v2.1.0...client-v2.2.0) (2026-09-13)


### Features

* **client:** the browser package builds on typescript 7 ([85975ce](https://github.com/masksrb/masks/commit/85975cebe1e393f6e283bc1531f5843fd886d674))
* **client:** verifyIdToken's options type is exported ([3220524](https://github.com/masksrb/masks/commit/3220524a1507a78348aa1625fac1937ff7803a69))
* the server is published as a container image ([16630a8](https://github.com/masksrb/masks/commit/16630a8e71c5244e404d4f7d7a3a8dc016117eb2))


### Fixes

* **client:** a key the issuer rotated in is found even while the browser holds a cached key set ([b4a1a9f](https://github.com/masksrb/masks/commit/b4a1a9fbf2cb176da5fc41f68c29a610cda5d00f))


### Documentation

* hold the copyright as the masks authors ([cffdeb5](https://github.com/masksrb/masks/commit/cffdeb59f14eb02f6a9513d5f7cda21ebaee2171))
* READMEs that match the code, and a server one that is not the scaffold ([e0148e1](https://github.com/masksrb/masks/commit/e0148e14e0092731bcd095bc0fc22a1589c3acc0))
* references are generated from the code that defines them ([ba74550](https://github.com/masksrb/masks/commit/ba745501e651b797948e5abd5640a1825616100c))
* the rose window is the site's logo, favicon and hero, and heads every README ([72176e4](https://github.com/masksrb/masks/commit/72176e49c81bc0a5d6730f3b9e5eaa693db8a659))


### Refactoring

* rename the example tenant from jons to demo ([aef32a6](https://github.com/masksrb/masks/commit/aef32a670b4b3c696089c07bf15103e1d981eb00))

## [2.1.0](https://github.com/masksrb/masks/compare/client-v2.0.0...client-v2.1.0) (2026-09-05)


### Features

* **server:** people, avatars, and one page instead of three ([d50c444](https://github.com/masksrb/masks/commit/d50c4440812fc1c3a92e926ff6d533b9a69dae2a))

## 2.0.0 — unreleased

First real release. Session mode against a backend-for-frontend, and the PKCE code flow in the
browser.

The major version is not continuous with 1.0.0: that version was a name reservation published
2025-02-06, containing a single 209-byte stub and no client at all. Anything resolving `^1.0.0`
is resolving the placeholder, which is why this release does not continue that line.

## 1.0.0

Withdrawn. A name reservation, not an implementation.
