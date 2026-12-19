#!/usr/bin/env ruby

require "net/http"
require "optparse"
require "uri"

HERE = __dir__
PORT = ENV.fetch("MASKS_BROWSER_PORT", "5562")
BOOT_BUDGET = 120

def answers?
  Net::HTTP.get_response(URI("http://127.0.0.1:#{PORT}/up")).is_a?(Net::HTTPSuccess)
rescue SystemCallError, IOError
  false
end

options = {}
parser = OptionParser.new do |flags|
  flags.banner = "usage: dev browser [image] [--update] [--headed] [--keep]"
  flags.on("--update", "record the outlines again") { options[:update] = true }
  flags.on("--headed", "show the browser") { options[:headed] = true }
  flags.on("--keep", "leave the stack up afterwards") { options[:keep] = true }
end
parser.parse!

image = ARGV.shift || "masks:dev"
env = { "MASKS_IMAGE" => image, "MASKS_BROWSER_PORT" => PORT }
stack = ->(*command) { system(env, "docker", "compose", *command, chdir: HERE) }

unless system("docker", "image", "inspect", image, out: File::NULL, err: File::NULL)
  system("docker", "pull", image) || abort("#{image} is not on this machine and could not be pulled")
end

unless File.directory?(File.join(HERE, "node_modules"))
  system("npm", "ci", "--no-audit", "--no-fund", chdir: HERE) || abort("npm ci failed")
end
system("npx", "playwright", "install", *("--with-deps" if ENV["CI"]), "chromium", chdir: HERE) || abort("Chromium could not be installed")

stack.call("down", "-v", "--remove-orphans")

begin
  stack.call("up", "-d") || abort("the stack did not start")

  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  deadline = clock.call + BOOT_BUDGET

  until answers?
    if clock.call > deadline
      stack.call("logs", "--no-color", "masks")
      abort("masks did not answer /up within #{BOOT_BUDGET} seconds")
    end

    sleep 0.5
  end

  flags = [ *("--update-snapshots" if options[:update]), *("--headed" if options[:headed]) ]
  passed = system(env, "npx", "playwright", "test", *flags, chdir: HERE)

  stack.call("logs", "--no-color", "--tail", "200", "masks") unless passed
  exit(passed ? 0 : 1)
ensure
  stack.call("down", "-v", "--remove-orphans") unless options[:keep]
end
