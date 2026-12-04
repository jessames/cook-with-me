class CookSessionsController < ApplicationController
  include RecipeVersion

  before_action :set_cook_session, only: :destroy

  def new
    @recipes = current_user.recipes
    @recipe = @recipes.find_by(id: params[:recipe_id])
    @cook_session = current_user.cook_sessions.build(recipe: @recipe)
  end

  def create
    recipe = Recipe.find(params[:recipe_id])
    # Steps and ingredients adapted on the recipe page, or saved with a favorite
    # or a recently cooked recipe, carry into cooking
    @cook_session = current_user.cook_sessions.build(recipe: recipe, suggestion_chat: search_chat,
                                                     **(adapted_source_for(recipe)&.adaptations_for(recipe) || {}))

  if @cook_session.save
    instruction = recipe.instructions.order(:instruction_number, :id).first!
    redirect_to cook_session_instruction_path(@cook_session, instruction, step: 1, from: from_param),
                notice: "Let's get cooking!"
  else
    @recipes = current_user.recipes
    @recipe = recipe
    render "cook_sessions/new", status: :unprocessable_entity
  end
end

  def destroy
    CookSession.transaction do
      chat = @cook_session.suggestion_chat
      recipe = @cook_session.recipe
      recipe.update!(cooked: true)
      save_cooked_version(recipe)
      @cook_session.destroy!
      chat&.destroy!
      forget_resume_path
      session[:reset_picker] = true
      flash[:auto_dismiss] = true
      redirect_to finished_recipe_path(recipe), notice: "Recipe added to recent recipes."
    end
  end

  private

  # Keeps the version the user just cooked, edits included, for Recent Recipes.
  def save_cooked_version(recipe)
    cooked = current_user.cooked_recipes.find_or_initialize_by(recipe:)
    cooked.assign_attributes(@cook_session.adaptations_for(recipe))
    cooked.save!
    cooked.touch # moves it to the top even when nothing changed
  end

  def set_cook_session
    @cook_session = current_user.cook_sessions.find(params[:id])
  end

  def cook_session_params
    params.require(:cook_session).permit(:recipe_id)
  end
end
