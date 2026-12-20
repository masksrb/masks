# The template run

`ruby test/template/run.rb` creates a Rails app from `docs/public/rails/template.rb`, the
application template the docs offer, with the engine from this checkout as the gem. It boots the
app, signs in as the development account the generator seeded, and prints how long each step took.

It then does what a developer does next:

- Adds a page that needs a sign-in, and runs the app's own tests twice, on two workers.
- Runs `bin/rails db:reset`.
- Builds the production assets. On SQLite, it boots the app in production too.

`--sqlite` and `--mysql` make the app on those databases. `--api` makes an API-only app on
SQLite, signs in, and leaves out the page and its tests. `--keep` leaves the app where it was made.

It needs the `rails` command, and Postgres on `127.0.0.1:5435` with the `masks` role from
`server/db/docker-entrypoint-initdb.d/01-app-role.sql`, which the dev stack and CI both provide.
