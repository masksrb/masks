class StaffController < ApplicationController
  mask
  before_action { head :forbidden unless masks_actor.group_labels.include?("staff") }

  def show
  end
end
