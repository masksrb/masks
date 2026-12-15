require_relative "test_helper"

class RecordsTest < ActionDispatch::IntegrationTest
  include Masks::Testing
  include ActiveJob::TestHelper

  setup do
    host! "app.test"
    Post.delete_all
    PostJob.performed = nil
  end

  teardown { Masks::Server::Tenancy.clear! }

  test "a visitor's request runs in the tenant the app is set to" do
    get "/profile"

    assert_response :success
    assert_equal "app", response.parsed_body["tenant"]
  end

  test "a host record belongs to an actor, and loads it on a visitor's page" do
    post = Post.create!(title: "Notes", author: actor("ada"))

    get "/posts/#{post.id}"

    assert_response :success
    assert_equal "ada", response.parsed_body["author"]
    assert_equal "app", response.parsed_body["tenant"]
    assert_nil response.parsed_body["current"]
  end

  test "preload fetches every author in one query across the database boundary" do
    ada = actor("ada")
    grace = actor("grace")
    Post.create!(title: "One", author: ada)
    Post.create!(title: "Two", author: grace)
    Post.create!(title: "Three", author: ada)

    queries = []
    callback = ->(_name, _start, _finish, _id, payload) { queries << payload[:sql] if payload[:sql].match?(/["`]actors["`]/) && !payload[:cached] }

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get "/posts" }

    assert_response :success
    assert_equal %w[ada grace ada], response.parsed_body.map { |row| row["author"] }
    assert_equal 1, queries.size, queries.join("\n")
  end

  test "the signed-in actor is Masks::Server::Current.actor for the whole request" do
    ada = sign_in "ada"
    post = Post.create!(title: "Notes", author: ada)

    get "/posts/#{post.id}"

    assert_equal "ada", response.parsed_body["current"]
  end

  test "a record created in a request validates its actor inside the tenant" do
    ada = sign_in "ada"

    post "/posts", params: { title: "Notes" }

    assert_response :success
    assert_equal ada.id, Post.find(response.parsed_body["id"]).author_id
  end

  test "a job enqueued in a request runs in the same tenant, so the actor it was handed arrives as a record" do
    ada = sign_in "ada"
    Masks::Server::Tenancy.switch(masks_tenant) do
      Masks::Server::Group.find_by(key: "staff")&.destroy!
      Masks::Server::Group.create!(key: "staff", name: "Staff").tap { |group| group.actors << ada }
    end

    perform_enqueued_jobs(only: PostJob) { post "/posts", params: { title: "Notes" } }

    assert_equal({ title: "Notes", author: "ada", actor: "ada", groups: [ "staff" ], tenant: "app" }, PostJob.performed)
  end

  test "a job enqueued inside Tenancy.switch carries that tenant" do
    ada = actor("ada")
    held = Post.create!(title: "Notes", author: ada)

    perform_enqueued_jobs(only: PostJob) { Masks::Server::Tenancy.switch(masks_tenant) { PostJob.perform_later(held, ada) } }

    assert_equal "app", PostJob.performed[:tenant]
    assert_equal "ada", PostJob.performed[:actor]
  end

  test "a job enqueued outside any tenant runs outside any tenant, as before" do
    data = HostJob.new.serialize

    assert_not data.key?("masks_tenant")
    assert_nil HostJob.deserialize(data).masks_tenant
    assert_nothing_raised { HostJob.perform_now }
  end

  test "masks' own jobs keep their tenant rule" do
    assert_operator Masks::Server::ApplicationJob, :<, Masks::Job
    assert_operator Masks::Server::ApplicationJob, :<, Masks::Server::Tenancy::Job
  end

  test "a host job keeps a tenant key of its own, and carries the masks tenant beside it" do
    job = Masks::Server::Tenancy.switch(masks_tenant) { HostJob.new }
    data = job.serialize.merge("tenant" => "acme")

    assert_equal masks_tenant.uuid, data["masks_tenant"]
    assert_equal masks_tenant, HostJob.deserialize(data).masks_tenant
  end

  test "a job masks runs across tenants carries no tenant from the request that enqueued it" do
    data = Masks::Server::Tenancy.switch(masks_tenant) { Masks::Server::CleanupJob.new.serialize }

    assert_equal Masks::Server::Tenancy::Job::EVERY, data["tenant"]
    assert_not data.key?("masks_tenant")
  end
end
