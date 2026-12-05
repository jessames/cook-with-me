# Decides whose edits of a recipe apply on this request: the cooking session or
# suggestion chat the user came from, or the favorite or recently cooked version they opened.
module RecipeVersion
  extend ActiveSupport::Concern

  private

  # The record holding the user's edits of +recipe+ (see AdaptedSteps), or nil for the original.
  def adapted_source_for(recipe)
    cooking_session_for(recipe) || search_chat || saved_version_of(recipe)
  end

  # The user's own cooking session the recipe page was opened from, if any.
  def cooking_session_for(recipe)
    return if params[:cook_session_id].blank?

    current_user.cook_sessions.find_by(id: params[:cook_session_id], recipe:)
  end

  # The conversation of the search the user came from, if any.
  def search_chat
    return if params[:ingredients].blank?

    current_user.suggestion_chats.find_by(SuggestionChat.search_attributes(params[:ingredients], params[:meal_type]))
  end

  def saved_version_of(recipe)
    case params[:from]
    when "favorite" then current_user.favorites.find_by(recipe:)
    when "cooked" then current_user.cooked_recipes.find_by(recipe:)
    end
  end
end
