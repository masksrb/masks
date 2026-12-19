#!/usr/bin/env ruby

require "json"
require "open3"
require "time"
require "tmpdir"

BRANCH = "results".freeze
ATTEMPTS = 8
AUTHOR = [ "-c", "user.name=github-actions[bot]",
           "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com" ].freeze

def git(*arguments, chdir:)
  output, status = Open3.capture2e("git", *AUTHOR, *arguments, chdir: chdir)
  [ output, status.success? ]
end

def git!(*arguments, chdir:)
  output, worked = git(*arguments, chdir: chdir)
  abort("git #{arguments.first} failed: #{output}") unless worked
  output
end

def check_out(directory, remote)
  listed = git!("ls-remote", "--heads", remote, "refs/heads/#{BRANCH}", chdir: directory)

  if listed.strip.empty?
    git!("checkout", "--orphan", "fresh-#{Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)}", chdir: directory)
    git("rm", "-rf", "--quiet", ".", chdir: directory)
  else
    git!("fetch", "--quiet", "--depth", "1", remote, "refs/heads/#{BRANCH}", chdir: directory)
    git!("checkout", "--quiet", "--force", "--detach", "FETCH_HEAD", chdir: directory)
  end
end

def append(path, entry)
  kept = File.exist?(path) ? File.readlines(path, chomp: true).reject(&:empty?) : []
  kept.reject! { |line| JSON.parse(line)["run"] == entry["run"] }

  File.write(path, [ *kept, JSON.generate(entry) ].join("\n") << "\n")
end

name, payload = ARGV
abort("usage: record.rb <name> <json file>") unless name&.match?(/\A[a-z][a-z-]*\z/) && payload && File.file?(payload)

entry = {
  "at" => Time.now.utc.iso8601,
  "commit" => ENV.fetch("GITHUB_SHA"),
  "run" => ENV.fetch("GITHUB_RUN_ID")
}.merge(JSON.parse(File.read(payload)))

remote = git!("remote", "get-url", "origin", chdir: Dir.pwd).strip
remote = File.expand_path(remote) if File.directory?(remote)

Dir.mktmpdir do |parent|
  directory = File.join(parent, "results")
  git!("worktree", "add", "--quiet", "--detach", "--no-checkout", directory, chdir: Dir.pwd)

  begin
    ATTEMPTS.times do |attempt|
      check_out(directory, remote)
      append(File.join(directory, "#{name}.jsonl"), entry)
      git!("add", "#{name}.jsonl", chdir: directory)
      git!("commit", "--quiet", "--allow-empty", "-m", "#{name} at #{entry['commit'][0, 8]}", chdir: directory)
      output, pushed = git("push", "--quiet", remote, "HEAD:refs/heads/#{BRANCH}", chdir: directory)

      if pushed
        puts "Recorded #{name} for run #{entry['run']} on the #{BRANCH} branch."
        exit
      end

      warn "Another run pushed first, or the push failed: #{output.strip}"
      sleep(rand * (attempt + 1))
    end

    abort("#{name} could not be recorded after #{ATTEMPTS} tries.")
  ensure
    git("worktree", "remove", "--force", directory, chdir: Dir.pwd)
  end
end
