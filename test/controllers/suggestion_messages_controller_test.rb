require "test_helper"

class SuggestionMessagesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @egg, @milk = %w[egg milk].map { |name| Ingredient.create!(name:) }
    @recipe = Recipe.create!(name: "Omelette", image_url: "/icon.png",
                             recommendation_eligible: true, review_needed: false)
    @recipe.measurements.create!(ingredient: @egg)
    @recipe.instructions.create!(instruction_number: 1, instruction_content: "Beat the eggs.")
    @user = User.create!(email: "cook@example.com", password: "password")
    sign_in @user
  end

  def search(ingredients, meal_type: "any")
    get results_recipes_path(ingredients: ingredients.map(&:id), meal_type:)
    assert_response :success
  end

  def with_failing_llm
    original = RubyLLM.method(:chat)
    RubyLLM.define_singleton_method(:chat) { |*, **| raise RubyLLM::Error }
    yield
  ensure
    RubyLLM.define_singleton_method(:chat, original)
  end

  test "the same search reuses its conversation and a different one starts another" do
    search [@egg, @milk]
    search [@milk, @egg]
    assert_equal 1, SuggestionChat.count

    search [@egg]
    search [@egg], meal_type: "dinner"
    search [@egg]
    assert_equal 2, SuggestionChat.where(meal_type: "any").count
  end

  test "a search with no results has no chat button" do
    search [@milk]
    assert_select "button", text: /Ask Cooking Cat/, count: 0
    assert_equal 0, SuggestionChat.count
  end

  test "a recipe opened outside suggestions has no chat button" do
    get recipe_path(@recipe)
    assert_select "button", text: /Ask Cooking Cat/, count: 0
  end

  test "cooking started outside suggestions has no chat link and goes back to the plain recipe page" do
    post recipe_cook_sessions_path(@recipe)
    cook_session = CookSession.last
    assert_nil cook_session.suggestion_chat

    follow_redirect!
    assert_select "a[href=?]", recipe_path(@recipe), text: /Back to Recipe Page/
  end

  test "another user's conversation is not accessible" do
    other = User.create!(email: "other@example.com", password: "password")
    chat = other.suggestion_chats.create!(ingredient_key: @egg.id.to_s, meal_type: "any")

    get suggestion_chat_messages_path(chat)
    assert_response :not_found
    sign_in @user # the test sign-in is lost when the first request raises
    post suggestion_chat_messages_path(chat), params: { message: { content: "hi" } }, as: :turbo_stream
    assert_response :not_found
    assert_equal 0, Message.count
  end

  test "a blank message is rejected without calling the cat" do
    search [@egg]
    post suggestion_chat_messages_path(SuggestionChat.last), params: { message: { content: " " } }, as: :turbo_stream
    assert_response :unprocessable_entity
    assert_equal 0, Message.count
  end

  test "an AI failure replies with an apology" do
    search [@egg]
    with_failing_llm do
      post suggestion_chat_messages_path(SuggestionChat.last), params: { message: { content: "hi" } }, as: :turbo_stream
    end
    assert_response :success
    assert_match(/couldn't answer/, Message.last.content)
  end

  test "a message needs a conversation or a cooking session" do
    message = Message.new(role: "user", content: "hi")
    assert_not message.valid?
  end
end
