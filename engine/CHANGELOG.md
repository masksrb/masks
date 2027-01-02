# Changelog

## [0.32.1](https://github.com/masksrb/masks/compare/masks-server-v0.32.0...masks-server-v0.32.1) (2027-01-02)


### Performance

* **server:** background jobs run on threads inside the web server ([94066e0](https://github.com/masksrb/masks/commit/94066e0e3678a9654f8cd101a55ebe57752e5da6))

## [0.32.0](https://github.com/masksrb/masks/compare/masks-server-v0.31.0...masks-server-v0.32.0) (2027-01-02)


### Features

* an app signs in once above its organizations and reaches each one with its refresh token ([3ee6e87](https://github.com/masksrb/masks/commit/3ee6e87d50b4bce73e8abc40fd31e74db2d3607a))
* **server:** an app creates an organization for a person it has signed in ([0aadc83](https://github.com/masksrb/masks/commit/0aadc83b223e2c42312ae29116507293da498730))

## [0.31.0](https://github.com/masksrb/masks/compare/masks-server-v0.30.0...masks-server-v0.31.0) (2026-12-31)


### Features

* an app with an address for each organization gets a front door, machines, and logout for each one ([fc288b0](https://github.com/masksrb/masks/commit/fc288b085d5841d5780df010f2ca4ceb707f12fd)), refs [#324](https://github.com/masksrb/masks/issues/324) [#325](https://github.com/masksrb/masks/issues/325)
* **server:** a tenant can be created while masks runs, and claiming can be turned off ([524e05c](https://github.com/masksrb/masks/commit/524e05c494c309f1a8a070eca068dfad7d9c14b4))
* **server:** a tenant can set a background color for its pages ([561fa41](https://github.com/masksrb/masks/commit/561fa4196a1ea092b0e7bd04f5180c25d9680b65))
* **server:** a theme named _all.css applies to every tenant ([97ea4dd](https://github.com/masksrb/masks/commit/97ea4dd668c2a6eb313f6fae078ae79e9bae5006))
* **server:** one connection serves every organization at an address of its own ([de7b00d](https://github.com/masksrb/masks/commit/de7b00dc509bf7ac63f2a5d97922da4ed2ffe771))


### Fixes

* **server:** the background color column is wide on MySQL ([0ee7c1e](https://github.com/masksrb/masks/commit/0ee7c1e108353b82e2d6b20fd4205851c789545c))
* signing out reaches an app's front door, and the front door reads memberships fresh ([576af6d](https://github.com/masksrb/masks/commit/576af6d201693af1dd07ed00cbb55ec768b4350c))

## [0.30.0](https://github.com/masksrb/masks/compare/masks-server-v0.29.3...masks-server-v0.30.0) (2026-12-30)


### Features

* **engine:** a route mask names a sign-in policy, and with: is gone ([1dfcb63](https://github.com/masksrb/masks/commit/1dfcb63077f9f0ba924b2dceaf9ce98c8a53a3af))


### Fixes

* **engine:** a path's idle limit counts the longest gap since the last sign-in ([86cb615](https://github.com/masksrb/masks/commit/86cb61519b73d8c1b84f322bd6216d84359561d5))
* **engine:** a path's policy ends an idle session, and never offers a factor the tenant does not ([6c401ec](https://github.com/masksrb/masks/commit/6c401ec4fa6007a82123d511feb0a19c3c1e183f))
* **server:** four settings forms lose their last paragraphs ([ba53e1b](https://github.com/masksrb/masks/commit/ba53e1b420dc7bcf0f6f6d09c7bd48fdf05b61f6))
* **server:** the policy form explains itself in tooltips, not paragraphs ([65f8a15](https://github.com/masksrb/masks/commit/65f8a15364b7ef5eb21547cc859fb7e263cbfec3))
* **server:** the policy form opens with four sections, and fits a phone ([409f4c9](https://github.com/masksrb/masks/commit/409f4c92e81c59cab8d83e1bec47910b49f1c146))
* **server:** the policy form shows choices as chips and one setting per line ([cd65260](https://github.com/masksrb/masks/commit/cd65260be5940a4998a49c36f1dc264192f2f9ca))
* **server:** the provider form's first section is Name and key ([54f600a](https://github.com/masksrb/masks/commit/54f600aaa36b90f04adde94c74f29837670d910e))
* **server:** the settings pages show less text and fewer sections ([2b4e4f0](https://github.com/masksrb/masks/commit/2b4e4f00139633fc2acf809228a671f4556042ba))

## [0.29.3](https://github.com/masksrb/masks/compare/masks-server-v0.29.2...masks-server-v0.29.3) (2026-12-21)


### Fixes

* **engine:** a localhost redirect_uri registered without a port matches any port, so Claude Code can sign in ([90c08b6](https://github.com/masksrb/masks/commit/90c08b69409930709cd67c1af1042b88a923deac))

## [0.29.2](https://github.com/masksrb/masks/compare/masks-server-v0.29.1...masks-server-v0.29.2) (2026-12-20)


### Fixes

* **client:** the two install generators never mount at the same path ([4e82357](https://github.com/masksrb/masks/commit/4e823576cb47ebbee2a1dd27872905cc9284f242)), refs [#309](https://github.com/masksrb/masks/issues/309)
* **engine:** a mask never sends a person to a sign-in page that is not there ([76aa1cf](https://github.com/masksrb/masks/commit/76aa1cfd32f84e2b1ee3dc10119069588bf6a32d)), refs [#308](https://github.com/masksrb/masks/issues/308)
* **engine:** server mode shows its sign-in page in an API-only app ([84f0760](https://github.com/masksrb/masks/commit/84f07603e7caaf3e68bab7249d99573eae02c8c6)), refs [#307](https://github.com/masksrb/masks/issues/307)

## [0.29.1](https://github.com/masksrb/masks/compare/masks-server-v0.29.0...masks-server-v0.29.1) (2026-12-20)


### Fixes

* **engine:** a mask holds for every reading of a path, and every mask in a controller counts ([5d8ae90](https://github.com/masksrb/masks/commit/5d8ae90c3547bf9c7409f6c3cdb64bea78e554ec))
* **engine:** the install generator catches a superuser on a new app, and says only what it did ([9d46204](https://github.com/masksrb/masks/commit/9d462044c5e6030640291f3ad9f8430e78342ba1))

## [0.29.0](https://github.com/masksrb/masks/compare/masks-server-v0.28.2...masks-server-v0.29.0) (2026-12-19)


### Features

* an app adds permissions with Face ID, without opening a page ([706be2c](https://github.com/masksrb/masks/commit/706be2c838cc90f80f788b20cb4368cfdcac3530))

## [0.28.2](https://github.com/masksrb/masks/compare/masks-server-v0.28.1...masks-server-v0.28.2) (2026-12-19)


### Fixes

* **engine:** a controller's mask answers 401 to a signed-out request that is not for a page ([d3dbe4d](https://github.com/masksrb/masks/commit/d3dbe4d99dbe7170e28d61a21bf0b17627f6f4d0))
* **engine:** every route mask over a path counts, and a masked path covers its formats ([9bff008](https://github.com/masksrb/masks/commit/9bff0088ccb641756e418f03bc4b2975d3103a6b))

## [0.28.1](https://github.com/masksrb/masks/compare/masks-server-v0.28.0...masks-server-v0.28.1) (2026-12-19)


### chore

* **masks-server:** Synchronize server versions

## [0.28.0](https://github.com/masksrb/masks/compare/masks-server-v0.27.0...masks-server-v0.28.0) (2026-12-19)


### Features

* **engine:** a sign-in policy can require attested passkeys, list the models it accepts, and refuse compromised ones ([fc641d5](https://github.com/masksrb/masks/commit/fc641d537da133617dab545c3086de50c38a4205)), refs [#172](https://github.com/masksrb/masks/issues/172)
* **engine:** an import takes argon2id and PBKDF2 hashes, from Authelia or Keycloak, and replaces each at first sign-in ([ece22a2](https://github.com/masksrb/masks/commit/ece22a2d9af3fed67bba09d91e4963447ce34a46)), refs [#169](https://github.com/masksrb/masks/issues/169)
* **engine:** SCIM takes bulk requests, with failOnErrors and bulkId references in any order ([cca468f](https://github.com/masksrb/masks/commit/cca468f2424585de766befe8bf2335bd270806dc)), refs [#169](https://github.com/masksrb/masks/issues/169)
* **manage:** managers define profile fields, choose what a client gets, and look after Linux accounts ([0d2c8c1](https://github.com/masksrb/masks/commit/0d2c8c13563a6cbf8db58aabeb3b5b8f64874cdb))
* **manage:** settings export the tenant to a file, and show what a file changes before importing it ([0d09d84](https://github.com/masksrb/masks/commit/0d09d843a98bc4ee416ed6b5b1dc80842eb9b588)), refs [#171](https://github.com/masksrb/masks/issues/171)
* **server:** /manage sets a policy's passkey rules, and counts who they lock out before they are saved ([5b1d9ff](https://github.com/masksrb/masks/commit/5b1d9ff6e32d5244fc93b6c754dc2c5354e25be7)), refs [#172](https://github.com/masksrb/masks/issues/172)
* **server:** a client can hold a manage role of its own and use the manage API ([5d0c6d9](https://github.com/masksrb/masks/commit/5d0c6d9447cf82374773a4547d4dbc89dd76be3b))
* **server:** a tenant is exported to one file and imported from it, through the manage API or bin/tenant ([b9c0d89](https://github.com/masksrb/masks/commit/b9c0d89a7081f37640fbb42741f01479217b628b))
* **server:** a tenant keeps its own profile fields, and a client gets only the ones it was given ([e124050](https://github.com/masksrb/masks/commit/e124050798a4ed69080b2c0240d833133025b392))
* **server:** an app in MASKS_CONFIG can be given manage roles ([a00499e](https://github.com/masksrb/masks/commit/a00499efdd433919f86285276107e8cfad40c55d))
* **server:** LDAP serves Linux accounts with lasting ids, and people keep SSH keys on their account ([62d1a2c](https://github.com/masksrb/masks/commit/62d1a2c7cecefa7b7d56fa308d917df51e227737))
* **server:** manage roles are granted on a client's Access tab ([3731254](https://github.com/masksrb/masks/commit/373125406515cb81da2b624d9d0400f6d6c17386))
* **server:** presets, senders, provider protocols, and login steps are added without forking masks ([0a96204](https://github.com/masksrb/masks/commit/0a96204385eb3f9c7a8e1c9bffbc61be0c55f4b9)), refs [#156](https://github.com/masksrb/masks/issues/156)
* **server:** the file MASKS_CONFIG names sets up a whole tenant, and prunes what it no longer names ([78a4b9d](https://github.com/masksrb/masks/commit/78a4b9d01f86e33bafaa93f35b89c7d3089aaffc))


### Fixes

* **engine:** MySQL keeps long strings, exact grants, and accents, and retries a first migration ([bdd7400](https://github.com/masksrb/masks/commit/bdd74002bb8d5c3cd7b9fa42804286e5f95d74d9))
* **server:** activity labels the manage roles a new client was given ([d250b48](https://github.com/masksrb/masks/commit/d250b48d1101f7aaa2baf942d69157f5d79b6e01))
* **server:** activity names the fingerprint and key of an SSH key or a profile field ([406652b](https://github.com/masksrb/masks/commit/406652b1b7793111a26a626356cd64522ec2f997))
* **server:** an app a file moves to a signed key lets go of its old secret ([26b1638](https://github.com/masksrb/masks/commit/26b1638f57d98fa2f81496285e16be03d10df983))
* **server:** LDAP never serves a Linux group or account under a name that servers trust, such as sudo ([4e8d0d5](https://github.com/masksrb/masks/commit/4e8d0d5f596de534891c6534e1b5bb6739fefb8b))
* **server:** the mail health check connects to the address it checked ([52f5a81](https://github.com/masksrb/masks/commit/52f5a81f2e82a4a2623dfeb49789b0672e500f36))
* **server:** the preset catalog sees a protocol registered after it was first read ([1d5e066](https://github.com/masksrb/masks/commit/1d5e06666feb14e45d3fda4d1d9824c4e06bc5ef))


### Refactoring

* **server:** a provider holds its settings, and Federation makes its requests ([02ff77d](https://github.com/masksrb/masks/commit/02ff77dad38c236d263abab81f3d965cc5aaff2a)), refs [#152](https://github.com/masksrb/masks/issues/152)
* **server:** update_tenant takes one input object, and the refresh grant has a policy of its own ([65d924b](https://github.com/masksrb/masks/commit/65d924bc7c7ce8ae07414f6e272be71e10041ef0)), refs [#157](https://github.com/masksrb/masks/issues/157)

## [0.27.0](https://github.com/masksrb/masks/compare/masks-server-v0.26.0...masks-server-v0.27.0) (2026-12-19)


### Features

* **engine:** masks keeps its tables in MySQL 8.4 too, and triggers keep each tenant's rows apart there ([01a57c6](https://github.com/masksrb/masks/commit/01a57c6ea00c2bb506c4e4140dd07a04aea9f855))


### Fixes

* **engine:** a Rails app with masks in it runs its own tests, and builds its assets and its Docker image ([66baca5](https://github.com/masksrb/masks/commit/66baca5f1fe82123cc07ca27eb77cf00ccb41c08))
* **engine:** a SQLite server that lost a tenant guard gets it back from db:migrate and db:prepare ([27c2429](https://github.com/masksrb/masks/commit/27c2429be33d79984bd453d84a8e6ffdae679fa8))
* **engine:** masks refuses to serve as a MySQL user that holds TRIGGER through a role, and leaves an engine host's own MySQL tables alone ([1b1403e](https://github.com/masksrb/masks/commit/1b1403ea74cf745e70405f65906ceee254d27066))
* **engine:** the sign-in pages are in words for a browser set to US English inside a Rails app ([117ce6b](https://github.com/masksrb/masks/commit/117ce6b12b68b7bb6f8ccdab551f24acf1bb0d0d))
* **engine:** two requests that bring the same new replay id at once on MySQL find one first sighting, and neither ends in a deadlock ([17d0d44](https://github.com/masksrb/masks/commit/17d0d44360307c0706ac035ea11cd5b049abc344))


### Documentation

* **rails:** examples for groups and scopes, Google sign-in, and the sign-in view ([5de6d90](https://github.com/masksrb/masks/commit/5de6d900e9c7f299549a1a13c4dce92eee46e6ba))


### Refactoring

* **engine:** the scope and email domain queries build their SQL from constants, so Brakeman passes on main again ([b67cc4f](https://github.com/masksrb/masks/commit/b67cc4f36b623a21a68c2d9aa2d30fa2c2568912))

## [0.26.0](https://github.com/masksrb/masks/compare/masks-server-v0.25.0...masks-server-v0.26.0) (2026-12-15)


### Features

* **engine:** access tokens, client keys, DPoP proofs, and passkeys take ML-DSA-65 ([278f816](https://github.com/masksrb/masks/commit/278f8164e05665a324ff8fa5d12ed05a0e458b69))


### Fixes

* **engine:** a browser session belongs to the tenant that wrote it, and starts over on any other tenant's host ([6ce2b89](https://github.com/masksrb/masks/commit/6ce2b893c3cb31d965c06b1b6d02934badf02c94))
* **engine:** a session from before tenant marking keeps its form token when it starts over, so an open form still submits after an upgrade ([a1415ff](https://github.com/masksrb/masks/commit/a1415ff736e72359e314521316b6a59dc5dcbaa3))

## [0.25.0](https://github.com/masksrb/masks/compare/masks-server-v0.24.0...masks-server-v0.25.0) (2026-12-15)


### Features

* **engine:** every log line names its tenant and route, queries name what ran them, and MASKS_LOG_FORMAT=json writes JSON ([a7d67d4](https://github.com/masksrb/masks/commit/a7d67d4d5d098a2f88df50417d7934895242d40c)), refs [#199](https://github.com/masksrb/masks/issues/199)
* **engine:** masks runs on SQLite, and triggers and a check on every record keep its tenants apart there ([ad8c820](https://github.com/masksrb/masks/commit/ad8c820911898d968f847a17e13fb71b214580e9))
* **server:** the image runs a Puma worker for each CPU it may use, up to 4, and LDAP keeps database connections of its own ([d5b7425](https://github.com/masksrb/masks/commit/d5b74255db66b84627b4852512e07ccd797da0e5)), refs [#198](https://github.com/masksrb/masks/issues/198)


### Fixes

* **engine:** a JSON list column holding something else matches nothing on Postgres, and SQLite's UUID default cannot overflow ([b98cc9c](https://github.com/masksrb/masks/commit/b98cc9c02efa1bcc7df8c8dd714423190297c948))
* **engine:** a tenant's own lists are read only inside that tenant, and destroying a tenant switches into it first ([e5ec7e6](https://github.com/masksrb/masks/commit/e5ec7e664d4f1e4922fe2143096601e91d170c8b))
* **engine:** event times read in the manager's own time zone, every detail the console records has a label, and the device list says when it stops at 100 ([d53dde4](https://github.com/masksrb/masks/commit/d53dde4f6e0c32d7d4de49c742d8aeb946dbc370))
* **engine:** SQLite reads a JSON column that holds no list as an empty one, and each SQL fragment comes whole from Dialect ([c61500f](https://github.com/masksrb/masks/commit/c61500f9206eeae312cc3a6ee5501c16c7620538))
* **server:** /metrics adds up every Puma worker, queries carry no comments, and LDAP writes its replies after giving back its database slot ([3bc3cbe](https://github.com/masksrb/masks/commit/3bc3cbe26c7e225ac51b5e9e5b252e4f2d8914ea))


### Performance

* **engine:** a client's right secret is checked with a keyed SHA-256, so the token, introspection, and revocation endpoints stop spending 230 ms in bcrypt ([713da9f](https://github.com/masksrb/masks/commit/713da9f185b2de24751ca7b78c3f9442de484b17))


### Refactoring

* the code spells in American English, and ./dev fmt refuses the British forms ([2bd0f8d](https://github.com/masksrb/masks/commit/2bd0f8d285d9a2b25b58ce833999d50afd3c19ad)), refs [#153](https://github.com/masksrb/masks/issues/153)

## [0.24.0](https://github.com/masksrb/masks/compare/masks-server-v0.23.0...masks-server-v0.24.0) (2026-12-14)


### Features

* **engine:** a controller reads the token that passed, and a test sends one or reads the audit log ([68eca8d](https://github.com/masksrb/masks/commit/68eca8de58df9cdde1924ecc696c22b9cae8adc6))
* **engine:** a Rails app's records and jobs reach their actors inside the tenant ([5576b43](https://github.com/masksrb/masks/commit/5576b43954b4410faed4e8481b54645a201cee19))
* **engine:** a route mask with a scope refuses a signed-in person who does not hold it ([171db72](https://github.com/masksrb/masks/commit/171db722956d1777311e8c3ec22a945a776d334f))
* **engine:** a setting comes from the app's credentials when the environment leaves it unset ([f6cd17d](https://github.com/masksrb/masks/commit/f6cd17d2c2b4a20cde026e7089e1292e685e7c02))
* **engine:** every event is a notification, caught failures reach Rails.error, and /up and /metrics answer under the mount ([36968b2](https://github.com/masksrb/masks/commit/36968b2653f324b991ed1311280d9ff8b07fa61e))
* **engine:** masks:tenants names each tenant whose signing key is past its rotation or missing ([38d35b0](https://github.com/masksrb/masks/commit/38d35b0ac3dc56879c12222513ccad339c7b08d4)), refs [#151](https://github.com/masksrb/masks/issues/151)
* **engine:** masks:views, masks:mailer, and masks:client generators copy the views and declare a client ([46d198e](https://github.com/masksrb/masks/commit/46d198ec62ea01698084924d8e63d4778ea05965))
* **engine:** Masks.import brings accounts over from Devise with their passwords ([33921b8](https://github.com/masksrb/masks/commit/33921b80d404ca9e30e37636e6ae4a2408cbc792))
* **engine:** sign-in and signup can ask for a captcha from Prosopo Procaptcha ([#269](https://github.com/masksrb/masks/issues/269)) ([e4a03d1](https://github.com/masksrb/masks/commit/e4a03d1a6c4537f3b7c04028f8f5e57212b19ea4))
* **engine:** the activity log says each event's details in plain words, and the overview and device list read at a glance ([0ddbdba](https://github.com/masksrb/masks/commit/0ddbdba2d9ff45503f15f43e1cc9890aca7a5e98))
* **engine:** the overview puts recent activity under a shorter sign-in chart that leads with the period's total ([7fb1d0e](https://github.com/masksrb/masks/commit/7fb1d0e4e090d8973df68eade7cff368cbccb3d4))
* **server:** a client holding masks:signup creates accounts through POST /signup ([810d129](https://github.com/masksrb/masks/commit/810d129779573d2897ccec57e47b76b7e728ffe5))


### Fixes

* **engine:** a Prosopo answer that names no host is refused ([a76f9d7](https://github.com/masksrb/masks/commit/a76f9d7436fc98486c7bb0977ea03c0c784f3985))
* **engine:** an app's event subscriber cannot stop masks' own deliveries, and credentials are checked like variables ([226a683](https://github.com/masksrb/masks/commit/226a6832e90a4e5f1b0dc4e2fc7ec5a1810b5f00))
* **server:** an unused signup transfer ends its session, and the signup limit counts clients ([3bb9174](https://github.com/masksrb/masks/commit/3bb9174b605193bd29d266c5b1346b69fdafa3f8))
* **server:** the signup endpoint refuses a hidden sign-in policy ([6ae935d](https://github.com/masksrb/masks/commit/6ae935db341350eea010cbe2199d1d42694cb67a))


### Performance

* **server:** a breached-password range is cached for a day, and a refused signup skips the lookup ([0bd73f5](https://github.com/masksrb/masks/commit/0bd73f5cf0bfa24d9fecbec84eca9e94a75d14e7))


### Refactoring

* **server:** a signup transfer carries its sign-in instead of starting a session ([d591f3d](https://github.com/masksrb/masks/commit/d591f3dc3acdc3e7b7cb446cbe9c73b2bc96cfd3))

## [0.23.0](https://github.com/masksrb/masks/compare/masks-server-v0.22.0...masks-server-v0.23.0) (2026-12-14)


### Features

* **engine:** a controller runs each request inside the signed-in actor's tenant ([fc1205e](https://github.com/masksrb/masks/commit/fc1205e1e077a915b6bd253b0613aebdb5111dd9))

## [0.22.0](https://github.com/masksrb/masks/compare/masks-server-v0.21.0...masks-server-v0.22.0) (2026-12-13)


### Features

* **client:** offline mode runs a fake masks inside the app for development ([ed38f67](https://github.com/masksrb/masks/commit/ed38f67f2850c7ea129b247797ef15611caf5443))

## [0.21.0](https://github.com/masksrb/masks/compare/masks-server-v0.20.0...masks-server-v0.21.0) (2026-12-13)


### Features

* **engine:** a login_hint on the authorize request prefills the account name on the sign-in prompt ([db19fff](https://github.com/masksrb/masks/commit/db19fff3e3719b0c97e29135093b6bd0b4c3f034))
* **engine:** a Rails app needs no manager, and the seed takes actors and a policy ([fb2042d](https://github.com/masksrb/masks/commit/fb2042d1cd4afb35847eef6e73c6b9cc13bff298))
* **engine:** a Rails app's tests sign an actor in with sign_in "ada" ([0161391](https://github.com/masksrb/masks/commit/0161391fa392befde1aef06ffe30d13206ad772a))
* **engine:** a route mask reads an actor already placed in the request environment ([5c63254](https://github.com/masksrb/masks/commit/5c6325435a75ca6afa76cb47ccc88016d88bb771))
* **engine:** a seeded client takes a named sign-in policy ([912a1fd](https://github.com/masksrb/masks/commit/912a1fd7712bf4fe966cb81cfaf94c98fbe92017))
* **engine:** a seeded client takes every setting /manage has for one ([ec7c0ea](https://github.com/masksrb/masks/commit/ec7c0ea041d3b5c82df4388f9488c949beb75222))
* **engine:** a seeded manager signs in at once with a password and authenticator secret from the seed ([aa47e00](https://github.com/masksrb/masks/commit/aa47e009c1f54a6754e8b9b51a00a2333d1e763a))
* **engine:** config.masks.manage turns /manage and the manage API off ([770cb5c](https://github.com/masksrb/masks/commit/770cb5cc4ea8d570acc6286ec91029e333785fcb))
* **engine:** db/seeds.rb creates the tenant and invites the first manager in Rails mode ([552d9eb](https://github.com/masksrb/masks/commit/552d9eb9516a3a8a6005ea7604d914b956828d6e))
* **engine:** mail goes out through the host app's Action Mailer when it is set up ([51833ca](https://github.com/masksrb/masks/commit/51833ca8b622ddd9a3dd862819dbb3e56dd29fa8))
* **engine:** Masks.seed registers the clients a Rails app expects from db/seeds.rb ([477460c](https://github.com/masksrb/masks/commit/477460c6c08c2a29fb8c011a0a18089cc5255634))
* **engine:** the install generator writes config/initializers/masks.rb and adds the LDAP plugin only with --ldap ([f8e2f70](https://github.com/masksrb/masks/commit/f8e2f70b9aef1cc5cd7803783c0a5be6a4eeb3a4))
* **engine:** the seed and the declared file reach everything /manage sets up ([17f3dc6](https://github.com/masksrb/masks/commit/17f3dc6750ee55e306a7796e677c5f768dd5cfbc))

## [0.20.0](https://github.com/masksrb/masks/compare/masks-server-v0.19.0...masks-server-v0.20.0) (2026-12-11)


### Features

* **server:** bin/rails generate masks:install sets up the database and the tenant in one command ([ca5a84d](https://github.com/masksrb/masks/commit/ca5a84d8378de3246146d670eb5c85f22690e651))
* **server:** controllers include Masks::Controller and name the actions they mask ([e0dcb65](https://github.com/masksrb/masks/commit/e0dcb65f80cf675b2e88fc3d87db8ab3979f57a7))
* **server:** mask in routes.rb protects paths with a session or an access token ([daea8a8](https://github.com/masksrb/masks/commit/daea8a8b24cdc89601ffd598aae259f0c893f1b3))


### Fixes

* **server:** a masked path is judged on the path the router and the file server act on ([4baa703](https://github.com/masksrb/masks/commit/4baa703ac2c73032bf17e07abe1adc342cba85d1))
* **server:** masked paths cover files under public/ and refuse tokens meant for another resource ([8878cb6](https://github.com/masksrb/masks/commit/8878cb692912fbb958b7cb080df1aa10a6dacef7))

## [0.19.0](https://github.com/masksrb/masks/compare/masks-server-v0.18.0...masks-server-v0.19.0) (2026-12-09)


### Features

* **engine:** a client may ask for ID and logout tokens signed with ML-DSA-65 ([c46ebaa](https://github.com/masksrb/masks/commit/c46ebaa783478299ba4b77af98d49b14165a4ad0)), closes [#271](https://github.com/masksrb/masks/issues/271)
* **engine:** new RSA signing keys are 4096 bits, and a tenant or client may sign with ES384 on P-384 ([f36ff14](https://github.com/masksrb/masks/commit/f36ff14da164f6fa99df6100298115657c16b1d1))
* the masks gem is the server and masks-client is the client ([24243ee](https://github.com/masksrb/masks/commit/24243ee6b42d5f772dc6c601b19a4a643955ab75))


### Fixes

* **engine:** a DPoP proof signed by an RSA key shorter than 2048 bits is refused ([433946a](https://github.com/masksrb/masks/commit/433946a2ecf9e10af9239272844719a817018c84))

## [0.18.0](https://github.com/masksrb/masks/compare/masks-server-v0.17.1...masks-server-v0.18.0) (2026-12-07)


### Features

* **engine:** a native app opens a web app signed in as the same person through a session transfer ([a84d47e](https://github.com/masksrb/masks/commit/a84d47ec03b9f577576f01a593dc37cec86e7e49))

## [0.17.1](https://github.com/masksrb/masks/compare/masks-server-v0.17.0...masks-server-v0.17.1) (2026-12-07)


### Fixes

* **engine:** the consent screen fits a phone, with what an app can do apart from what it will know ([5273bfe](https://github.com/masksrb/masks/commit/5273bfe9041c6a89889741ef4ecfa61ba302b9bf))

## [0.17.0](https://github.com/masksrb/masks/compare/masks-server-v0.16.0...masks-server-v0.17.0) (2026-12-06)


### Features

* **engine:** a replaced location database is read within half a minute, with no restart ([28edd4d](https://github.com/masksrb/masks/commit/28edd4d5ad729f689202faa989eca5b02e55ff62))
* **engine:** a tenant signs with RS256 or ES256, a client asks for either for its ID tokens, and each algorithm has keys of its own ([e2e7d90](https://github.com/masksrb/masks/commit/e2e7d90b18a234ed85d2fb50ade2f3dce20a73ef))
* **engine:** devices, sessions, and security emails name the place an IP address resolves to ([7028d24](https://github.com/masksrb/masks/commit/7028d2441a7ca86f2881be5717aae7e010c302b0))
* **engine:** every client sends a PKCE code challenge, and a manager or MASKS_PKCE_REQUIRED can ask it only of public clients ([e323f60](https://github.com/masksrb/masks/commit/e323f60635234d9be55d3bcb08096aefc6f016a3))
* **engine:** mail services offer presets for the common providers ([203cfed](https://github.com/masksrb/masks/commit/203cfede9e5396f83cdde4cd76a357d8cb6fa9e0))
* **engine:** reconnecting an app names what changes and asks before replacing it, and /authorize and /handshake have budgets ([6799f62](https://github.com/masksrb/masks/commit/6799f620e39c0211840eb7cd48c7fecce908afbf))
* **engine:** Resend and Postmark send through their APIs ([fafa481](https://github.com/masksrb/masks/commit/fafa4812032260cf91b473a8479b5d4a753bfc39))
* **engine:** sign-in and signup can ask for a captcha from Turnstile, hCaptcha, reCAPTCHA, Friendly Captcha, or MTCaptcha ([d0531b2](https://github.com/masksrb/masks/commit/d0531b2a5746549293b60da717725b9baa6a36a3))
* **engine:** the sign-in and account pages sit on a field in the tenant's color ([ae00d2a](https://github.com/masksrb/masks/commit/ae00d2ab52ce035f2a37d1bdffd3842112f98998))


### Fixes

* **engine:** /up names a failing check without naming tenants, and a picture over 25 million pixels is refused before it is decoded ([8e2977f](https://github.com/masksrb/masks/commit/8e2977feae32bffe0fc95886e7ea3c4cf8795cdb))
* **engine:** a change that needs a recent sign-in asks for your password again instead of signing you out ([a386c9f](https://github.com/masksrb/masks/commit/a386c9f9aced5610ca399bb5f5767c0f111e03cd))
* **engine:** a damaged location database costs the place and nothing else ([f781281](https://github.com/masksrb/masks/commit/f7812816a3743d4a2cf2adaf79025627389002a1))
* **engine:** a forward-auth sign-in is bound to the browser that started it, and forwarded headers are read only from a proxy the operator names ([cc51a76](https://github.com/masksrb/masks/commit/cc51a7681bfcd37127a5035af2c06789bb3d89d0))
* **engine:** a resource has to be served by an app on this server, a refresh keeps its grant, and a token in the address is refused ([17af464](https://github.com/masksrb/masks/commit/17af46474326b011b056160c3526e3d65f1d8661))
* **engine:** a support manager is not handed a link masks cannot mail, an organization's directory creates nobody without an address, and an export streams under a budget ([a405283](https://github.com/masksrb/masks/commit/a405283eddac4c9e42af989f39a473ae753729b1))
* **engine:** a tenant claimed by its first visitor and never set up is dropped after a week ([c3282f2](https://github.com/masksrb/masks/commit/c3282f2dda5d615867b53a20fb7ce6c38bedbbeb))
* **engine:** an accent color of any lightness reads on both light and dark pages ([8d49bcf](https://github.com/masksrb/masks/commit/8d49bcfaba4a11e652fce65172587041939fb9ca))
* **engine:** an IdP-initiated SAML sign-in carries RelayState only to the app, event streams are budgeted, mail connects to the address it vetted, and a pairwise sector comes only from an approved client ([289e3c8](https://github.com/masksrb/masks/commit/289e3c805ad479e25b529381b6a02b75e11714ea))
* **engine:** every tile in the launcher is the same size, and the manage console is not one of them ([4c033cb](https://github.com/masksrb/masks/commit/4c033cb9fde3382a51954f27fa2c7f26424b5da0))
* **engine:** localhost matches a redirect_uri only as registered, a session opens only with its device cookie, a returning connection is held to the domain list, and a step-up inside an app's sign-in is written to the session ([b55ce87](https://github.com/masksrb/masks/commit/b55ce87eaaa695b36a73fa6f7f3434bf707bf789))
* **engine:** root discovery honors a mount's host constraint, a trailing slash, and remembers the mounts ([90c0612](https://github.com/masksrb/masks/commit/90c0612a4cf00e4ddb47aa856ab71662d044e8ca))
* **engine:** the sign-in budget follows the account named, a mailed link asks before it switches accounts, and a backup code is spent under a lock ([66f0970](https://github.com/masksrb/masks/commit/66f09705f7c1965f5141952e308b56f84d57a292))
* **server:** the account page lays out as a rail and a body on wide screens ([fe704bf](https://github.com/masksrb/masks/commit/fe704bfb3a606f339c106adb4feb8cef575dd0ba))

## [0.16.0](https://github.com/masksrb/masks/compare/masks-server-v0.15.0...masks-server-v0.16.0) (2026-11-29)


### Features

* **engine:** masks:grants, the passkey authenticator seed, and root discovery for a path mount ship in the gem ([68d8617](https://github.com/masksrb/masks/commit/68d8617487da996e6f4eb03fe4b0e9e034591be9))
* **engine:** the engine ships its recurring schedule, and the install generator writes it into a host's recurring.yml ([92e0542](https://github.com/masksrb/masks/commit/92e0542de5895e9edfc8df7393473b6000bd33bc))


### Fixes

* **engine:** root discovery is drawn before the host's own routes, so a catch-all cannot shadow it ([5f96385](https://github.com/masksrb/masks/commit/5f963855e530695dfff65b6327e65923c975743e))
* **engine:** the install generator adds the LDAP plugin to puma.rb once, however often it runs ([bafa20e](https://github.com/masksrb/masks/commit/bafa20e577fa7238c4da1e8a218bb3775fbf2f2b))
* **engine:** the recurring schedule is one line of YAML in the server and a block in a host's file, so prettier and Solid Queue both read it ([ddaa32b](https://github.com/masksrb/masks/commit/ddaa32bf66f62ebb894938d75281df8e8e7cb6af))


### Refactoring

* **engine:** Actor splits into concerns for passwords, second factors, suspension, notices, and claims ([93e40e9](https://github.com/masksrb/masks/commit/93e40e91f51e8fc2478d641307d8716d16087c9e))
* **engine:** Tenancy holds the Postgres isolation, Client splits into concerns, and subsystems leave app/models ([00aebb8](https://github.com/masksrb/masks/commit/00aebb86cd7e9ba52d1db25391be489921e44858))
* **engine:** the login state that adds a second factor is Protection, and only machines are enrolled ([72b09c2](https://github.com/masksrb/masks/commit/72b09c2cb9387b7bd85f173d6113811b2e9b372e))
* **engine:** the manage query type groups its root fields by area ([fed7962](https://github.com/masksrb/masks/commit/fed7962a2802e8d9e43ae22dce38f6fbb3b4c281))

## [0.15.0](https://github.com/masksrb/masks/compare/masks-server-v0.14.1...masks-server-v0.15.0) (2026-11-02)


### chore

* **masks-server:** Synchronize server versions

## [0.14.1](https://github.com/masksrb/masks/compare/masks-server-v0.14.0...masks-server-v0.14.1) (2026-11-01)


### chore

* **masks-server:** Synchronize server versions

## [0.14.0](https://github.com/masksrb/masks/compare/masks-server-v0.13.0...masks-server-v0.14.0) (2026-11-01)


### Features

* **engine:** the console is a built-in client of each tenant, so a fresh browser is never asked to approve it, and the account page says remove access and a file ([e61ea67](https://github.com/masksrb/masks/commit/e61ea67276b9e7f342be1e6b078a923dac928c65))
* **engine:** the sign-in, sign-up, setup, enrolment, consent, and handshake pages speak in plain words and show one choice at a time ([74e03c2](https://github.com/masksrb/masks/commit/74e03c206a7ee831dd6bb37c407e49168bfb1376))


### Fixes

* **engine:** the forward-auth preset, the SCIM metadata, the manage reference, and the parity table link to the guides at their /build/ addresses ([a4d4251](https://github.com/masksrb/masks/commit/a4d4251b860d85e0591d1afd3c62b2e3395264bd))

## [0.13.0](https://github.com/masksrb/masks/compare/masks-server-v0.12.0...masks-server-v0.13.0) (2026-10-31)


### Features

* **engine:** a new tenant rotates its signing keys every 90 days, and one still rotating by hand is flagged on the health panel ([0194cca](https://github.com/masksrb/masks/commit/0194cca8edb9655e5dfffcb3823ba3f8556835dd)), closes [#177](https://github.com/masksrb/masks/issues/177)
* **engine:** every rate limit is a named budget set from the environment or MASKS_CONFIG, and reaching one records one event ([36136af](https://github.com/masksrb/masks/commit/36136af94b2987e6fe0103a5d3a2ead144ad3117)), closes [#154](https://github.com/masksrb/masks/issues/154)
* **engine:** the health panel and the log say when a reverse proxy is misconfigured ([7efaaaa](https://github.com/masksrb/masks/commit/7efaaaa93e19a9fd2b52dfb64f8ab75e2395baa8)), closes [#176](https://github.com/masksrb/masks/issues/176)


### Fixes

* **engine:** a provider callback or SAML logout step is redeemed once, decided in the database, and engine mode refuses a cache each process keeps to itself ([9edc092](https://github.com/masksrb/masks/commit/9edc092ae6b44eaf6304b9bfb64cd25bcde3dfaf)), closes [#150](https://github.com/masksrb/masks/issues/150)
* **engine:** tenant isolation refuses a transaction pooler, names the tenant for the transaction inside one, and leaves a host app's connections alone ([18fb9ea](https://github.com/masksrb/masks/commit/18fb9ea5c5b1473567e02dfa62bde2ed7af962c3)), closes [#155](https://github.com/masksrb/masks/issues/155)

## [0.12.0](https://github.com/masksrb/masks/compare/masks-server-v0.11.0...masks-server-v0.12.0) (2026-10-22)


### Features

* **engine:** a group fills itself from a rule, a provider, or its parent groups ([0eb83d2](https://github.com/masksrb/masks/commit/0eb83d2a8b7b470fdcad6307fc3e2d7b9e3dd56c))
* **engine:** a person turned away from an app asks for access and a manager or organization owner grants it ([2e17ec5](https://github.com/masksrb/masks/commit/2e17ec5c3db46550c4a970cdb445317bbceeeae9))
* **engine:** an account makes an app password for one app, which LDAP and forward auth accept in place of the second factor ([5b729a1](https://github.com/masksrb/masks/commit/5b729a154ef60e666764bd9fe6d37865ba4beeb9))
* **engine:** an opt-in daily check tells the overview when a new release is out ([351b6a2](https://github.com/masksrb/masks/commit/351b6a28753b8ce381fc7cce468e5851119be39f)), closes [#181](https://github.com/masksrb/masks/issues/181)
* **engine:** each tenant sets its four link lifetimes from the console in place of environment variables ([149d71b](https://github.com/masksrb/masks/commit/149d71b9e278f1dbf0c126225e6dd6c6b2c6579d))
* **engine:** forward auth follows ordered rules on path, method, network, and group ([edaac64](https://github.com/masksrb/masks/commit/edaac64a59204670bb1ea880a57685f9f2d23096))
* **engine:** the overview lists health checks that run every ten minutes and say what to do ([1ccaaa4](https://github.com/masksrb/masks/commit/1ccaaa4a655fcf71b4a00905a3eb9c31fd1056f8)), closes [#175](https://github.com/masksrb/masks/issues/175)
* **server:** the image runs masks with one command, with its own Postgres and the address it was set up at ([2b6a729](https://github.com/masksrb/masks/commit/2b6a7290e76ccdaaa91ef145ac0ff7b8a95c943c))


### Fixes

* **engine:** a tenant set up before addresses were kept is refused until a template names its address ([615b244](https://github.com/masksrb/masks/commit/615b2444635ba9bdc76cf376f731b185736778a7))


### Refactoring

* **server:** the one-command image shares one roles decision, one loopback check, and one origin comparison ([2ae9b2a](https://github.com/masksrb/masks/commit/2ae9b2a34ebaf03ff3c7efa90dee9ba33e7934f5))

## [0.11.0](https://github.com/masksrb/masks/compare/masks-server-v0.10.0...masks-server-v0.11.0) (2026-10-20)


### Features

* **engine:** a tailnet discovers masks through WebFinger ([e22ae37](https://github.com/masksrb/masks/commit/e22ae37f4ef01d35995850da0a2a835cbb771384))
* **engine:** an app's enrollment tokens are rate limited per app and last up to a day ([7cc6beb](https://github.com/masksrb/masks/commit/7cc6beb2c1b4161827f8d7c2194053c5a67e0aea))
* **engine:** nine more known products are presets, Tailscale and Headscale among them ([bb842da](https://github.com/masksrb/masks/commit/bb842dac85b112f8ee1e762bad5a0fbb1183b8d4))
* **server:** an app's machines are listed on its page and revoked one at a time ([97e0ad5](https://github.com/masksrb/masks/commit/97e0ad544213721f74b9644e285171d11e5418eb))
* **server:** the job queue prunes finished jobs after a week and failed ones after a month, and a text that fails its last retry is recorded ([7d2fafe](https://github.com/masksrb/masks/commit/7d2fafed7147559e5ea5abf359cab7e7a7cbbf9a))


### Fixes

* **engine:** a member route takes only a whole number, so an id that starts with digits is not read as that membership ([701ef5b](https://github.com/masksrb/masks/commit/701ef5b381b42cc0e1eaa177aba8ef39b336f1fe))
* **engine:** boot tasks run once across replicas under a database lock ([3bba611](https://github.com/masksrb/masks/commit/3bba611ae4d54bea21ec6ff6cb83c77849997774)), closes [#195](https://github.com/masksrb/masks/issues/195)
* **engine:** each language is measured for how much of it is translated, and seven strings that were still English are not ([27c5410](https://github.com/masksrb/masks/commit/27c54104f27f0ff8abcdd0dc1f23aec627a35dbd))
* **engine:** maintenance jobs carry on past a tenant that fails and record which one ([1d30014](https://github.com/masksrb/masks/commit/1d30014b81c3cd6e5989d0cd9116fb0eddc74f3d)), closes [#194](https://github.com/masksrb/masks/issues/194)
* **server:** the health check notices a stopped worker and the image carries a HEALTHCHECK ([a2a110c](https://github.com/masksrb/masks/commit/a2a110c1813226ffe7072579810a1220678fac7a)), closes [#196](https://github.com/masksrb/masks/issues/196)


### Performance

* **engine:** cleanup walks token families by id, and the columns cleanup and metrics read are indexed ([efb05c9](https://github.com/masksrb/masks/commit/efb05c95469b9f13c237d55ce72ae28fbc1cdfbf))

## [0.10.0](https://github.com/masksrb/masks/compare/masks-server-v0.9.0...masks-server-v0.10.0) (2026-10-19)


### Fixes

* **engine:** a client secret past its expiry is refused at the token endpoint, introspection, and revocation, and the client page says when the secret expires ([c21a8d5](https://github.com/masksrb/masks/commit/c21a8d5c3fb3ea34efd6b7f20c047507c3dcdeed))
* **engine:** a client's key set is read again for an unknown key id at most once in five minutes, so a stranger cannot make masks fetch an app's jwks_uri over and over ([bab53e3](https://github.com/masksrb/masks/commit/bab53e31cd3fbfc44e398f7e476a9823e3d25462))
* **engine:** a nickname given up is held for 30 days, and changing one asks for a recent sign-in ([6b71e7a](https://github.com/masksrb/masks/commit/6b71e7a35d11b23211d9eac0235f145828081d04))
* **engine:** a phone added or changed during sign-in shares the sending limit and the per-account cap every other code has, so a new account cannot run up a texting bill ([870b550](https://github.com/masksrb/masks/commit/870b550cd01f77829fdba319979191a46a8f122a))
* **engine:** a refresh token chain stops 90 days after the sign-in however often it is used, and a client sets its own limit ([154c985](https://github.com/masksrb/masks/commit/154c98509de7898c983006641fd084eb1854021e))
* **engine:** a SCIM filter longer than 512 characters is refused before it is parsed ([bc783b6](https://github.com/masksrb/masks/commit/bc783b6af56e2a8fa9b26126328a6a0bfbedcb7a))
* **engine:** a sign-in error goes back only to an approved client, and a self-registered client's errors show on masks ([918cd47](https://github.com/masksrb/masks/commit/918cd4779963f7f2b00fe8abdc5d560b2f1071e0))
* **engine:** LDAP answers only on the server's own machine until it has a certificate, so no password crosses the network in the clear ([573aeab](https://github.com/masksrb/masks/commit/573aeabcf385eeb53162984bb96505aafc4b661a))
* **engine:** signing out everywhere ends access tokens too, so a password reset, a second-factor reset, a received signal, or a manager's sign-out stops an app at once ([96cf188](https://github.com/masksrb/masks/commit/96cf18805b02157a9655e9bea798238a87f11ecb))
* **engine:** the address channel is one of the two known names, taken from the list rather than from the request ([f9bee50](https://github.com/masksrb/masks/commit/f9bee5025d6191b5634f6b42ccf78ef0f260f8f5))
* **engine:** the address form answers only for email and phone, so no other method of the account can be named in the URL ([0d23062](https://github.com/masksrb/masks/commit/0d2306203c7ca19c3fac72d630624a66d3c70fb7))
* **engine:** turning off security mail asks for a recent sign-in and is recorded, and a changed password, a reset password, and a risky sign-in are always announced ([8e0f117](https://github.com/masksrb/masks/commit/8e0f1174fa237790c4e268684fc0be271158a846))
* **server:** a proxy's certificate check reaches /tls/allowed at the server's own address once MASKS_ON_DEMAND_TLS is true, and the path stays closed until then ([5e38622](https://github.com/masksrb/masks/commit/5e3862271cb725e48c40ac2aacd5da9bd0cfe64b))


### Refactoring

* **engine:** a code, a device grant, and a SAML assertion read auth_time from the session alone, and first_factored! assigns and saves once ([79a2182](https://github.com/masksrb/masks/commit/79a2182d15c24128be0394f38b412523bb9ae2ac))
* **engine:** a SCIM filter is read by a tokenizer that never backtracks ([c297ee9](https://github.com/masksrb/masks/commit/c297ee9d34fe22fe3e80cc4845c15fdb45a73f8f))

## [0.9.0](https://github.com/masksrb/masks/compare/masks-server-v0.8.0...masks-server-v0.9.0) (2026-10-14)


### Features

* **engine:** a page on another site reads discovery, the keys, and the token, revocation, userinfo, and avatar answers, so a site with no server can sign people in ([ff4a0f0](https://github.com/masksrb/masks/commit/ff4a0f01735dfab8fb13758d782f4b49a8e2d911))


### Fixes

* **client:** signing out of masks returns to /auth/logout/return, which the handshake registers as the app's post-logout address ([d1dbc05](https://github.com/masksrb/masks/commit/d1dbc05e6bcbe41a4143b1efde901495dd6dbcae))
* **engine:** a client that declares no scope follows the registration setting, so with registration on it may ask for a resource's scopes ([bfbd156](https://github.com/masksrb/masks/commit/bfbd15606ebc77babed0d429b303a1caac459d15))
* **engine:** a handshake registers only the post-logout address it names, and keeps its return_to apart, so a new return_to is still asked about ([47a8988](https://github.com/masksrb/masks/commit/47a898874ee2c00f9763a57624cc3cb207a7e48f))
* **engine:** a loopback redirect_uri matches on any port, so Claude Code and other native apps can sign in ([f5038e3](https://github.com/masksrb/masks/commit/f5038e3e9855d6ed7053927381e0de877110d6fe))
* **engine:** a machine signs in to masks mounted under a path, since its DPoP proof is checked against the address it posted to ([d919827](https://github.com/masksrb/masks/commit/d9198275b6f226e56ee72ce55766a1ae076baf20))
* **engine:** a refused token is described in masks' own words, not the JWT library's ([dae249d](https://github.com/masksrb/masks/commit/dae249d348c65e83bf96f680746d60ba4642c58d))
* **engine:** a request that carries no token is asked for one with no error code ([f8b464d](https://github.com/masksrb/masks/commit/f8b464d191f6b9f6ddfe412cc8708aea9dea7927))
* **engine:** auth_time is the moment of the first factor in every ID token a session gives, and signing in again moves it forward ([c6f7dc0](https://github.com/masksrb/masks/commit/c6f7dc026148adaa9128ba9bb72910e570274ab5))
* **engine:** the activity titles for adding, deleting, suspending, and restoring someone say Account, like the rest of the group ([71a1c09](https://github.com/masksrb/masks/commit/71a1c0905635a9b924527b9c98ab5abd0bdd30be))
* **engine:** the boot errors for MASKS_NAMED_BY and MASKS_DYNAMIC_REGISTRATION say an unset value leaves the choice to /manage, and SCIM's documentationUri points at the provisioning guide ([fbe68ca](https://github.com/masksrb/masks/commit/fbe68cae7a4263da837ae7c8f226001c6dc1d903))
* **engine:** the install generator says a role that bypasses row-level security fails every request that needs a tenant, since masks checks the role then and not at boot ([46d894e](https://github.com/masksrb/masks/commit/46d894e1ac69a3b5db79a8e04ea4a54e2d5aed0e))


### Documentation

* comments and pages no longer claim what masks stopped doing ([e0b1ba0](https://github.com/masksrb/masks/commit/e0b1ba0b71ccae8683b605f9442ee16c4afb5dd4))
* the Manage API page holds the schema explorer, and /reference/explorer redirects to it ([9739b00](https://github.com/masksrb/masks/commit/9739b0047d187c943bb784124d924ec4c17233f4))


### Refactoring

* **engine:** account and manage locale keys, the profile icon, and the signup name field are named for actors and members ([3dbeec9](https://github.com/masksrb/masks/commit/3dbeec95c0ee8446f230c8ec48da8e2c44c22c54))
* **engine:** the signed-in card is the actor partial and component, and the login JSON carries it as actor.card ([07892cb](https://github.com/masksrb/masks/commit/07892cb95ec16c8b65acee258938b18612830234))

## [0.8.0](https://github.com/masksrb/masks/compare/masks-server-v0.7.0...masks-server-v0.8.0) (2026-10-13)


### Features

* **server:** /manage, the sign-in pages, and the docs share one palette and one font stack ([17efe87](https://github.com/masksrb/masks/commit/17efe87c81c14d7541a37292bf58ba242836eca5))
* **server:** an actor's page splits into Profile, Access, Sign-in, and Activity, and the overview leads with what needs a manager ([b929c24](https://github.com/masksrb/masks/commit/b929c240db282bf4cad24827ef3517c703f09e06))
* **server:** an app asking to connect is described in plain words, with every technical detail one click away ([a2a0a57](https://github.com/masksrb/masks/commit/a2a0a570c8d66094a1344522fad40872eef96703))
* **server:** an app that holds a namespace enrolls its own machines, each registering its own key and signing in as itself with DPoP-bound client credentials ([0e909e0](https://github.com/masksrb/masks/commit/0e909e0708bac3f9201647c2cdb82c9c757b7b39))
* **server:** an app unenrolls a machine it enrolled, which archives the machine and revokes every token it holds ([8496c66](https://github.com/masksrb/masks/commit/8496c66f2b27ca28199bf843b5caed765de6831f))
* **server:** an organization's page in manage opens on its members and keeps sign-in, roles, activity, and its details on their own tabs ([69ac750](https://github.com/masksrb/masks/commit/69ac750c646bf307bf5730d0c25997fc4594870d))
* **server:** each provider has its own page with Setup, Sign-in, Clients, and Connected accounts, and adding one is a page of its own ([28cbe99](https://github.com/masksrb/masks/commit/28cbe994271aa27b63d0ecb32311c11cbe05c21c))
* **server:** the actors and clients lists mark each row with small icons, so a row is one name, one line of detail, and the columns that sort ([b360dbb](https://github.com/masksrb/masks/commit/b360dbbfc72a69036f03dda120dcd0a9f8a0a423))


### Fixes

* **engine:** the masks-server gem ships the Vite manifest its pages render from ([be2e1dc](https://github.com/masksrb/masks/commit/be2e1dcc1865920a84c9e4a7a6f586323ddee239))
* **server:** /manage says actor, client, activity, and changed everywhere, in every language it speaks ([9bfa00c](https://github.com/masksrb/masks/commit/9bfa00c0632e5bedfb8840f7cc47c1021bb05948))
* **server:** a client assertion, a DPoP proof, or a proof of work is good once across every process, kept in a replays table ([9cf14ac](https://github.com/masksrb/masks/commit/9cf14acca8ef79e0cbf826ed5c447eafb9690d6a))
* **server:** a client's keys are RSA of at least 2048 bits or EC on P-256, P-384, or P-521 ([13b49bd](https://github.com/masksrb/masks/commit/13b49bd9290c58f1ff64a7eab9d288e4606eeb10))
* **server:** a namespace claim refuses to nest under or around another resource's namespace ([350e8ef](https://github.com/masksrb/masks/commit/350e8efb59cddf8c45a4b0c1688c9241ab2e90ff))
* **server:** a public client enrolls no machines and unenrolls none ([314fa8c](https://github.com/masksrb/masks/commit/314fa8c85beef567f463edd35065096e9f610091))
* **server:** an archived client's tokens end with it, and an enrolled machine stays inside what its app gave it ([bb0092e](https://github.com/masksrb/masks/commit/bb0092e54cb4a36e04ce0e19120e8852bac2943b))
* **server:** archiving an app ends the tokens of every machine it enrolled, so introspection stops calling them active before they expire ([af4526d](https://github.com/masksrb/masks/commit/af4526d8405a6f5079ab89ca298c8ca478349e60))
* **server:** Spanish calls a manager a gestor everywhere, German blocks a device and suspends an actor with different verbs, and the words page names each concept in every language ([b607f7f](https://github.com/masksrb/masks/commit/b607f7fc18c0d865f45d60dd0fd517948bff9a8f))
* **server:** the activity log pages once, shortens IDs in an event's details, and names a machine enrollment request plainly ([9232fd0](https://github.com/masksrb/masks/commit/9232fd00074953f66ed00d0a1ee89578a990dc38))


### Refactoring

* expired replay ids are swept by the cleanup with everything else, and connecting an app shows the busy look every prompt uses ([ec28183](https://github.com/masksrb/masks/commit/ec281835043a31cf24d5620d2869b283208e64cd))
* **server:** /manage derives its surfaces from the shared palette, and --label folds into --brass ([c00d32b](https://github.com/masksrb/masks/commit/c00d32b821cc99b8cbc2903a7a4c0c08aa2770bd))

## [0.7.0](https://github.com/masksrb/masks/compare/masks-server-v0.6.0...masks-server-v0.7.0) (2026-10-11)


### Features

* **server:** a client's page splits into General, Access, Endpoints, and Usage, with one save for its links and one for its lifetimes ([ff16bc9](https://github.com/masksrb/masks/commit/ff16bc9b4de421b470ceefb6fb4abd7251633fa9))

## [0.6.0](https://github.com/masksrb/masks/compare/masks-server-v0.5.0...masks-server-v0.6.0) (2026-10-11)


### Features

* **server:** namespaces and signing keys are compact rows on General, with the rotation controls under the keys ([8cd4fdc](https://github.com/masksrb/masks/commit/8cd4fdc71b1aa836986c598000f59f54cc84a3f5))

## [0.5.0](https://github.com/masksrb/masks/compare/masks-server-v0.4.0...masks-server-v0.5.0) (2026-10-11)


### Features

* **engine:** a manager invites many people at once by pasting their addresses, and can put them all in groups ([2176a33](https://github.com/masksrb/masks/commit/2176a3332c0f8b2b3ccce650a9efe7ecc554859f))
* **engine:** a person names each of their passkeys from the account page ([b0af9d5](https://github.com/masksrb/masks/commit/b0af9d542d3e98721c4fb3ea7ce759b7b92e0357))
* **engine:** an owner can have signing keys rotate on a schedule, each new key published a day before it signs ([82ab614](https://github.com/masksrb/masks/commit/82ab6146722dabacc25f2bb30d5924d986a683a1))
* **engine:** an owner issues and revokes LDAP credentials and allows password-only binds from the console ([fb57bbd](https://github.com/masksrb/masks/commit/fb57bbdf07d262305a6762681f8fee925d2de443))
* **engine:** each tenant's encrypted columns use a key derived for that tenant alone ([f914595](https://github.com/masksrb/masks/commit/f914595fe8118244b951aca78a3a32e92d4e2d7b))
* **engine:** ldapwhoami confirms a person's password against bin/ldap, and LDAPS is tested end to end ([9877b92](https://github.com/masksrb/masks/commit/9877b926c62f8a9235aaf69ffddce5d01dfea7f5))
* **engine:** masks speaks French, Spanish, and German, chosen by the browser or by an app's ui_locales ([0109880](https://github.com/masksrb/masks/commit/0109880d65ce0273085320af7d04f02255471421))
* **engine:** older apps check passwords and read groups over a read-only LDAP directory that bin/ldap serves ([4ed1963](https://github.com/masksrb/masks/commit/4ed1963672ea66ec1d4b8a4232910b964d90a49c))
* **engine:** open signup asks the browser for a proof of work, so accounts cannot be made in bulk without paying for each one ([f881b86](https://github.com/masksrb/masks/commit/f881b8636e8ba10df8daff2a47a3e58c972c0f34))
* **engine:** SAML applications take part in single logout, both when they sign a person out and when the person signs out of masks ([b1ae96a](https://github.com/masksrb/masks/commit/b1ae96a4e8fe27f3b50ef0549ff2778f409e9238))
* **engine:** someone signing up chooses a passkey instead of a password, and the account needs nothing more ([f881b86](https://github.com/masksrb/masks/commit/f881b8636e8ba10df8daff2a47a3e58c972c0f34))
* **engine:** the web server serves LDAP, and an owner turns the directory on for their tenant in the console ([4a08277](https://github.com/masksrb/masks/commit/4a0827787f5dc594305b43a74b4c91ac03429de1))
* **server:** /metrics reports each tenant's accounts, sessions, and recent sign-ins to Prometheus, and invitations and group joins share one path ([f99ba58](https://github.com/masksrb/masks/commit/f99ba581e29734a22fe4f4f8d085e89499181c6d))
* **server:** a manager sets a SAML application's single logout URL in the console, or has it read from the application's metadata ([0fbc25b](https://github.com/masksrb/masks/commit/0fbc25b868d7f9417b0af3632f792249a679a248))
* **server:** every word the manage console shows comes from locale files, so the console can be translated ([de2446f](https://github.com/masksrb/masks/commit/de2446fa8e106819fe9660ad46914495913aafef))
* **server:** General holds groups and domains, and the console says templates, SMS, primary identifier, and auto-deletion ([315feba](https://github.com/masksrb/masks/commit/315febacff21195b0e270960cba7e276b86eb9c0))
* **server:** one Messages tab holds both the services that send mail and texts and what each email says ([8e85928](https://github.com/masksrb/masks/commit/8e85928aa4c5e7a6a7045d5b57d47465ac0ebb27))
* **server:** settings fit in six tabs, sign-in rules sit with the policies, and Provisioning and LDAP share a Directory page ([e38037f](https://github.com/masksrb/masks/commit/e38037f42150e2a725c33e64327ec62fbc1a0e71))
* **server:** the console shows how many people wait on a manager, and each page names itself and takes focus ([4b38e4d](https://github.com/masksrb/masks/commit/4b38e4d3a35f28de278c7a7e0234fc13065ed0b0))


### Fixes

* **engine:** a SAML logout read with HEAD takes its parameters from the query, as GET does, so only a POST reads them from the body ([928dcf7](https://github.com/masksrb/masks/commit/928dcf7c7e73da5bf3691cbebfdf9d9d2e7b3404))
* **engine:** an owner's accent color tints the sign-in pages ([e4c4242](https://github.com/masksrb/masks/commit/e4c42421c995aad61ca065d6df7a9cd66def0045))


### Performance

* **engine:** boot re-encrypts only the tenants not yet under their own key ([0176687](https://github.com/masksrb/masks/commit/01766875db87132955d1ab4b392c94eb73ea93e4))


### Refactoring

* **engine:** SAML messages an application sends are read and checked in one place ([6ee66af](https://github.com/masksrb/masks/commit/6ee66af7914ebdef999ffe3a79fdefbf76c6ec1c))
* **engine:** the services that send mail and texts are senders throughout, in the API, the events, and the database ([2f79202](https://github.com/masksrb/masks/commit/2f79202bbd0931df084e4dadc7c89d7a7e723cad))

## [0.4.0](https://github.com/masksrb/masks/compare/masks-server-v0.3.0...masks-server-v0.4.0) (2026-10-11)


### ⚠ BREAKING CHANGES

* **server:** the container image refuses to start without MASKS_MIGRATION_USER and MASKS_MIGRATION_PASSWORD, naming a role other than POSTGRES_USER that owns the schema. To move an existing database, run as a Postgres superuser, once, CREATE ROLE masks_owner WITH LOGIN PASSWORD '...' CREATEDB; and then in each of the primary, cache, and queue databases REASSIGN OWNED BY masks TO masks_owner; before starting the new image, which grants masks what it serves with.

### Features

* **engine:** a client_id that is the https URL of a client metadata document signs people in without registering first, as MCP clients do ([86dd5b6](https://github.com/masksrb/masks/commit/86dd5b61adf51f2dc0c294777eb2ed4af6fec5f7))
* **engine:** a consent remembers the authorization details a declared type allows, and a client's consents can expire ([bdfc149](https://github.com/masksrb/masks/commit/bdfc1496fe9f0a8df2aec8becb4b9637f23b200c))
* **engine:** a manager adds Grafana, Nextcloud, Gitea, Immich, and ten other self-hosted apps by picking one and entering its address ([02a8167](https://github.com/masksrb/masks/commit/02a81676d8c4f2b0b866882c391d21bec36e485f))
* **engine:** a person adds or removes an authenticator app and makes new backup codes from their account page ([e5d0623](https://github.com/masksrb/masks/commit/e5d0623c76623fa732974dd3aaa41754af4cbad4))
* **engine:** a person changes their own name, email address, and phone number, and sets a password, from their account page ([bc0d760](https://github.com/masksrb/masks/commit/bc0d76088e3b97f92b78a8156e6550c2f81a27d4))
* **engine:** a person downloads everything masks holds about them as a JSON file from their account page ([bc1b729](https://github.com/masksrb/masks/commit/bc1b72995a07ba43d518a10fbac2ae71fcba6c26))
* **engine:** an app with no sign-in of its own sits behind Caddy, Traefik, or nginx, which asks masks about each request ([382c650](https://github.com/masksrb/masks/commit/382c6507af96ad1dfd4566d1a84d450794944c28))
* **engine:** an owner rewords the subject and opening of the invitation, reset, confirmation, code, and approval emails, and adds a signature to every email ([eb74a02](https://github.com/masksrb/masks/commit/eb74a023994628f1a19cce6e12d822e17ef1181e))
* **engine:** an owner sets a logo and an accent color for sign-in and account pages from /manage ([5ac2972](https://github.com/masksrb/masks/commit/5ac297267b1eaad920d271c35ed3d8667014ff3c))
* **engine:** each client sets how long its access tokens and refresh tokens last ([3b91582](https://github.com/masksrb/masks/commit/3b915828c8ec2af788f87e06339d50a39b3097f5))
* **engine:** groups name sets of people, apps read them from a groups claim, and a client can admit only some groups ([e4569f6](https://github.com/masksrb/masks/commit/e4569f62124b7f16745252dc603455d0a1f9707a))
* **engine:** masks receives shared signals at /ssf/events, and a provider that revokes a session or disables an account signs that person out here ([7e627fe](https://github.com/masksrb/masks/commit/7e627fe62734c1356f56c1913f7ff45988044848))
* **engine:** MASKS_OUTBOUND_ALLOWED names private ranges masks may call, for apps on a private network such as a tailnet ([ed1a829](https://github.com/masksrb/masks/commit/ed1a82919ac7f74b9c43cee7381b04b6aae239a3))
* **engine:** rich authorization requests (RFC 9396) carry authorization_details from /authorize to the token, checked against types an approved client declares ([18dc29a](https://github.com/masksrb/masks/commit/18dc29a985b67b95e2e682b87a8a29829607a735))
* **engine:** someone who cannot use any second factor asks a manager for help, and a manager resets their second factors from /manage ([fb76944](https://github.com/masksrb/masks/commit/fb76944efd33b874229be91e52b6968a29c49249))
* **engine:** the account page opens each app a person may use, SAML applications that start their own sign-in included ([5518d6d](https://github.com/masksrb/masks/commit/5518d6d932e7d00edcfcf6258a61187f2e8a5837))
* **server:** MASKS_CONFIG declares apps, groups, and tenant settings in a file every boot applies ([689fc06](https://github.com/masksrb/masks/commit/689fc0648088f219ccdad0c4f2d3f330c8945f82))
* **server:** MASKS_RECOVER gets the only manager back into a locked account at boot ([d7e369d](https://github.com/masksrb/masks/commit/d7e369d913419a84653929fe11d55a8c07947210))
* **server:** the manage console reads its wording from locale files, through t() ([cac8d9c](https://github.com/masksrb/masks/commit/cac8d9caaf62a24f669e5fe2811f4b500d1c66e0))
* **server:** the master key can be rotated, and a server whose key cannot read the database refuses to start ([a03960f](https://github.com/masksrb/masks/commit/a03960fee563213b9f79aef9d2b1092ced454d8d))
* **server:** the server migrates as one Postgres role and serves as another, so the role answering requests cannot switch off row-level security ([e68df9c](https://github.com/masksrb/masks/commit/e68df9c3192f72be03070c99c241957c5d31ecb6))


### Fixes

* **engine:** a client that lists a grant type masks does not offer registers with the ones it does, so Claude connects again ([b85a2da](https://github.com/masksrb/masks/commit/b85a2da29bcde50c6f187e1d1557f8b15987e529))
* **engine:** a client that registers without naming scopes may ask for anything inside the tenant's ceiling ([e1ce171](https://github.com/masksrb/masks/commit/e1ce1715b09241cc29c7c2887ae63d97a386ed30))
* **engine:** a database connection takes up the borrower's tenant setting each time it leaves the pool ([e708efc](https://github.com/masksrb/masks/commit/e708efc58725e03e3a0666cf04c62fb7fefadbf6))
* **engine:** a mailed reset that first proves an account's address drops the passkeys and connections set up before it ([3a12071](https://github.com/masksrb/masks/commit/3a12071b8820b926a7b182437db76fa967b11e7b))
* **engine:** a manager who joins the console through the handshake gets its client id without new registration credentials ([c601377](https://github.com/masksrb/masks/commit/c6013770ac5c89f4634a1068e8e37ebd8a2063dd))
* **engine:** a phone number and an app's consent wait for the second factor ([e7710ed](https://github.com/masksrb/masks/commit/e7710ed0cda8db37d1022cbc656322d461ef6ae7))
* **engine:** a provider links an unactivated account only when an invitation waits for it, and answers only for domains the tenant proved ([5700d9b](https://github.com/masksrb/masks/commit/5700d9bafa4cb2c3255c7e3808179749ddeb9f63))
* **engine:** a public client cannot exchange an id token for an access token ([b363992](https://github.com/masksrb/masks/commit/b363992627af232fa2d1e3313a8c329ae0234e24))
* **engine:** a received security event token carries an issue time inside the replay memory ([f9fedd7](https://github.com/masksrb/masks/commit/f9fedd73ad900dc3d0d562e72c0df8a884e02b9d))
* **engine:** a redirect or post-logout redirect URI cannot use a scheme that runs a script, and post-logout URIs are checked at all ([f149eb4](https://github.com/masksrb/masks/commit/f149eb476445a7ca6600e5b9b07e5af9c5127ee9))
* **engine:** a refresh hands out only the scopes the person and the client still hold, and ends once their consent lapses ([b44a17b](https://github.com/masksrb/masks/commit/b44a17b283fa3fbcb6f35d7799273dab9022b13d))
* **engine:** a registration response, which carries a client secret and a registration token, is never cached ([39b6934](https://github.com/masksrb/masks/commit/39b6934e345aa0488a8aff607b843986411d8285))
* **engine:** a resource server describes only its own scopes on the consent screen, never masks' scopes ([9866b9d](https://github.com/masksrb/masks/commit/9866b9d13aed8bd6fd5a4759f97ce5c3fdc53689))
* **engine:** a scope ending in a colon counts as every manage scope it covers, so only an owner can hand it out ([cc957b1](https://github.com/masksrb/masks/commit/cc957b16e8a32f9b9896ce17c9b2375fc4dccb10))
* **engine:** a self-registered client cannot name resources, so it cannot have tokens addressed to another service ([39e186d](https://github.com/masksrb/masks/commit/39e186d38abc2c9a2b56483ef6c993d74d2c0905))
* **engine:** a signal stream stops following a person once they revoke the app or its tokens are spent ([8e27293](https://github.com/masksrb/masks/commit/8e27293309fc875d471365aecdea0c135824364f))
* **engine:** a token held to a key is exchanged only with a proof made with that key, and never for a scope the exchanging client may not hold ([df2f60c](https://github.com/masksrb/masks/commit/df2f60cadd93c107695b34c58dbbc6a8650563bd))
* **engine:** adding or removing a passkey, or turning sign-in codes on or off, asks for a sign-in within the last fifteen minutes ([e1dde90](https://github.com/masksrb/masks/commit/e1dde90a80c6030c0c1f6e4d6cacc1419f600962))
* **engine:** an outbound call has one deadline for connecting, headers, and body, and NAT64 and 6to4 addresses count as private ([b7e8168](https://github.com/masksrb/masks/commit/b7e81684d626495400766324ed28376423900ad4))
* **engine:** back-channel logout, every outbound post, and a tenant's SMTP server are held to the public-address check ([263d573](https://github.com/masksrb/masks/commit/263d573eb0244d02228b87a5402fb923470a7bf7))
* **engine:** claiming a tenant on first visit is limited per address and across the server ([34e8809](https://github.com/masksrb/masks/commit/34e8809abf93487c4adc3d6f24443ffdcfc1aea1))
* **engine:** images are decoded only by the PNG, JPEG, GIF, and WebP loaders ([2fc5461](https://github.com/masksrb/masks/commit/2fc54610be49c963c161c7457cba71557d41782d))
* **engine:** new apps named by a metadata document are limited per address and per tenant, and one nobody approved sends people back after sign-out only with an id_token_hint ([3e0bccb](https://github.com/masksrb/masks/commit/3e0bccb68242dd6462bd2ae12608bdd189809cdd))
* **engine:** posting to /login with only a session cookie keeps that session instead of minting a fresh one ([6b7f4a2](https://github.com/masksrb/masks/commit/6b7f4a260962b3e1d32c0d3a1f744c348e6fcbcc))
* **engine:** providers, SMS adapters, and resource metadata are called through Outbound, so a private address is refused there too ([20f8d2d](https://github.com/masksrb/masks/commit/20f8d2d9b2a18490128abfefa2cb76c74825a996))
* **engine:** revocation is rate limited per address, since every request checks a client secret ([17f808e](https://github.com/masksrb/masks/commit/17f808ee3ebfe8136f396d2c000617ce58bba16c))
* **engine:** signing out a device from the account page signs out only the account that asked ([6c86eaf](https://github.com/masksrb/masks/commit/6c86eaf76f82f7855f3d438d974bb104219c7019))
* **engine:** state joins a query the registered post_logout_redirect_uri already carries, instead of a second question mark breaking the address ([c639a6b](https://github.com/masksrb/masks/commit/c639a6b94379a775f035a09268dc5bb3bdc2cc20))
* **engine:** the daily cleanup deletes a chain of tokens only once nothing in it is live, so a live refresh token no longer stops the sweep for every tenant ([95c4f76](https://github.com/masksrb/masks/commit/95c4f7623d6848d9386434b3cb94f45e5a268f50))
* **engine:** the hourly domain check stops serving a custom host that falls inside the server's own domain ([71ae110](https://github.com/masksrb/masks/commit/71ae110218d8e00b7e77ecf448c8f12722deedee))
* **engine:** the login sends the browser only to a path on this server or an address it can safely follow ([82de7cb](https://github.com/masksrb/masks/commit/82de7cbf3741f7d9e9ded88cfe183222fc0ffeac))
* **engine:** the per-account sign-in limit counts the account, however its identifier is spelled ([c007079](https://github.com/masksrb/masks/commit/c007079a0fe4a6eb28665b570b436fb2ba4b3aae))
* **engine:** the provider's own forms check the form token whatever defaults the host app loads ([318cbc2](https://github.com/masksrb/masks/commit/318cbc2654ff09eacac41234b5ea32fe521d0cd5))
* **engine:** the support role helps a person without being able to take over their account ([b6a266e](https://github.com/masksrb/masks/commit/b6a266e55fb2a9ab9052ebadb2b8928e21b5c935))
* **server:** acr_values is read as a list of acceptable values, so a request that also accepts a password is not stepped up to a second factor ([ecaba6a](https://github.com/masksrb/masks/commit/ecaba6a97bc50f93c4ccbe89ab4df8681f21c04b))
* **server:** forwarding headers count only when a trusted proxy sent them, and MASKS_TRUSTED_PROXIES names the proxies to trust ([296e5dc](https://github.com/masksrb/masks/commit/296e5dce85c293362733a698ab557d31491a141d))


### Refactoring

* **engine:** deleting and downloading an account share one check for a fresh sign-in, and PKCE uses the client's one base64url digest ([6c08fcf](https://github.com/masksrb/masks/commit/6c08fcf709a08dbafd0a551801eaf43a4c325b75))
* **engine:** dynamic registration, registration updates, and client metadata documents read client metadata through one Client mapping ([cf0785d](https://github.com/masksrb/masks/commit/cf0785d86e16fdd7ca5dd51493695e01654d47d0))
* **engine:** methods nothing calls, the scaffold PWA views and Current.session go ([9d126ec](https://github.com/masksrb/masks/commit/9d126ec1c550950e8b4eec0ce58a0f0b474d4ffa))
* **engine:** one partial carries a tenant's email wording, one query loads it, and authorization_details narrow in one place ([1b2df29](https://github.com/masksrb/masks/commit/1b2df29380b2c2c8dc6b87d45d60b4ef23255b26))
* **server:** Thruster, capybara and the stale schema dumps go ([292b179](https://github.com/masksrb/masks/commit/292b1791e43ad4624fa743603206b8d178ebae36))

## [0.3.0](https://github.com/masksrb/masks/compare/masks-server-v0.2.0...masks-server-v0.3.0) (2026-09-28)


### ⚠ BREAKING CHANGES

* **server:** the icons are served at /masks-public/icon.svg, /masks-public/icon.png, and /masks-public/favicon.svg. SMTP settings apply to masks' own mailer, not ActionMailer::Base.
* **server:** job classes in recurring.yml and anything naming a provider class are now Masks::Server::*.

### Features

* **server:** a blocked device and a refused browser get a page that says what happened and what to do ([f68e767](https://github.com/masksrb/masks/commit/f68e767f1c2336051c3b99e1c68c59739dcd61c7))
* **server:** a client can require a second factor with acr_values or the claims parameter, and a sign-in that falls short is stepped up ([a6fd2fe](https://github.com/masksrb/masks/commit/a6fd2fed3d41d9ba4c79cb878a17fd8fd08f37a8))
* **server:** a customer's directory manages organization roles through SCIM groups ([edcc25a](https://github.com/masksrb/masks/commit/edcc25afa0fa9f78f8ddf7e75b656d3836cd2fa6))
* **server:** a passkey on the second factor screen trusts the device when asked to, and an account holding a passkey alone is offered the trust box ([e079aa2](https://github.com/masksrb/masks/commit/e079aa28a8fff0f9152ed610b45177576e46fd05))
* **server:** a person added to an organization is emailed where to accept it, an invitation names the organization and role, and a changed role or removal arrives as a notice they can turn off ([8786090](https://github.com/masksrb/masks/commit/87860907ddb26568a7c4d810b9de8b0a4e774e50))
* **server:** a public app that is already approved and allowed pairs again without the approval screen ([c408cd2](https://github.com/masksrb/masks/commit/c408cd2e10d7cdb3846b3aac37aecc67d3cc1421))
* **server:** a second factor screen that can offer nothing says the sign-in cannot continue, and names what settles it ([6d31d65](https://github.com/masksrb/masks/commit/6d31d65787df2e4a3c50000f3f817433c5d8b417))
* **server:** a sign-in can be approved from a device you trusted, by entering the code it shows ([1c133e6](https://github.com/masksrb/masks/commit/1c133e6183167e6bc077e2b522d674b0b2815bee))
* **server:** a sign-in can be confirmed with a code sent by email or text message ([1097356](https://github.com/masksrb/masks/commit/1097356464a903478c74017591e92ac79a679a17))
* **server:** a sign-in policy can ask for a second factor again at every app sign-in that has not used one ([4b2cbb8](https://github.com/masksrb/masks/commit/4b2cbb8df8ff96bbe7006a1989fed08388907190))
* **server:** a sign-in policy can offer a code emailed to the person as a first factor, with or without a password ([86993e6](https://github.com/masksrb/masks/commit/86993e6416b9e12669686012f930bf1826758853))
* **server:** a sign-in policy sets how long a session lasts and how long it may sit idle, and a stricter app asks again ([1e33d72](https://github.com/masksrb/masks/commit/1e33d72f68305eb8c0bea970c3a1ec03bac2e244))
* **server:** a signed-out visit to the account page goes straight to sign-in, which asks you to sign in to continue ([1158748](https://github.com/masksrb/masks/commit/115874896a5de797116928db5432024ae80ed1ff))
* **server:** a tenant keeps its activity for up to seven years, and any manager downloads a range of it ([777c670](https://github.com/masksrb/masks/commit/777c67095f8a6b616ff119f7e5f08edf94e81094))
* **server:** a tenant proves a domain with a DNS record, and an address there goes straight to its provider ([c22fdf1](https://github.com/masksrb/masks/commit/c22fdf1e62a16354c83f4b46c8ed7d971d8e8b86))
* **server:** a tenant serves sign-in from its own host within a domain it has proven ([345a09d](https://github.com/masksrb/masks/commit/345a09d3a107a805c8a0555fbf28532ff70f6648))
* **server:** an organization brings its own sign-in policy, provider, and directory ([f8ae7bc](https://github.com/masksrb/masks/commit/f8ae7bc41ab12c847ac46d13cdd705e1097c9ef3))
* **server:** an organization invitation expires after two weeks, and an owner or manager sends it again ([5301d64](https://github.com/masksrb/masks/commit/5301d64e927258c03e55f0b6e8d49410a553ab11))
* **server:** an organization's owners add, promote, and remove its members from their own account page ([1693f42](https://github.com/masksrb/masks/commit/1693f423e1925ecda33be6507f41357520ab56ab))
* **server:** an owner manages members from the account page in one row each, and hears back inside the organization they changed ([b8b80ad](https://github.com/masksrb/masks/commit/b8b80ad15494c269af55a2fe37c2c23099785c0d))
* **server:** being added to an organization is an invitation the person accepts, and it grants nothing until they do ([88f783e](https://github.com/masksrb/masks/commit/88f783e9aefdaa12626afe050ade777d7699080d))
* **server:** each sign-in is scored for risk, and a policy asks for a second factor or refuses from a score it names ([d4986c2](https://github.com/masksrb/masks/commit/d4986c2c1303659b95061048845043edb6280980))
* **server:** events record the organization they belong to, and a stream can send one organization's events to that customer ([f797a2d](https://github.com/masksrb/masks/commit/f797a2d1498b8ca9f9c6c3b3f1a6a5ec52b69bf9))
* **server:** every email knows its journey, and one sent while signing in to an approved app is headed by that app ([e6a0e64](https://github.com/masksrb/masks/commit/e6a0e64de960fa778ef50c7f89c4a9f00958a439))
* **server:** every event a tenant records can be streamed to a signed HTTPS endpoint, managed through the manage API ([03b525c](https://github.com/masksrb/masks/commit/03b525c5e682928274d16181469790e4e6b92a4f))
* **server:** every token exchange is recorded, granted or refused, and never with the token it was handed ([00dc04b](https://github.com/masksrb/masks/commit/00dc04b09ed3b66ca2ce173e4da3066e8fbe6a46))
* **server:** idle accounts are suspended and then deleted on two stacked timers ([2f6c201](https://github.com/masksrb/masks/commit/2f6c201ad90155df572fc8a329b9f716c5c84b62))
* **server:** idle accounts are warned, then suspended or deleted, and a person can delete their own account ([65c0c78](https://github.com/masksrb/masks/commit/65c0c78ac7067166da9330f05defb70e1a54feb5))
* **server:** manage lays its sections straight onto the page, with no card around them ([22c6e84](https://github.com/masksrb/masks/commit/22c6e8482e2b412095a7d4e87c21839ef062e41e))
* **server:** manage lists actors, clients and activity twenty-five to a page, with how many there are ([aef9555](https://github.com/masksrb/masks/commit/aef9555d7071f4370fd931a6492c1cb7bc520d35))
* **server:** manage previews every email masks sends, rendered from its templates ([e653c04](https://github.com/masksrb/masks/commit/e653c04249ba1a3b4d4620dc0ff3a2a1252ec7a8))
* **server:** manage's header opens settings from a cog, and settings shows who you are with a link to your account ([31a8a3c](https://github.com/masksrb/masks/commit/31a8a3c1c1266b0cfe0ddb2096a72f2095fe22fe))
* **server:** managers can hold read, support, or security roles instead of every permission, and each mutation names the least it needs ([9757385](https://github.com/masksrb/masks/commit/9757385c1ca2860a0680f98f4bc80ac646dbd1ae))
* **server:** masks is a Shared Signals transmitter, pushing signed CAEP and RISC events to the receivers people use ([0c4cd6d](https://github.com/masksrb/masks/commit/0c4cd6d8474ad7bf185b58782cf3f6a4c89be587))
* **server:** masks mounts inside another Rails app, in engine mode ([103751f](https://github.com/masksrb/masks/commit/103751fe4f78f084ffe1643fab3eb9ec464d56c4))
* **server:** organizations hold members in roles, and an app that asks for the organization scope signs a person in as one of them ([5b504e3](https://github.com/masksrb/masks/commit/5b504e34b9af49de73a7a192cfad4cb8718954f7))
* **server:** the connect screen asks one fixed question and says the rest in a line ([230afad](https://github.com/masksrb/masks/commit/230afad6a84bbc920d47b74e86e455cec93fc427))
* **server:** the consent screen shows who is signing in under its heading, as the connect screen does ([22391b0](https://github.com/masksrb/masks/commit/22391b01256aaf3404d1469c6e5d9d6cf23a1d76))
* **server:** the manage console shows an organization at a glance, with its members, roles, sign-in, domains, and what archiving it revokes ([a81cfb5](https://github.com/masksrb/masks/commit/a81cfb550a6c9031c8ae8e374b1c31cddb6c74cd))
* **server:** the manage console's overview counts organizations and lists them, flagging any left without an owner ([242aa3e](https://github.com/masksrb/masks/commit/242aa3ef43f0a349e4c0040996c63eed0d5445b9))
* **server:** userinfo and introspection name the organization a token was issued for, with the role held in it now ([4736f4f](https://github.com/masksrb/masks/commit/4736f4fd187e459bd2a3bcde145bcd60912c79b8))
* **server:** userinfo lists every organization a person has joined, with the role held in each, to an app granted the organization scope ([d64aca4](https://github.com/masksrb/masks/commit/d64aca40e7a4fb9452c5e1fc937adb8ab995ddd1))


### Fixes

* **server:** a delegation needs consent given to its own request, and an emailed link is bound to the address it was sent to ([9a02369](https://github.com/masksrb/masks/commit/9a02369e63a0bd3c5fe4b4c4238181fed87a9a4b))
* **server:** a device sign-in carries the organization it was approved for, and loses it when the membership ends ([66b391c](https://github.com/masksrb/masks/commit/66b391c6b9a41d60f600d39c5f19cc725b25eb25))
* **server:** a provider may point at a name under .localhost over plain http, as an application's redirect already may ([c2690f6](https://github.com/masksrb/masks/commit/c2690f6677710e5eb87b7ac5e249cd7d3126444b))
* **server:** a resource whose metadata could not be read is asked again at the next sign-in ([1de66ee](https://github.com/masksrb/masks/commit/1de66eec4ac0037c965b708aadca4dffd5fded9a))
* **server:** a role change ends tokens minted under the old role and is signalled, owners invite only whom sign-up would admit, and an invitation is accepted only from its confirmed address ([de7cf6f](https://github.com/masksrb/masks/commit/de7cf6ff92705483c1a7c804306d468e43baa977))
* **server:** allowing an app back in after cutting it off from the account page no longer fails ([d22a2c4](https://github.com/masksrb/masks/commit/d22a2c45c5afcb19a720edfa70e1482592be7d0a))
* **server:** an actor's page shows the externalId each organization's directory holds for them, and the tally no longer counts live sessions nobody reads ([fc34561](https://github.com/masksrb/masks/commit/fc34561c4afba778aebcc1fd808b600731c45f56))
* **server:** an app that names an organization on /authorize reaches it, instead of the token's empty organization ([4dc0308](https://github.com/masksrb/masks/commit/4dc0308269b65d1f328684f93f9e8647edb20e7a))
* **server:** an emailed code reveals no account, waits for a hidden policy's proof, and cannot confirm someone else's sign-up ([f133e6a](https://github.com/masksrb/masks/commit/f133e6ad969ab81c5adb0097148c62014791f449))
* **server:** an empty invitation is refused, a URL-named groups claim is read whole, and an invited row shows only what was typed ([fbb9456](https://github.com/masksrb/masks/commit/fbb9456c28a4c206d650d108fd2ef086f4dbed07))
* **server:** an organization named on /authorize governs the sign-in only after the person proves they belong to it ([d4eff78](https://github.com/masksrb/masks/commit/d4eff780807247c9e23d6c4a20bda767deb2792c))
* **server:** an organization's directory changes only accounts it created, and only an owner issues provisioning that reaches managers ([7c0ff3c](https://github.com/masksrb/masks/commit/7c0ff3c40517c821a3fdd1833f5d5e9607426c3e))
* **server:** an organization's directory keeps its own externalId for each member, and every taken userName, email, or externalId is refused with the same conflict ([feecbd4](https://github.com/masksrb/masks/commit/feecbd47de8213c65ea4f28a58f080f745482631))
* **server:** an organization's provisioning token sets only addresses at domains proven for it, so it can neither probe nor squat anyone else's ([85ec048](https://github.com/masksrb/masks/commit/85ec0483a21b585feb5d31270ae92ea84fabcce1))
* **server:** an organization's provisioning token verifies only addresses at its own domains, and a pending invitation elsewhere no longer blocks its deprovisioning ([b5ed028](https://github.com/masksrb/masks/commit/b5ed0284bcbf9912115aa1898b61e0e87eb20ef1))
* **server:** an organization's sign-in policy holds a person to its own first factors, providers, and domains, not only its second factor ([14dbf6a](https://github.com/masksrb/masks/commit/14dbf6af0ad16dc226e011319bba663d0a5d303c))
* **server:** discovery names the orgs claim among the claims it supports ([5a85621](https://github.com/masksrb/masks/commit/5a856218d72e0d74bb5cb851358a0cf44fb44c0f))
* **server:** email and text message codes are asked for under every policy, and an emailed password reset turns email codes off ([805dfae](https://github.com/masksrb/masks/commit/805dfaed23101e8b4106698c22f04f425ddb6efb))
* **server:** every account holding openid gains identities in every tenant, which the migration that first granted it could not reach through row-level security ([62d6326](https://github.com/masksrb/masks/commit/62d632691479cb1b1a8f87febd98c1bec26185b4))
* **server:** group-mapped roles reach organizations, a refused risky sign-in stays refused, and invited members show only their address ([761de95](https://github.com/masksrb/masks/commit/761de95c238b1ca591d3f9eadaa8dbe2f96360fc))
* **server:** invitations that were open before expiry arrived are backfilled in every tenant, and one without a send time counts from when it was made ([c33ad8e](https://github.com/masksrb/masks/commit/c33ad8ee38c4dfa5b2b28fe9c0b23df76cdf9516))
* **server:** the idle sweep rechecks each account under a lock, and a failed refresh no longer counts as use ([932c277](https://github.com/masksrb/masks/commit/932c277b30af3fa48428a95a5b7526daa56462dd))
* **server:** the origin masks puts in links and tokens comes from the tenant, never from the request's host ([700ac4c](https://github.com/masksrb/masks/commit/700ac4cfae850fc82af6a127b6411cbba15b6827))
* **server:** the person who creates an organization is its owner, instead of having to invite and accept themselves ([846fc1d](https://github.com/masksrb/masks/commit/846fc1d153d3983e1640533ffebd55daa920c6ee))
* **server:** the provider's own jobs carry their tenant, and nothing else's do ([59a1b59](https://github.com/masksrb/masks/commit/59a1b595bc0a133967bd891374fa127dd34e1d24))


### Performance

* **server:** SCIM reads each user in one query through a directory that knows where its externalId lives, and an externalId filter matches exactly so its index serves it ([c43dffa](https://github.com/masksrb/masks/commit/c43dffa55b453e09d5480a14291950e88401c1b3))


### Refactoring

* **server:** a SCIM filter compares through Arel nodes instead of SQL built from strings ([82888d8](https://github.com/masksrb/masks/commit/82888d8db41db04d61cfc1ca4fc6f263038afb9c))
* **server:** a suspension records its reason, and the idle sweep tells the mailer which warning to send ([84fd54b](https://github.com/masksrb/masks/commit/84fd54bd11557e3dabe2790d0b4f9eba3c670949))
* **server:** an invitation's expiry, an organization's claim, and the account page's scoped notes each live in one place, and the console counts members for every listed organization at once ([06f6828](https://github.com/masksrb/masks/commit/06f6828a0a509d2c36f879eb55e99f3dfac26dd2))
* **server:** an unaccepted membership is never an owner, owner-only scopes live in one list, and memberships gain their columns in one migration ([9659d05](https://github.com/masksrb/masks/commit/9659d05d0d39a2090f71fb98ac395c4a3f4f61e1))
* **server:** emailed codes share the resend form, crowding check, and email confirmation with the flows before them ([901bfa9](https://github.com/masksrb/masks/commit/901bfa98ad7bdbb0052a17b8fed36651c71a4415))
* **server:** every way a person joins an organization makes the membership and records it in one step ([f41b610](https://github.com/masksrb/masks/commit/f41b610750ab2a3b3d135eb6f338871c7ab258ce))
* **server:** SCIM groups load their members in a few queries, share paging with users, and an organization refuses to drop a role someone holds ([b0080ca](https://github.com/masksrb/masks/commit/b0080cad3f905db2a53ea2926d97ea7bc8742a5a))
* **server:** second factors finish through one helper, and code factors read one table per channel ([e617dc4](https://github.com/masksrb/masks/commit/e617dc4a2b9f8dabc2f9a04ac52a5db9745a9c57))
* **server:** the organization claim is built in one place, an invitation's wording lives once, and no one is told about a membership change they made themselves ([85d4c49](https://github.com/masksrb/masks/commit/85d4c49b24a97ee3d7bae0ec68f4ce2e0c6bdadf))
* **server:** the provider is the masks-server engine, and server/ mounts it ([baabad1](https://github.com/masksrb/masks/commit/baabad19b0bca65b5077c7e6644918aafdca871f))
* **server:** the setup token's length is checked with the rest of masks' configuration ([01c4bff](https://github.com/masksrb/masks/commit/01c4bfff084a099818e951defd5cf4b414d2d24f))
