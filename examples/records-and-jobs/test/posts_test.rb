require "test_helper"

class PostsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  test "a visitor sees who wrote each post" do
    Post.create!(title: "Notes", author: actor("ada", name: "Ada Lovelace"))

    get posts_path

    assert_response :success
    assert_select "li", "Notes by Ada Lovelace"
  end

  test "a visitor is sent to sign in before writing a post" do
    get new_post_path

    assert_redirected_to masks_server.login_path(return_to: new_post_path)
  end

  test "a post belongs to the person who wrote it, and they get an email" do
    grace = sign_in "grace", email: "grace@example.com"

    perform_enqueued_jobs do
      post posts_path, params: { post: { title: "Compilers" } }
    end

    written = Post.last
    assert_redirected_to post_path(written)
    assert_equal grace.id, written.author_id

    email = ActionMailer::Base.deliveries.last
    assert_equal [ "grace@example.com" ], email.to
    assert_match "Compilers is published", email.body.to_s
  end

  test "a post without a title is not saved" do
    sign_in "ada"

    assert_no_difference -> { Post.count } do
      post posts_path, params: { post: { title: "" } }
    end

    assert_response :unprocessable_entity
  end
end
