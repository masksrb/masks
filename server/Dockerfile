# syntax=docker/dockerfile:1
# check=error=true

ARG RUBY_VERSION=4.0.10
ARG NODE_VERSION=26.13.1
FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

WORKDIR /rails

RUN mkdir -p /etc/postgresql-common/createcluster.d && \
    echo "create_main_cluster = false" > /etc/postgresql-common/createcluster.d/masks.conf && \
    apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libjemalloc2 libvips42t64 postgresql-17 postgresql-client && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

RUN gem uninstall debug --all --executables --ignore-dependencies --install-dir "$(ruby -e 'print Gem.default_dir')"

ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development:test" \
    LD_PRELOAD="/usr/local/lib/libjemalloc.so"

FROM docker.io/library/node:$NODE_VERSION-slim AS node

FROM base AS build

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

COPY --from=engine masks.gemspec version.txt /engine/
COPY --from=engine lib/masks/server/version.rb /engine/lib/masks/server/version.rb

COPY Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git

COPY --from=engine . /engine

COPY --from=web . /web
RUN cd /web && npm ci && npm run build

COPY package.json package-lock.json ./
RUN npm ci

COPY . .

RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile && \
    rm -rf node_modules

FROM build AS test

ENV RAILS_ENV="test" \
    BUNDLE_WITHOUT="development"

RUN bundle install && \
    npm ci && \
    SECRET_KEY_BASE_DUMMY=1 ./bin/vite build && \
    rm -rf node_modules

FROM base AS runtime

RUN apt-get update -qq && \
    apt-get upgrade --no-install-recommends -y && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash

COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /engine /engine
COPY --chown=rails:rails --from=build /rails /rails

RUN mkdir -p /rails/storage && chown rails:rails /rails/storage

USER 1000:1000

VOLUME /rails/storage

ENTRYPOINT ["/rails/bin/docker-entrypoint"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=3 \
  CMD curl --fail --silent "http://localhost:${PORT:-3000}/up" || exit 1

EXPOSE 3000
CMD ["./bin/rails", "server"]
