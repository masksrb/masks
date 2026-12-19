class DashboardController < ApplicationController
  mask :show

  def show
    session[:host_seen] = true
    render plain: masks_actor.nickname
  end

  def note
    session[:host_note] = params[:note]
    head :ok
  end

  def read_note
    render plain: session[:host_note].to_s
  end

  def api
    render json: { actor: request.env["masks.actor"]&.nickname, scopes: masks_token&.scopes }
  end

  def orders
    return head(:forbidden) unless masks_scope?("orders")

    render json: { orders: [], token: masks_token.present?, actor: masks_actor&.nickname }
  end

  def profile
    masks_actor.update!(name: params[:name]) if params[:name]

    render json: { name: masks_actor&.name, groups: masks_actor&.group_labels, organizations: masks_actor&.organizations&.count,
                   tenant: Masks::Server::Current.tenant&.subdomain }
  end
end
