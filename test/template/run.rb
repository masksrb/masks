#!/usr/bin/env ruby

require "fileutils"
require "json"
require "net/http"
require "open3"
require "tmpdir"
require "uri"

ROOT = File.expand_path("../..", __dir__)
TEMPLATE = File.join(ROOT, "docs", "public", "rails", "template.rb")
PORT = ENV.fetch("MASKS_TEMPLATE_PORT", "5559")
BOOT_BUDGET = 120
DATABASES = { "PGHOST" => "127.0.0.1", "PGPORT" => "5435", "PGUSER" => "masks", "PGPASSWORD" => "masks", "DB_HOST" => "127.0.0.1" }.freeze
UNBUNDLED = { "BUNDLE_GEMFILE" => nil, "BUNDLE_BIN_PATH" => nil, "BUNDLER_SETUP" => nil, "RUBYOPT" => nil, "RUBYLIB" => nil }.freeze
KEEP = ARGV.include?("--keep")
DATABASE =
  if ARGV.include?("--sqlite") then "sqlite3"
  elsif ARGV.include?("--mysql") then "trilogy"
  else "postgresql"
  end

$stdout.sync = true

class Failed < StandardError; end

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

def run!(*command, chdir:, env: {})
  output = +""

  Open3.popen2e(UNBUNDLED.merge(DATABASES).merge(env), *command, chdir: chdir) do |stdin, out, wait|
    stdin.close
    out.each_line do |line|
      output << line
      $stdout.print line
    end
    raise Failed, "#{command.join(' ')} exited #{wait.value.exitstatus}" unless wait.value.success?
  end

  output
end

class Browser
  def initialize(port)
    @http = Net::HTTP.new("127.0.0.1", port.to_i)
    @cookies = {}
    @csrf = ""
  end

  def sign_in!(at:, nickname:, password:)
    page = get(at)
    raise Failed, "#{at} answered #{page.code}" unless page.code == "200"

    body = post(at, "identify", identifier: nickname)
    body = post("#{at}?rid=#{URI.encode_www_form_component(body['rid'])}", "password", password: password) if body["prompt"] == "first-factor"
    raise Failed, "the sign-in did not settle: #{(body['warnings'].to_a.any? ? body['warnings'] : body['prompt']).inspect}" unless body["settled"]

    account = at.delete_suffix("login")
    page = get(account)
    raise Failed, "#{account} answered #{page.code} after the sign-in" unless page.code == "200"
    raise Failed, "#{account} does not show #{nickname}" unless page.body.include?(nickname)
  end

  private

    def get(path)
      request(Net::HTTP::Get.new(path, "Accept" => "text/html"))
    end

    def post(path, event, **fields)
      request = Net::HTTP::Post.new(path, "Content-Type" => "application/json", "Accept" => "application/json", "X-CSRF-Token" => @csrf)
      request.body = JSON.generate({ "event" => event }.merge(fields))
      response = request(request)

      JSON.parse(response.body)
    rescue JSON::ParserError
      raise Failed, "the #{event} event answered #{response.code} and no JSON: #{response.body.to_s[0, 200]}"
    end

    def request(request)
      request["Cookie"] = @cookies.map { |name, value| "#{name}=#{value}" }.join("; ") if @cookies.any?

      response = @http.request(request)

      response.get_fields("set-cookie").to_a.each do |cookie|
        name, value = cookie.split(";", 2).first.split("=", 2)
        @cookies[name] = value
      end

      @csrf = response.body[/name="csrf-token" content="([^"]+)"/, 1] || @csrf if response["content-type"].to_s.include?("html")

      response
    end
end

def wait_for(url, budget:)
  started = clock

  loop do
    begin
      return if Net::HTTP.get_response(URI(url)).is_a?(Net::HTTPSuccess)
    rescue SystemCallError, IOError
      nil
    end

    raise Failed, "#{url} did not answer 200 within #{budget} seconds" if clock - started > budget

    sleep 0.5
  end
end

dir = Dir.mktmpdir("masks-template-")
app = File.join(dir, "app")
server = nil
started = clock

begin
  output = run!("rails", "new", "app", "-d", DATABASE, "-m", TEMPLATE, "--skip-git", chdir: dir,
                                                                                          env: { "MASKS_TEMPLATE_GEM_PATH" => File.join(ROOT, "engine") })
  generated = clock

  at, nickname, password = output.match(/Sign in at (\S+) as (\S+) with the password (\S+)\./)&.captures
  raise Failed, "the generator did not say where to sign in, so the database was not prepared" unless at

  server = Process.spawn(UNBUNDLED.merge(DATABASES), "bin/rails", "server", "-p", PORT, "-b", "127.0.0.1", chdir: app, pgroup: true)
  wait_for("http://127.0.0.1:#{PORT}#{at.delete_suffix('login')}up", budget: BOOT_BUDGET)
  booted = clock

  Browser.new(PORT).sign_in!(at: at, nickname: nickname, password: password)
  signed_in = clock

  generate = generated - started
  boot = booted - generated
  sign_in = signed_in - booted

  puts "\n  #{format('%.1f', generate)} s from rails new to an app with masks in it, #{format('%.1f', boot)} s to boot it,"
  puts "  and #{format('%.1f', sign_in)} s to sign in as #{nickname} at #{at}.\n\n"

  if ENV["GITHUB_STEP_SUMMARY"]
    File.open(ENV["GITHUB_STEP_SUMMARY"], "a") do |summary|
      summary.puts "## A fresh app from the Rails template"
      summary.puts
      summary.puts "| Step | Seconds |"
      summary.puts "| --- | ---: |"
      summary.puts "| `rails new` with the template, to an app with masks in it | #{format('%.1f', generate)} |"
      summary.puts "| The app booting, to `#{at.delete_suffix('login')}up` answering 200 | #{format('%.1f', boot)} |"
      summary.puts "| Signing in as the development account | #{format('%.1f', sign_in)} |"
    end
  end
rescue Failed => error
  warn "\nthe template run failed: #{error.message}"
  exit 1
ensure
  if server
    Process.kill("TERM", -server)
    Process.wait(server)
  end

  if KEEP
    puts "the app is kept at #{app}"
  else
    system(UNBUNDLED.merge(DATABASES), "bin/rails", "db:drop", chdir: app, out: File::NULL, err: File::NULL) if File.exist?(File.join(app, "bin", "rails"))
    FileUtils.rm_rf(dir)
  end
end
