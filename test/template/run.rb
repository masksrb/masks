#!/usr/bin/env ruby

require "fileutils"
require "json"
require "net/http"
require "open3"
require "timeout"
require "tmpdir"
require "uri"

ROOT = File.expand_path("../..", __dir__)
TEMPLATE = File.join(ROOT, "docs", "public", "rails", "template.rb")
PORT = ENV.fetch("MASKS_TEMPLATE_PORT", "5559")
BOOT_BUDGET = 120
RUN_BUDGET = 600
WORKERS = 2
DROP_WORKER_DATABASES = <<~RUBY.freeze
  ActiveRecord::Base.configurations.configs_for(env_name: "test").each do |config|
    database = config.database
    #{WORKERS}.times do |worker|
      config._database = "\#{database}_\#{worker}"
      ActiveRecord::Tasks::DatabaseTasks.drop(config)
    end
  end
RUBY
DATABASES = { "PGHOST" => "127.0.0.1", "PGPORT" => "5435", "PGUSER" => "masks", "PGPASSWORD" => "masks", "DB_HOST" => "127.0.0.1" }.freeze
UNBUNDLED = { "BUNDLE_GEMFILE" => nil, "BUNDLE_BIN_PATH" => nil, "BUNDLER_SETUP" => nil, "RUBYOPT" => nil, "RUBYLIB" => nil }.freeze
KEEP = ARGV.include?("--keep")
API = ARGV.include?("--api")
DATABASE =
  if ARGV.include?("--sqlite") || API then "sqlite3"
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

  Open3.popen2e(UNBUNDLED.merge(DATABASES).merge(env), *command, chdir: chdir, pgroup: true) do |stdin, out, wait|
    stdin.close
    begin
      Timeout.timeout(RUN_BUDGET) do
        out.each_line do |line|
          output << line
          $stdout.print line
        end
      end
    rescue Timeout::Error
      Process.kill("KILL", -wait.pid)
      raise Failed, "#{command.join(' ')} did not finish within #{RUN_BUDGET} seconds"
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
      page = request(Net::HTTP::Get.new(path, "Accept" => "text/html", "Accept-Language" => "en-US,en;q=0.9"))
      raise Failed, "#{path} has a translation missing" if page.body.to_s.match?(/translation.missing/i)

      page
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

def wait_for(url, budget:, headers: {})
  started = clock

  loop do
    begin
      return if Net::HTTP.get_response(URI(url), headers).is_a?(Net::HTTPSuccess)
    rescue SystemCallError, IOError
      nil
    end

    raise Failed, "#{url} did not answer 200 within #{budget} seconds" if clock - started > budget

    sleep 0.5
  end
end

def write(app, path, content)
  FileUtils.mkdir_p(File.dirname(File.join(app, path)))
  File.write(File.join(app, path), content)
end

def replace(app, path, from, to)
  held = File.read(File.join(app, path))
  raise Failed, "#{path} no longer holds #{from.inspect}" unless held.include?(from)

  File.write(File.join(app, path), held.sub(from) { to })
end

def add_page(app)
  run!("bin/rails", "generate", "model", "Note", "title:string", "author_id:integer", "--no-fixture", chdir: app)
  write(app, "app/models/note.rb", "class Note < ApplicationRecord\n  belongs_to :author, class_name: \"Masks::Server::Actor\"\nend\n")
  run!("bin/rails", "db:migrate", chdir: app)
  replace(app, "app/controllers/application_controller.rb", "ActionController::Base\n", "ActionController::Base\n  include Masks::Controller\n")
  replace(app, "config/routes.rb", "Rails.application.routes.draw do\n", "Rails.application.routes.draw do\n  resource :dashboard, only: :show\n")
  replace(app, "test/test_helper.rb", "parallelize(workers: :number_of_processors)", "parallelize(workers: #{WORKERS}, threshold: 1)")
  write(app, "app/controllers/dashboards_controller.rb", "class DashboardsController < ApplicationController\n  mask\n\n  def show\n    @notes = Note.preload(:author)\n  end\nend\n")
  write(app, "app/views/dashboards/show.html.erb", <<~ERB)
    <%= image_tag masks_server.avatar_path(masks_actor.uuid), alt: "" %>
    <h1><%= masks_actor.display_name %></h1>
    <% @notes.each do |note| %><p><%= note.title %>, <%= note.author.nickname %></p><% end %>
    <%= link_to "Account", masks_server.root_path %>
    <%= button_to "Sign out", masks_server.logout_path %>
  ERB
  write(app, "test/controllers/dashboards_controller_test.rb", <<~RUBY)
    require "test_helper"

    class DashboardsControllerTest < ActionDispatch::IntegrationTest
      test "a signed-in actor sees the dashboard" do
        Note.create!(title: "First", author: sign_in("ada", name: "Ada"))
        get dashboard_path

        assert_response :success
        assert_select "h1", "Ada"
        assert_select "p", "First, ada"
      end

      test "the picture on the dashboard loads" do
        sign_in "ada"
        get dashboard_path
        get css_select("img").first["src"]

        assert_response :success
        assert_equal "image/svg+xml", response.media_type
      end

      test "a visitor is sent to sign in" do
        get dashboard_path

        assert_redirected_to masks_server.login_path(return_to: dashboard_path)
      end
    end
  RUBY
end

def test!(app)
  2.times do
    output = run!("bin/rails", "test", chdir: app)
    raise Failed, "the app's own tests did not all run" unless output.include?("3 runs") && output.include?("0 failures, 0 errors, 0 skips")
  end
