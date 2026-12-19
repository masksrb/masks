class Api::OrdersController < Api::BaseController
  def index
    render json: Order.where(customer: masks_actor).order(:id).as_json(only: %i[id item])
  end

  def destroy
    return head(:forbidden) unless masks_scope?("orders:write")

    Order.find_by!(id: params[:id], customer: masks_actor).destroy!
    head :no_content
  end
end
