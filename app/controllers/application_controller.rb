class ApplicationController < ActionController::Base
  include Resumable

  before_action :authenticate_user!

  private

  helper_method :current_set, :set_param

  # Which set of recipe suggestions the user is on (see RecipeMatcher); junk or missing means the first.
  def current_set
    [params[:set].to_i, 1].max
  end

  # The set to put in links, or nil on the first set so those links stay clean.
  def set_param
    current_set if current_set > 1
  end
end
