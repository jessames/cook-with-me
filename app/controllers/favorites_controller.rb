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
      redirect_to back_to_recipe_path, notice: "Recipe added to favorites!"
    else
      redirect_to back_to_recipe_path, alert: "Could not add recipe to favorites."
    end
  end

  def destroy
    @favorite = current_user.favorites.find(params[:id])
    @recipe = @favorite.recipe

    @favorite.destroy

    redirect_to back_to_recipe_path, notice: "Recipe removed from favorites."
  end

  private

  # The recipe page, keeping the search (and suggestion set) it was opened from,
  # and the saved version of the recipe being shown (see RecipeVersion).
  # Favoriting from the finished cooking page returns there instead.
  def back_to_recipe_path
    return finished_recipe_path(@recipe) if params[:back] == "finished"

    recipe_path(@recipe, ingredients: params[:ingredients], meal_type: params[:meal_type],
                         from: from_param, set: set_param)
  end
end
