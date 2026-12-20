class StackedController < ApplicationController
  mask :first
  mask :second

  def first
    render plain: "first"
  end

  def second
    render plain: "second"
  end

  def open
    render plain: "open"
  end
end
