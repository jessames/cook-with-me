class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home ]

  def home
    # Set when a recipe was finished, so the picker starts empty. Reading it uses it up,
    # so every link here needs data-turbo-prefetch="false" (a hover would spend it).
    @reset_picker = session.delete(:reset_picker) || params[:fresh].present?
    @ingredients = Ingredient.order(:name) if user_signed_in?
  end
end
