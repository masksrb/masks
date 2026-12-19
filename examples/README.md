# Examples

Small Rails apps with masks inside. Each folder holds the files you add to an app after
`bin/rails generate masks:install`, and a test for them.

| Example | What it shows |
| --- | --- |
| [protect-a-page](protect-a-page) | A page for signed-in people, a page that needs a scope, and a header with who signed in. |
| [api-tokens](api-tokens) | An API that takes masks' access tokens, with a second scope for deleting. |
| [records-and-jobs](records-and-jobs) | A record that belongs to an actor, and a job that emails them. |
| [groups-and-scopes](groups-and-scopes) | A page for one group, a page for one scope, and an app only that group can sign in to. |
| [google-sign-in](google-sign-in) | Sign-in and signup with Google, for one email domain. |
| [sign-in-view](sign-in-view) | The app's own logo, help link, and wording on the sign-in page. |

To start an app of your own, use the [Rails template](https://masks.pages.dev/rails/overview/).
[Examples](https://masks.pages.dev/rails/examples/) explains the code.

## Run them

```bash
./dev test examples
```

[Combustion](https://github.com/pat/combustion) boots each folder as an app, with SQLite.
`support/` holds the settings the install generator writes.

## Add one

1. Create a folder here with `config/routes.rb`, the files the example needs, and a `test/` folder.
2. Add `db/schema.rb` if it has tables.
3. Start each test with `require "test_helper"`.
4. Add it to the table above and to `docs/src/content/docs/rails/examples.mdx`.
