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
    saved = @favorite.save

    return render(turbo_stream: replace_heart(saved ? @favorite : nil)) if from_card?

    if saved
      redirect_to back_to_recipe_path, notice: "Recipe added to favorites!"
    else
      redirect_to back_to_recipe_path, alert: "Could not add recipe to favorites."
    end
  end

  # Saves the note prompted for on the finished cooking page after favoriting
  def update
    @favorite = current_user.favorites.find(params[:id])
    if @favorite.update(favorite_params)
      redirect_to finished_recipe_path(@favorite.recipe), notice: "Note saved to your favorite."
    else
      redirect_to finished_recipe_path(@favorite.recipe, add_note: 1), alert: "Notes can be at most 500 characters."
    end
  end

  def destroy
    @favorite = current_user.favorites.find(params[:id])
    @recipe = @favorite.recipe

    @favorite.destroy

    return render(turbo_stream: card_removed_streams) if from_card?

    redirect_to back_to_recipe_path, notice: "Recipe removed from favorites."
  end

  private

  def favorite_params
    params.require(:favorite).permit(:note)
  end

  # The heart on a recipe card (see favorites/_heart) toggles in place instead of opening the recipe.
  def from_card?
    params[:card].present?
  end

  def replace_heart(favorite)
    turbo_stream.replace(helpers.dom_id(@recipe, :favorite_heart),
                         partial: "favorites/heart", locals: { recipe: @recipe, favorite:, from: from_param })
  end

  # On My Favorites the card leaves the grid; elsewhere its heart goes back to an outline.
  def card_removed_streams
    return replace_heart(nil) unless from_param == "favorite"

    flash.now[:notice] = "Removed from Favorites."
    streams = [turbo_stream.remove(@favorite), turbo_stream.update("flashes", partial: "shared/flashes")]
    # exists? queries the database; none? can be fooled by records cached on the association
    streams << turbo_stream.update("favorites_list", partial: "favorites/empty") unless current_user.favorites.exists?
    streams
  end

  # The recipe page, keeping the search (and suggestion set) it was opened from,
  # and the saved version of the recipe being shown (see RecipeVersion).
  # Favoriting or unfavoriting from the finished cooking page returns there;
  # only favoriting prompts for a note.
  def back_to_recipe_path
    return finished_recipe_path(@recipe, add_note: (1 if action_name == "create")) if params[:back] == "finished"

    recipe_path(@recipe, ingredients: params[:ingredients], meal_type: params[:meal_type],
                         from: from_param, set: set_param, **cooking_params)
  end
end
