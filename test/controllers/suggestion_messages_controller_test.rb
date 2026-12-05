require "test_helper"

class SuggestionMessagesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include Turbo::Broadcastable::TestHelper

  setup do
    @egg, @milk = %w[egg milk].map { |name| Ingredient.create!(name:) }
    @recipe = Recipe.create!(name: "Omelette", image_url: "/icon.png",
                             recommendation_eligible: true, review_needed: false)
    @recipe.measurements.create!(ingredient: @egg)
    @recipe.instructions.create!(instruction_number: 1, instruction_content: "Beat the eggs.")
    (2..4).each do |n|
      extra = Recipe.create!(name: "Egg #{n}", recommendation_eligible: true, review_needed: false)
      extra.measurements.create!(ingredient: @egg)
      (n - 1).times { |i| extra.measurements.create!(ingredient: Ingredient.create!(name: "extra#{n}-#{i}")) }
    end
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
    perform_enqueued_jobs { yield }
  ensure
    RubyLLM.define_singleton_method(:chat, original)
  end

  # Swaps RubyLLM.chat for a fake that records the system prompt it is given.
  def capturing_prompt
    prompt = nil
    fake = Object.new
    fake.define_singleton_method(:add_message) { |**| nil }
    fake.define_singleton_method(:with_tools) { |*| self }
    fake.define_singleton_method(:with_instructions) { |text| prompt = text; self }
    fake.define_singleton_method(:ask) { |*| Struct.new(:content).new("ok") }
    original = RubyLLM.method(:chat)
    RubyLLM.define_singleton_method(:chat) { |*, **| fake }
    perform_enqueued_jobs { yield }
    prompt
  ensure
    RubyLLM.define_singleton_method(:chat, original)
  end

  test "on the second set the cat is told about the recipes on screen" do
    search [@egg]
    prompt = capturing_prompt do
      post suggestion_chat_messages_path(SuggestionChat.last),
           params: { set: 2, message: { content: "which?" } }, as: :turbo_stream
    end
    assert_match "Recipe: Egg 4", prompt
    assert_no_match(/Recipe: Omelette/, prompt)
  end

  test "a stale set still tells the cat about the best matches" do
    search [@egg]
    prompt = capturing_prompt do
      post suggestion_chat_messages_path(SuggestionChat.last),
           params: { set: 99, message: { content: "which?" } }, as: :turbo_stream
    end
    assert_match "Recipe: Omelette", prompt
  end

  test "recipe page drops a junk set from its links" do
    search [@egg]
    get recipe_path(@recipe, ingredients: [@egg.id], meal_type: "any", set: "abc")
    assert_select "a", text: /Back to Suggestions/ do |links|
      assert_no_match(/set=/, links.first["href"])
    end
  end

  test "the chat form keeps the set" do
    search [@egg]
    get suggestion_chat_messages_path(SuggestionChat.last, set: 2)
    assert_select "input[type=hidden][name=set][value='2']"
  end

  test "the chat form keeps the set after a message is sent" do
    search [@egg]
    capturing_prompt do
      post suggestion_chat_messages_path(SuggestionChat.last),
           params: { set: 2, message: { content: "which?" } }, as: :turbo_stream
    end
    assert_select "input[type=hidden][name=set][value='2']"
  end

  test "recipe page links keep the set" do
    search [@egg]
    get recipe_path(@recipe, ingredients: [@egg.id], meal_type: "any", set: 2)
    assert_select "a[href*='set=2']", text: /Back to Suggestions/
    assert_select "form[action*='set=2'] button", text: /Add to Favorites/
    assert_select "turbo-frame#cook_chat_frame[src*='set=2']"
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
    step = @recipe.instructions.order(:instruction_number).first
    assert_select "a[href=?]", recipe_path(@recipe, cook_session_id: cook_session.id, cooking_step: step.id),
                  text: /Back to Recipe Page/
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

  test "the chat header goes back to the suggestions, or to the recipe being previewed" do
    search [@egg]
    chat = SuggestionChat.last

    get suggestion_chat_messages_path(chat)
    assert_select ".chat-header .chat-back-button", text: /Back to suggestions/
    assert_select ".chat-header .chat-context", text: /suggested recipes/

    get suggestion_chat_messages_path(chat, recipe_id: @recipe.id)
    assert_select ".chat-header .chat-back-button", text: /Back to recipe/
    assert_select ".chat-header .chat-context", text: /Omelette/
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
    assert_match(/couldn't answer/, Message.where(role: "assistant").last.content)
  end

  test "the reply is saved and streamed in after the request returns" do
    search [@egg]
    chat = SuggestionChat.last
    broadcasts = capture_turbo_stream_broadcasts([chat, :chat]) do
      capturing_prompt do
        post suggestion_chat_messages_path(chat), params: { message: { content: "hi" } }, as: :turbo_stream
      end
    end
    assert_select "turbo-stream[action=append][target=messages] template", text: /hi/
    assert_select "turbo-stream template", text: /\bok\b/, count: 0

    assert_equal "ok", chat.messages.where(role: "assistant").last.content
    reply = broadcasts.find { |stream| stream["action"] == "append" && stream["target"] == "messages" }
    assert_includes reply.at_css("template").inner_html, "ok"
  end

  test "a message needs a conversation or a cooking session" do
    message = Message.new(role: "user", content: "hi")
    assert_not message.valid?
  end
end
