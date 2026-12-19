#!/usr/bin/env ruby

require "json"
require "net/http"
require "open3"
require_relative "../live/browser"

HERE = __dir__
PORT = ENV.fetch("MASKS_UPGRADE_PORT", "5560")
TOKEN = ENV.fetch("MASKS_UPGRADE_TOKEN", "upgrade-setup-token-not-for-real-use")
PREVIOUS = ENV.fetch("MASKS_UPGRADE_FROM", "ghcr.io/masksrb/masks:latest")
ORIGIN = "http://localhost:#{PORT}".freeze
BUDGET = 180
MIGRATED = <<~RUBY.freeze
  context = ActiveRecord::Base.connection_pool.migration_context
  puts JSON.generate(
    applied: context.get_all_versions.size,
    pending: context.migrations.map(&:version) - context.get_all_versions
  )
RUBY

def stack(image, *command)
  environment = { "MASKS_IMAGE" => image, "MASKS_UPGRADE_PORT" => PORT,
                  "MASKS_UPGRADE_TOKEN" => TOKEN }

  system(environment, "docker", "compose", *command, chdir: HERE)
end

def running?(image)
  output, = Open3.capture2({ "MASKS_IMAGE" => image },
                           "docker", "compose", "ps", "--status", "running", "--quiet", "masks", chdir: HERE)
  !output.strip.empty?
end

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

def answering?
  Net::HTTP.get_response(URI("http://127.0.0.1:#{PORT}/up")).is_a?(Net::HTTPSuccess)
rescue SystemCallError, IOError
  false
end

def boot(image)
  started = clock
  raise Failed, "#{image} did not start" unless stack(image, "up", "-d", "--quiet-pull")

  until answering?
    raise Failed, "#{image} stopped before it answered /up" unless running?(image)
    raise Failed, "#{image} did not answer /up within #{BUDGET} seconds" if clock - started > BUDGET

    sleep 0.5
  end

  clock - started
end

def migrations(image)
  output, status = Open3.capture2({ "MASKS_IMAGE" => image },
                                  "docker", "compose", "exec", "-T", "masks", "./bin/docker-entrypoint",
                                  "./bin/rails", "runner", MIGRATED, chdir: HERE)
  raise Failed, "#{image} could not say which migrations ran" unless status.success?

  JSON.parse(output.lines.last)
end

def signing_keys
  response = Net::HTTP.get_response(URI("http://127.0.0.1:#{PORT}/.well-known/jwks.json"), "Host" => "localhost:#{PORT}")
  raise Failed, "the signing keys answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)

  JSON.parse(response.body).fetch("keys").map { |key| key.fetch("kid") }
end

def signed_in_as_owner!(browser, image)
  page = browser.account
  return if page.code == "200" && page.body.include?("owner")

  raise Failed, "#{image} does not show the owner's account page: it answered #{page.code}"
end

def report(previous, image, before, after, seconds)
  lines = [
    "## Upgrade from the last release",
    "",
    "| Step | Result |",
    "| --- | --- |",
    "| `#{previous}` | booted, set up, and signed in |",
    "| `#{image}` | booted on the same data in #{format('%.1f', seconds)} s |",
    "| Migrations | #{after['applied'] - before['applied']} ran, #{after['pending'].size} pending |",
    "| The same account | signed in with its password and authenticator app |"
  ]

  puts "", lines, ""
  File.write(ENV["GITHUB_STEP_SUMMARY"], "#{lines.join("\n")}\n\n", mode: "a") if ENV["GITHUB_STEP_SUMMARY"]
end

image = ARGV.fetch(0, "masks:dev")
current = PREVIOUS

begin
  stack(PREVIOUS, "down", "-v", "--remove-orphans")
  raise Failed, "#{PREVIOUS} could not be pulled" unless stack(PREVIOUS, "pull", "--quiet")

  boot(PREVIOUS)
  owner = Browser.new(ORIGIN)
  owner.set_up!(token: TOKEN)
  signed_in_as_owner!(owner, PREVIOUS)
  before = migrations(PREVIOUS)
  keys = signing_keys
  raise Failed, "#{PREVIOUS} could not be stopped" unless stack(PREVIOUS, "down")

  current = image
  seconds = boot(image)
  after = migrations(image)
  raise Failed, "migrations are still pending: #{after['pending'].join(', ')}" if after["pending"].any?

  lost = keys - signing_keys
  raise Failed, "the upgrade lost the signing keys #{lost.join(', ')}" if lost.any?

  returning = owner.another
  returning.sign_in!
  signed_in_as_owner!(returning, image)
  report(PREVIOUS, image, before, after, seconds)
rescue Failed, SystemCallError, JSON::ParserError, KeyError => error
  stack(current, "logs", "--no-color", "masks")
  warn "upgrade failed: #{error.message}"
  exit 1
ensure
  stack(current, "down", "-v", "--remove-orphans")
end
