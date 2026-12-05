module ChatHelper
  # Where the chat's back button leads and what Cooking Cat is helping with, for the
  # page the chat was opened over: a cooking step, a recipe or the suggestions.
  def chat_header
    if @cook_session && params[:page] != "recipe"
      recipe = @cook_session.recipe
      step = "Step #{@instruction.instruction_number} of #{recipe.instructions.count}"
      { back: "Back to cooking", context: "#{step} · #{recipe.name}" }
    elsif @cook_session || @recipe
      { back: "Back to recipe", context: (@cook_session&.recipe || @recipe).name }
    else
      { back: "Back to suggestions", context: "Choosing between your suggested recipes" }
    end
  end
end
