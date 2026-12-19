class ReportsController < ApplicationController
  mask
  before_action { head :forbidden unless masks_scope?("reports") }

  def index
  end
end
