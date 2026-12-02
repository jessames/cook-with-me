class RecipesController < ApplicationController
  def index
    @recipes = Recipe.where(cooked: true).limit(15)
    @favorite_ids = current_user.favorites.pluck(:recipe_id)
  end

  def results
    ingredient_ids = Array(params[:ingredients]).reject(&:blank?).map(&:to_i)
    @meal_type = params[:meal_type].presence || "any"
    find_suggestions(ingredient_ids)
    # A set past the end (stale or hand-edited link) starts over from the best matches.
    return redirect_to(start_over_path) if @set > 1 && @results.empty?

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

  private

  helper_method :start_over_path

  def find_suggestions(ingredient_ids)
    @set = current_set
    matcher = RecipeMatcher.new(ingredient_ids, meal_type: @meal_type, set: @set)
    @results = matcher.call
    @more = matcher.more?
  end

  # The same search, back at the first (best) set.
  def start_over_path
    results_recipes_path(ingredients: params[:ingredients], meal_type: @meal_type)
  end
end
