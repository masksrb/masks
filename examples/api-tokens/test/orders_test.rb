require "test_helper"

class OrdersTest < ActionDispatch::IntegrationTest
  setup do
    Rails.application.load_seed
    @ada = actor "ada"
    @order = Order.create!(customer: @ada, item: "Tea")
    @other = Order.create!(customer: actor("grace"), item: "Coffee")
  end

  test "a request without a token is refused" do
    get api_orders_path

    assert_response :unauthorized
  end

  test "a token without the orders scope is refused" do
    with_token scopes: "openid", actor: @ada

    get api_orders_path

    assert_response :forbidden
  end

  test "a token reads the orders of the person it was issued to" do
    with_token scopes: "orders", actor: @ada

    get api_orders_path

    assert_response :success
    assert_equal [ { "id" => @order.id, "item" => "Tea" } ], response.parsed_body
  end

  test "deleting an order takes the orders:write scope" do
    with_token scopes: "orders", actor: @ada
    delete api_order_path(@order)
    assert_response :forbidden

    with_token scopes: "orders orders:write", actor: @ada
    delete api_order_path(@order)
    assert_response :no_content
    assert_not Order.exists?(@order.id)
  end

  test "another person's order is not found" do
    with_token scopes: "orders orders:write", actor: @ada

    delete api_order_path(@other)

    assert_response :not_found
    assert Order.exists?(@other.id)
  end
end
