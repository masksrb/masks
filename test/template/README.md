# The template run

`ruby test/template/run.rb` creates a Rails app from `docs/public/rails/template.rb`, the
application template the docs offer, with the engine from this checkout as the gem. It boots the
app, signs in as the development account the generator seeded, and prints how long each step took.
`--keep` leaves the app where it was made.

It needs the `rails` command, and Postgres on `127.0.0.1:5435` with the `masks` role from
`server/db/docker-entrypoint-initdb.d/01-app-role.sql`, which the dev stack and CI both provide.