end

def serve(app, env: {})
  server = Process.spawn(UNBUNDLED.merge(DATABASES).merge(env), "bin/rails", "server", "-p", PORT, "-b", "127.0.0.1", chdir: app, pgroup: true)
  yield
ensure
  if server
    Process.kill("TERM", -server)
    Process.wait(server)
  end
end

def serve_alone!(dir)
  template = File.join(dir, "server_mode.rb")
  File.write(template, "gem \"masks\", path: #{File.join(ROOT, 'engine').inspect}\nafter_bundle { generate \"masks:install\", \"--mode\", \"server\" }\n")
  run!("rails", "new", "alone", "--api", "--skip-git", "-m", template, chdir: dir)

  app = File.join(dir, "alone")
  keys = run!("bin/rails", "db:encryption:init", chdir: app)[/^active_record_encryption:\n(?:  .+\n?)+/]
  raise Failed, "db:encryption:init printed no keys" if keys.nil?

  write(app, "keys.yml", keys)
  run!("bin/rails", "credentials:edit", chdir: app, env: { "EDITOR" => "sh -c 'cat keys.yml >> \"$0\"'" })
  run!("bin/rails", "db:prepare", chdir: app)
  run!("bin/rails", "masks:tenants", chdir: app, env: { "MASKS_TENANT" => "app" })

  serve(app, env: { "MASKS_TENANT" => "app" }) { wait_for("http://127.0.0.1:#{PORT}/login", budget: 30) }
end

def deploy!(app)
  run!("bin/rails", "assets:precompile", chdir: app, env: { "RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1" }) unless API
  return unless DATABASE == "sqlite3"

  production = { "RAILS_ENV" => "production", "SECRET_KEY_BASE" => "0" * 128, "MASKS_PUBLIC_ORIGIN_TEMPLATE" => "https://app.example.com/auth" }
  output = run!("bin/rails", "db:prepare", chdir: app, env: production)
  raise Failed, "production printed a setup token, and the app serves no setup screen" if output.include?("setup token")

  serve(app, env: production) do
    wait_for("http://127.0.0.1:#{PORT}/up", budget: BOOT_BUDGET, headers: { "X-Forwarded-Proto" => "https" })
    wait_for("http://127.0.0.1:#{PORT}/auth/login", budget: BOOT_BUDGET, headers: { "X-Forwarded-Proto" => "https", "Host" => "app.example.com" })
  end
end

dir = Dir.mktmpdir("masks-template-")
app = File.join(dir, "app")
started = clock

begin
  output = run!("rails", "new", "app", "-d", DATABASE, "-m", TEMPLATE, "--skip-git", *("--api" if API), chdir: dir,
                                                                                          env: { "MASKS_TEMPLATE_GEM_PATH" => File.join(ROOT, "engine") })
  generated = clock

  at, nickname, password = output.match(/Sign in at (\S+) as (\S+) with the password (\S+)\./)&.captures
  raise Failed, "the generator did not say where to sign in, so the database was not prepared" unless at

  booted = signed_in = nil

  serve(app) do
    wait_for("http://127.0.0.1:#{PORT}#{at.delete_suffix('login')}up", budget: BOOT_BUDGET)
    booted = clock

    Browser.new(PORT).sign_in!(at: at, nickname: nickname, password: password)
    signed_in = clock
  end

  unless API
    add_page(app)
    test!(app)
  end
  tested = clock

  run!("bin/rails", "db:reset", chdir: app) unless API
  deploy!(app)
  serve_alone!(dir) if API
  deployed = clock

  generate = generated - started
  boot = booted - generated
  sign_in = signed_in - booted

  puts "\n  #{format('%.1f', generate)} s from rails new to an app with masks in it, #{format('%.1f', boot)} s to boot it,"
  puts "  and #{format('%.1f', sign_in)} s to sign in as #{nickname} at #{at}. Its own tests took"
  puts "  #{format('%.1f', tested - signed_in)} s, and the reset and the production build #{format('%.1f', deployed - tested)} s.\n\n"

  if ENV["GITHUB_STEP_SUMMARY"]
    File.open(ENV["GITHUB_STEP_SUMMARY"], "a") do |summary|
      summary.puts "## A fresh app from the Rails template"
      summary.puts
      summary.puts "| Step | Seconds |"
      summary.puts "| --- | ---: |"
      summary.puts "| `rails new` with the template, to an app with masks in it | #{format('%.1f', generate)} |"
      summary.puts "| The app booting, to `#{at.delete_suffix('login')}up` answering 200 | #{format('%.1f', boot)} |"
      summary.puts "| Signing in as the development account | #{format('%.1f', sign_in)} |"
      summary.puts "| The app's own tests, twice, on two workers | #{format('%.1f', tested - signed_in)} |"
      summary.puts "| `db:reset`, and the production build | #{format('%.1f', deployed - tested)} |"
    end
  end
rescue Failed => error
  warn "\nthe template run failed: #{error.message}"
  exit 1
ensure
  if KEEP
    puts "the app is kept at #{app}"
  else
    if File.exist?(File.join(app, "bin", "rails"))
      system(UNBUNDLED.merge(DATABASES), "bin/rails", "runner", "-e", "test", DROP_WORKER_DATABASES, chdir: app, out: File::NULL, err: File::NULL)
      system(UNBUNDLED.merge(DATABASES), "bin/rails", "db:drop", chdir: app, out: File::NULL, err: File::NULL)
    end
    FileUtils.rm_rf(dir)
  end
end
