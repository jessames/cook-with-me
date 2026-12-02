class FavoritesController < ApplicationController
  include RecipeVersion

  before_action :authenticate_user!

  def index
    @favorites = current_user.favorites.includes(:recipe).order(created_at: :desc)
  end

  def create
    @recipe = Recipe.find(params[:recipe_id])
    @favorite = current_user.favorites.find_or_initialize_by(recipe: @recipe)
    # Keep the version the user is looking at, with any edits Cooking Cat made
    @favorite.assign_attributes(adapted_source_for(@recipe)&.adaptations_for(@recipe) || {})

    if @favorite.save
      redirect_to recipe_path(@recipe, **version_params),
              notice: "Recipe added to favorites!"
    else
      redirect_to recipe_path(@recipe, **version_params),
              alert: "Could not add recipe to favorites."
    end
  end

  def destroy
    @favorite = current_user.favorites.find(params[:id])
    @recipe = @favorite.recipe

    @favorite.destroy

    redirect_to recipe_path(@recipe, **version_params),
              notice: "Recipe removed from favorites."
  end

  private

  # Keeps the recipe page on the same version of the recipe after the redirect.
  def version_params
    params.permit(:meal_type, :from, ingredients: []).to_h.symbolize_keys
  end
end
