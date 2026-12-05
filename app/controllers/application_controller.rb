class ApplicationController < ActionController::Base
  layout :layout_for

  before_action :authenticate_user!

  RECIPE_ORIGINS = %w[favorite cooked].freeze

  private

  # Devise's own pages (log in, sign up, account) get the card layout.
  def layout_for
    devise_controller? ? "devise" : "application"
  end

  helper_method :current_set, :set_param, :from_param, :cooking_params

  # Set on a recipe page opened from a cooking step: the session and the step to return the chat to.
  def cooking_params
    { cook_session_id: params[:cook_session_id].presence, cooking_step: params[:cooking_step].presence }.compact
  end

  # Where a recipe page was opened from (for its back button); anything else is nil.
  def from_param
    params[:from].presence_in(RECIPE_ORIGINS)
  end

  # Which set of recipe suggestions the user is on (see RecipeMatcher); junk or missing means the first.
  def current_set
    [params[:set].to_i, 1].max
  end

  # The set to put in links, or nil on the first set so those links stay clean.
  def set_param
    current_set if current_set > 1
  end
end
