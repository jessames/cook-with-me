# Cooking Cat while the user is still choosing between suggested recipes.
class SuggestionMessagesController < ApplicationController
  include CookingAssistant

  SYSTEM_PROMPT = <<~PROMPT
    You are a helpful cooking assistant.

    The user has not started cooking yet. They searched for
    recipes using ingredients they have and are choosing
    between the suggestions below.

    You can:
    - Compare the suggested recipes and help them choose.
    - Answer questions about ingredients and techniques.
    - Suggest substitutions for missing ingredients.

    Be practical, clear, and concise.

    Do not assume ingredients or equipment the user
    has not mentioned.

    #{CookingAssistant::FORMAT_PROMPT}
  PROMPT

  # While the user is looking at the suggestions list.
  NO_RECIPE_PROMPT = <<~PROMPT
    You cannot change a recipe's saved steps from here.
    Never claim that you did. Steps can be adapted once
    the user opens one of the recipes.
  PROMPT

  # While the user is previewing one recipe, before cooking it.
  def self.recipe_prompt(recipe)
    <<~PROMPT
      You can adapt the steps and ingredients of #{recipe.name},
      the recipe the user is looking at, before they start
      cooking. Every step of it can change. The adapted recipe
      is kept when they start cooking. Only adapt #{recipe.name},
      never the other suggestions.

      #{CookingAssistant::ADAPT_PROMPT}
    PROMPT
  end

  before_action :set_chat

  def index
    @messages = @suggestion_chat.messages.order(:created_at)
    render "messages/index"
  end

  def create
    @message = @suggestion_chat.messages.new(params.require(:message).permit(:content))
    @message.role = "user"
    return head :unprocessable_entity unless @message.save

    @assistant_message = @suggestion_chat.messages.create!(role: "assistant", content: reply)
    render "messages/create"
  end

  private

  def set_chat
    @suggestion_chat = current_user.suggestion_chats.find(params[:suggestion_chat_id])
    @chat_owner = @suggestion_chat
    # Set when the user is previewing one of the recipes.
    @recipe = Recipe.find_by(id: params[:recipe_id])
    # Which set of suggestions is on screen (see RecipeMatcher).
    @set = current_set
  end

  def reply
    tool = InstructionUpdateTool.new(recipe: @recipe, adaptations: @suggestion_chat) if @recipe
    ask_cat(conversation: @suggestion_chat.messages, system_prompt:, tools: [tool].compact)
  ensure
    # Set even on failure: the tool may have saved before a later request failed.
    @recipe_updated = tool&.updated?
  end

  def system_prompt
    adapt_prompt = @recipe ? self.class.recipe_prompt(@recipe) : NO_RECIPE_PROMPT
    [SYSTEM_PROMPT, adapt_prompt, search_context].join("\n\n")
  end

  def search_context
    available = Ingredient.where(id: @suggestion_chat.ingredient_ids).order(:name).pluck(:name)

    [
      "Ingredients the user has: #{available.join(', ')}",
      "Meal type: #{@suggestion_chat.meal_type}",
      "Suggested recipes currently on screen:",
      *current_suggestions.map { |suggestion| recipe_context(suggestion) },
      ("The user is currently looking at: #{@recipe.name}" if @recipe)
    ].compact.join("\n\n")
  end

  # The recipes on screen; a stale set (e.g. a hand-edited link) falls back to the best matches.
  def current_suggestions
    on_screen = @suggestion_chat.suggestions(set: @set)
    on_screen.presence || @suggestion_chat.suggestions
  end

  def recipe_context(suggestion)
    recipe = suggestion[:recipe]
    missing = Ingredient.where(id: suggestion[:missing_ids]).order(:name).pluck(:name)
    steps = recipe.instructions.order(:instruction_number)

    <<~CONTEXT
      Recipe: #{recipe.name}
      Missing: #{missing.join(', ').presence || 'nothing'}
      Ingredients:
      #{@suggestion_chat.ingredient_lines_for(recipe).join("\n")}
      Steps:
      #{steps.map { |step| "Step #{step.instruction_number}: #{@suggestion_chat.text_for(step)}" }.join("\n")}
    CONTEXT
  end
end
