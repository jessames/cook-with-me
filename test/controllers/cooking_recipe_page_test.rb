require "test_helper"

class CookingRecipePageTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @recipe = Recipe.create!(name: "Toast")
    @recipe.measurements.create!(ingredient: Ingredient.create!(name: "butter"), measure_value: "1")
    @first, @second = ["Melt the butter.", "Fry it."].each.with_index(1).map do |text, number|
      @recipe.instructions.create!(instruction_number: number, instruction_content: text)
    end
    @user = User.create!(email: "cook@example.com", password: "password")
    @session = CookSession.create!(recipe: @recipe, user: @user,
                                   adapted_instructions: { @first.id.to_s => "Heat the oil." },
                                   adapted_ingredients: { @recipe.id.to_s => ["2 tbsp oil"] })
    sign_in @user
  end

  def cooking
    { cook_session_id: @session.id, cooking_step: @second.id }
  end

  def assert_original_recipe
    assert_select "#recipe_ingredients", text: /butter/
    assert_select "#recipe_instructions", text: /Melt the butter/
    assert_select "#recipe_instructions", text: /Heat the oil/, count: 0
  end

  test "the recipe page opened from cooking shows the session's version" do
    get recipe_path(@recipe, cooking)

    assert_select "#recipe_ingredients", text: /2 tbsp oil/
    assert_select "#recipe_instructions", text: /Heat the oil/
  end

  test "the back button on the cooking page carries the session" do
    get cook_session_instruction_path(@session, @second)

    assert_select "a.recipe-back-button[href=?]", recipe_path(@recipe, cooking)
  end

  test "chat on that page belongs to the cook session" do
    get recipe_path(@recipe, cooking)

    assert_select "turbo-frame#cook_chat_frame[src=?]",
                  cook_session_messages_path(@session, instruction_id: @second.id, page: "recipe")
  end

  test "that chat's back button returns to the recipe" do
    get cook_session_messages_path(@session, instruction_id: @second.id, page: "recipe")

    assert_select ".chat-header .chat-back-button", text: /Back to recipe/
    assert_select ".chat-header .chat-context", text: /Toast/
  end

  test "favoriting there saves the session's version and returns to it" do
    post recipe_favorites_path(@recipe, cooking)

    assert_equal ["2 tbsp oil"], @user.favorites.find_by!(recipe: @recipe).adapted_ingredients[@recipe.id.to_s]
    assert_redirected_to recipe_path(@recipe, cooking)
  end

  test "cooking again from there keeps the changes" do
    get recipe_path(@recipe, cooking)
    assert_select "form[action=?]", recipe_cook_sessions_path(@recipe, cooking)

    post recipe_cook_sessions_path(@recipe, cooking)

    assert_equal @session.adapted_ingredients, CookSession.order(:id).last.adapted_ingredients
  end

  test "another user's session is ignored" do
    @session.update!(user: User.create!(email: "other@example.com", password: "password"))

    get recipe_path(@recipe, cooking)

    assert_original_recipe
  end

  test "another recipe's session is ignored" do
    @session.update!(recipe: Recipe.create!(name: "Soup"))

    get recipe_path(@recipe, cooking)

    assert_original_recipe
  end

  test "a recipe with no steps still shows when opened mid-cook" do
    @recipe.instructions.destroy_all

    get recipe_path(@recipe, cook_session_id: @session.id)

    assert_response :success
  end

  test "a chat change refreshes the recipe lists" do
    chat = Object.new
    def chat.add_message(**) = self
    def chat.with_instructions(*) = self

    def chat.with_tools(tool)
      @tool = tool
      self
    end

    def chat.ask(*)
      @tool.call(situation: "No oil", revised_steps: [{ "step_number" => 2, "content" => "Bake it." }],
                 revised_ingredients: ["3 tbsp ghee"])
      RubyLLM::Message.new(role: :assistant, content: "Done")
    end

    original = RubyLLM.method(:chat)
    RubyLLM.define_singleton_method(:chat) { |*, **| chat }
    broadcasts = capture_turbo_stream_broadcasts([@session, :chat]) do
      perform_enqueued_jobs do
        post cook_session_messages_path(@session),
             params: { message: { content: "No oil", instruction_id: @second.id } }, as: :turbo_stream
      end
    end
    replaced = broadcasts.select { |stream| stream["action"] == "replace" }
                         .to_h { |stream| [stream["target"], stream.at_css("template").inner_html] }

    assert_includes replaced["recipe_ingredients"], "3 tbsp ghee"
    assert_includes replaced["recipe_instructions"], "Bake it"
  ensure
    RubyLLM.define_singleton_method(:chat, original) if original
  end
end
