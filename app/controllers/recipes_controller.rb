class RecipesController < ApplicationController
  include RecipeVersion

  def index
    @cooked_recipes = current_user.cooked_recipes.includes(:recipe).order(updated_at: :desc).limit(15)
    @favorites_by_recipe = current_user.favorites.index_by(&:recipe_id)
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
    @suggestion_chat = search_chat
    @adaptations = adapted_source_for(@recipe)
    @cooking_session = cooking_session_for(@recipe)
    return unless @cooking_session

    @cooking_step = @recipe.instructions.find_by(id: params[:cooking_step]) ||
                    @recipe.instructions.order(:instruction_number, :id).first
  end

  # Shown after finishing a cook session; only for recipes the user has cooked.
  def finished
    @recipe = Recipe.find(params[:id])
    current_user.cooked_recipes.find_by!(recipe: @recipe)
    @favorite = current_user.favorites.find_by(recipe: @recipe)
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
