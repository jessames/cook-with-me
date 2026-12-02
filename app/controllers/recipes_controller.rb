class RecipesController < ApplicationController
  def index
    @recipes = Recipe.where(cooked: true).limit(15)
    @favorite_ids = current_user.favorites.pluck(:recipe_id)
  end

  def results
    ingredient_ids = Array(params[:ingredients]).reject(&:blank?).map(&:to_i)
    @meal_type = params[:meal_type].presence || "any"

    @results = RecipeMatcher.new(ingredient_ids, meal_type: @meal_type).call
    if @results.any?
      @suggestion_chat = current_user.suggestion_chats.find_or_create_by!(
        SuggestionChat.search_attributes(ingredient_ids, @meal_type)
      )
    end
    @favorite_ids = current_user.favorites.pluck(:recipe_id)
    remember_resume_path
  end

  def show
    @recipe = Recipe.find(params[:id])
    return if params[:ingredients].blank?

    remember_resume_path
    @suggestion_chat = current_user.suggestion_chats.find_by(
      SuggestionChat.search_attributes(params[:ingredients], params[:meal_type])
    )
  end
end
