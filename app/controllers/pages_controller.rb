class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home ]

  def home
    forget_resume_path
    # Set when a recipe was finished, so the picker starts empty.
    @reset_picker = session.delete(:reset_picker) || params[:fresh].present?
    @ingredients = Ingredient.order(:name) if user_signed_in?
  end
end
