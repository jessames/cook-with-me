class ApplicationController < ActionController::Base
  include Resumable

  before_action :authenticate_user!
end
