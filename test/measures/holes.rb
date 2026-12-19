#!/usr/bin/env ruby

require "date"
require "json"
require "open3"
require "time"

Encoding.default_external = Encoding::UTF_8

REPOSITORY = ENV.fetch("GITHUB_REPOSITORY", "masksrb/masks")
ANSWER_DAYS = 3
URGENT_DAYS = 14
OTHER_DAYS = 90
URGENT = "Lets someone in or leaks data".freeze
OUTSIDE = "Somebody else".freeze
WAITING = %w[triage draft].freeze
DISMISSED = "closed".freeze

Hole = Struct.new(:name, :opened, :answered, :fixed, :urgent, :outside, :waiting, keyword_init: true) do
  def days_open(today)
    ((fixed || today) - opened).to_i
  end

  def fix_promise
    urgent ? URGENT_DAYS : OTHER_DAYS
  end

  def broken(today)
    [
      (unless_answered(today) if waiting),
      ("not fixed after #{days_open(today)} days, promised in #{fix_promise}" if fixed.nil? && days_open(today) > fix_promise)
    ].compact
  end

  def late?
    (answered && (answered - opened).to_i > ANSWER_DAYS) || (fixed && days_open(fixed) > fix_promise)
  end

  private

    def unless_answered(today)
      waited = (today - opened).to_i
      "not answered after #{waited} days, promised in #{ANSWER_DAYS}" if waited > ANSWER_DAYS
    end
end

def github(path)
  output, error, status = Open3.capture3("gh", "api", "--paginate", "--slurp", path)
  abort("GitHub did not answer #{path}: #{error.strip}") unless status.success?

  JSON.parse(output).flatten(1)
end

def fields(body)
  body.to_s.delete("\r").split(/^### /).drop(1).to_h do |section|
    label, _, value = section.partition("\n")
    value = value.strip
    [ label.strip, (value unless value.empty? || value == "_No response_") ]
  end
end

def date(value, name, field)
  Date.iso8601(value) if value
rescue Date::Error
  abort("#{name} has a #{field} that is not a date written as YYYY-MM-DD: #{value.inspect}")
end

def day(value)
  Time.parse(value).utc.to_date if value
end

def from_issue(issue)
  record = fields(issue["body"])
  return unless record["Date opened"]

  name = "issue #{issue['number']}"
  Hole.new(name: name,
           opened: date(record["Date opened"], name, "Date opened"),
           answered: date(record["Date answered"], name, "Date answered"),
           fixed: date(record["Date fixed"], name, "Date fixed"),
           urgent: record["Impact"] != "Something else",
           outside: record["Found by"] == OUTSIDE,
           waiting: false)
end

def from_advisory(advisory)
  return if [ DISMISSED, "withdrawn" ].include?(advisory["state"])

  record = fields(advisory["description"])
  published = advisory["state"] == "published"
  name = published || !ENV["GITHUB_ACTIONS"] ? advisory["ghsa_id"] : "a private report"
  reported = !advisory["submission"].nil?

  Hole.new(name: name,
           opened: date(record["Date opened"], name, "Date opened") || day(advisory["created_at"]),
           answered: date(record["Date answered"], name, "Date answered"),
           fixed: date(record["Date fixed"], name, "Date fixed") || (day(advisory["published_at"]) if published),
           urgent: record["Impact"] != "Something else",
           outside: record["Found by"] ? record["Found by"] == OUTSIDE : reported,
           waiting: advisory["state"] == "triage")
end

def median(numbers)
  sorted = numbers.sort
  middle = sorted.size / 2
  sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0
end

today = Time.now.utc.to_date
issues = github("repos/#{REPOSITORY}/issues?labels=security&state=all&per_page=100").reject { |issue| issue["pull_request"] }
advisories = github("repos/#{REPOSITORY}/security-advisories?per_page=100")
holes = issues.filter_map { |issue| from_issue(issue) } + advisories.filter_map { |advisory| from_advisory(advisory) }

closed = holes.select(&:fixed)
days = closed.map { |hole| hole.days_open(today) }
outside = holes.count(&:outside)
broken = holes.flat_map { |hole| hole.broken(today).map { |reason| "#{hole.name}: #{reason}" } }

rows = {
  "Holes closed" => closed.size,
  "Holes open" => holes.size - closed.size,
  "Median days open" => days.empty? ? "none closed" : median(days),
  "Worst days open" => days.max || "none closed",
  "Found by somebody who is not a maintainer" => holes.empty? ? "no holes recorded" : "#{outside} of #{holes.size} (#{(outside * 100.0 / holes.size).round}%)",
  "Closed or answered later than promised" => holes.count(&:late?),
  "Waiting past a promise now" => broken.size
}

lines = [ "## Security holes", "", "| | |", "| --- | --- |", *rows.map { |label, value| "| #{label} | #{value} |" } ]
lines.push("", *broken.map { |reason| "- #{reason}" }) if broken.any?
lines.push("", "Private reports this run could read: #{advisories.count { |advisory| WAITING.include?(advisory['state']) }}.")

puts lines
File.write(ENV["GITHUB_STEP_SUMMARY"], "#{lines.join("\n")}\n", mode: "a") if ENV["GITHUB_STEP_SUMMARY"]

if broken.any?
  warn "masks broke a promise in SECURITY.md. Answer or fix each report named above."
  exit 1
end
