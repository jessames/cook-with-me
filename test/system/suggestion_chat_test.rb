require "application_system_test_case"
require "support/chat_test_helpers"

class SuggestionChatTest < ApplicationSystemTestCase
  include ChatTestHelpers

  setup do
    user = User.create!(email: "cook@example.com", password: "password123")
    @egg = Ingredient.create!(name: "egg", role: "protein")
    milk = Ingredient.create!(name: "milk", role: "dairy")
    create_recipe("Pancakes", [@egg, milk], ["Whisk the batter.", "Fry it."])
    create_recipe("Omelette", [@egg], ["Beat the eggs."])
    login_as user
  end

  test "the cat knows about the suggested recipes before cooking starts" do
    with_fake_llm(reply: "The omelette.") do |llm|
      visit_suggestions
      ask "which is quicker?", expect: "The omelette."

      ["Pancakes", "Omelette", "Whisk the batter.", "Missing: milk", "Ingredients the user has: egg"].each do |text|
        assert_includes llm.system_prompt, text
      end
      assert_not_includes llm.system_prompt, "instruction_update"
      assert_empty llm.tools
    end
  end

  test "the conversation follows to the preview page, which names the recipe being viewed" do
    with_fake_llm(reply: "Noted.") do |llm|
      visit_suggestions
      ask "I am allergic to nuts", expect: "Noted."
      close_chat

      preview "Pancakes"
      open_chat
      assert_text "I am allergic to nuts"
      llm.history.clear
      ask "is this one safe?", expect: "is this one safe?"

      assert_selector "[data-message-role='assistant']", count: 2
      assert_includes llm.system_prompt, "currently looking at: Pancakes"
      assert_includes llm.history, ["user", "I am allergic to nuts"]
    end
  end

  test "the conversation carries into cooking, where steps can be edited" do
    with_fake_llm(reply: "Noted.") do |llm|
      visit_suggestions
      ask "I am allergic to nuts", expect: "Noted."
      close_chat
      start_cooking "Pancakes"

      open_chat
      assert_text "I am allergic to nuts"
      llm.history.clear
      ask "what now?", expect: "what now?"
      assert_selector "[data-message-role='assistant']", count: 2

      assert_includes llm.history, ["user", "I am allergic to nuts"]
      assert_includes llm.system_prompt, "The user's current step is step 1."
      assert_equal [InstructionUpdateTool], llm.tools.map(&:class)
    end
  end

  test "the cat can adapt the previewed recipe's steps and ingredients, which carry into cooking" do
    tool_args = { situation: "No milk", revised_steps: [{ step_number: 1, content: "Whisk the batter with water." }],
                  revised_ingredients: ["1 egg", "1 cup water"] }
    with_fake_llm(reply: "Use water instead.", tool_args:) do |llm|
      visit_suggestions
      preview "Pancakes"
      ask "I have no milk", expect: "Use water instead."
      assert_equal [InstructionUpdateTool], llm.tools.map(&:class)
      assert_includes llm.system_prompt, "You can adapt the steps and ingredients of Pancakes"
      close_chat

      within("#recipe_instructions") { assert_text "Whisk the batter with water." }
      within("#recipe_ingredients") do
        assert_text "1 cup water"
        assert_no_text "milk"
      end
      click_button "Cook With Me"
      # The recipe page already shows the step, so wait for the cooking page before reading the session
      assert_current_path(%r{/cook_sessions/\d+/instructions/})
      assert_text "Whisk the batter with water."
      assert_equal ["1 egg", "1 cup water"], CookSession.last.ingredient_lines_for(CookSession.last.recipe)
    end
  end

  test "favoriting after the cat's edits saves the edited recipe" do
    tool_args = { situation: "No milk", revised_steps: [{ step_number: 1, content: "Whisk the batter with water." }],
                  revised_ingredients: [] }
    with_fake_llm(reply: "Use water instead.", tool_args:) do
      visit_suggestions
      preview "Pancakes"
      ask "I have no milk", expect: "Use water instead."
      close_chat
      assert_text "Adapted for you"

      click_button "Add to Favorites"
      assert_text "Recipe added to favorites!"
      assert_text "Whisk the batter with water."

      visit favorites_path
      click_link "Pancakes"
      assert_text "Adapted for you"
      assert_text "Whisk the batter with water."
      assert_no_text "Whisk the batter."
    end
  end

  test "finishing cooking keeps the edited recipe in recent recipes" do
    tool_args = { situation: "No pan", revised_steps: [{ step_number: 2, content: "Bake it instead." }],
                  revised_ingredients: [] }
    with_fake_llm(reply: "Bake it.", tool_args:) do
      visit_suggestions
      start_cooking "Pancakes"
      ask "I have no pan", expect: "Bake it."
      close_chat
      click_link "Next Step"
      assert_text "Bake it instead."
      click_link "Finish Cooking!"
      assert_text "Recipe added to recent recipes."

      visit recipes_path
      click_link "Pancakes"
      assert_text "Adapted for you"
      assert_text "Bake it instead."
      assert_no_text "Fry it."
    end
  end

  test "step one goes back to the recipe, then the suggestions, keeping the conversation" do
    with_fake_llm(reply: "Noted.") do
      visit_suggestions
      ask "before cooking", expect: "Noted."
      close_chat
      start_cooking "Pancakes"
      open_chat
      ask "during step one", expect: "during step one"
      assert_selector "[data-message-role='assistant']", count: 2
      close_chat

      click_link "Back to Recipe Page"
      assert_selector "h1", text: "Pancakes"
      assert_button "Cook With Me"
      open_chat
      assert_text "during step one"
      close_chat

      click_link "Back to Suggestions"
      assert_selector "h1", text: "What can you cook?"
      assert_text "Omelette"
      open_chat
      assert_text "before cooking"
      assert_text "during step one"
    end
  end

  test "every step offers the way back to the recipe page" do
    visit_suggestions
    start_cooking "Pancakes"
    within(".cooking-topbar") { assert_link "Back to Recipe Page" }
    assert_no_link "Back to Suggestions"

    click_link "Next Step"
    assert_text "Fry it."
    within(".cooking-topbar") { assert_link "Back to Recipe Page" }
  end

  test "browser back shows messages sent on a later page" do
    with_fake_llm(reply: "Noted.") do
      visit_suggestions
      ask "first question", expect: "Noted."
      close_chat
      preview "Pancakes"
      open_chat
      ask "second question", expect: "second question"
      assert_selector "[data-message-role='assistant']", count: 2
      close_chat

      go_back
      assert_selector "h1", text: "What can you cook?"
      open_chat
      assert_text "second question"
    end
  end

  test "finishing cooking clears the conversation" do
    with_fake_llm(reply: "Noted.") do
      visit_suggestions
      ask "remember me", expect: "Noted."
      close_chat
      start_cooking "Omelette"
      click_link "Finish Cooking!"
      assert_text "Recipe added to recent recipes."

      visit_suggestions
      open_chat
      assert_text "What can I help you with?"
      assert_no_text "remember me"
    end
  end

  private

  def create_recipe(name, ingredients, steps)
    recipe = Recipe.create!(name:, image_url: "/icon.png", recommendation_eligible: true, review_needed: false)
    ingredients.each { |ingredient| recipe.measurements.create!(ingredient:, measure_value: "1") }
    steps.each.with_index(1) do |text, number|
      recipe.instructions.create!(instruction_number: number, instruction_content: text)
    end
  end

  def visit_suggestions
    visit results_recipes_path(ingredients: [@egg.id], meal_type: "any")
  end

  def open_chat
    click_button "Ask Cooking Cat"
    assert_selector "#cookChatModal.show .chat-send-button"
  end

  def ask(text, expect:)
    open_chat unless page.has_css?("#cookChatModal.show", wait: 0)
    send_message text
    assert_text expect
  end

  # Waits for the preview page, so the next click doesn't land on the old one
  def preview(name)
    click_link name
    assert_button "Cook With Me"
  end

  def start_cooking(name)
    preview name
    click_button "Cook With Me"
    assert_text "Step 1 of"
  end
end
