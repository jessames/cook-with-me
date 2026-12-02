require "test_helper"

class WorkSessionsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(email: "cook@example.com", password: "password")
    @recipe = Recipe.create!(name: "Soup", cooked: false)
    @step = @recipe.instructions.create!(instruction_number: 1, instruction_content: "Chop it")
    @cook_session = @user.cook_sessions.create!(recipe: @recipe)
    sign_in @user
  end

  test "navbar adds no extra buttons" do
    get cook_session_instruction_path(@cook_session, @step)

    assert_select "nav form", false
    assert_select "nav a[title='Continue where you left off']", false
  end

  test "Home takes the user back to the cooking step they were on" do
    get cook_session_instruction_path(@cook_session, @step)
    get favorites_path

    assert_select "nav a[title='Home'][href=?]", cook_session_instruction_path(@cook_session, @step)
  end

  test "Home takes the user back to their suggestions" do
    get results_recipes_path(ingredients: ["1"], meal_type: "any")
    get favorites_path

    assert_select "nav a[title='Home'][href=?]", results_recipes_path(ingredients: ["1"], meal_type: "any")
  end

  test "Home goes to the ingredient picker when nothing is in progress" do
    get favorites_path

    assert_select "nav a[title='Home'][href=?]", root_path
  end

  test "going back to the ingredient picker makes it the last thing they did" do
    get results_recipes_path(ingredients: ["1"], meal_type: "any")
    assert_select "a[href=?]", root_path, text: "Back to Ingredients"

    get root_path
    get favorites_path

    assert_select "nav a[title='Home'][href=?]", root_path
  end

  test "Home is highlighted for suggestions, their recipes and cooking steps" do
    get results_recipes_path(ingredients: ["1"], meal_type: "any")
    assert_select "nav a.active[title='Home']"
    assert_select "nav a.active[title='Recent Recipes']", false

    get recipe_path(@recipe, ingredients: ["1"], meal_type: "any")
    assert_select "nav a.active[title='Home']"

    get cook_session_instruction_path(@cook_session, @step)
    assert_select "nav a.active[title='Home']"
  end

  test "Recent Recipes is highlighted for a recipe opened without a search" do
    get recipe_path(@recipe)

    assert_select "nav a.active[title='Recent Recipes']"
    assert_select "nav a.active[title='Home']", false
  end

  test "the recipe page keeps Cook With Me beside the chat button in the sticky bar" do
    chat = @user.suggestion_chats.create!(ingredient_key: "1", meal_type: "any")
    get recipe_path(@recipe, ingredients: ["1"], meal_type: "any")

    assert_select ".cooking-chat-bottom .cooking-chat-actions" do
      assert_select "form button", text: "Cook With Me"
      assert_select "button.cooking-chat-button"
    end
    assert chat
  end

  test "the cooking page has an end session button" do
    get cook_session_instruction_path(@cook_session, @step)

    assert_select "form[action=?] button", work_session_path, text: "End Session"
  end

  test "ending the session discards it without marking the recipe cooked" do
    chat = @user.suggestion_chats.create!(ingredient_key: "1", meal_type: "any")
    @cook_session.update!(suggestion_chat: chat)
    get cook_session_instruction_path(@cook_session, @step)

    delete work_session_path

    assert_redirected_to root_path(fresh: 1)
    assert_empty @user.cook_sessions.reload
    assert_empty @user.suggestion_chats.reload
    assert_not @recipe.reload.cooked

    get favorites_path
    assert_select "nav a[title='Home'][href=?]", root_path
  end

  test "ending the session leaves other users' work alone" do
    other = User.create!(email: "other@example.com", password: "password")
    other_session = other.cook_sessions.create!(recipe: @recipe)

    delete work_session_path

    assert CookSession.exists?(other_session.id)
  end

  test "finishing a recipe forgets the saved page" do
    get cook_session_instruction_path(@cook_session, @step)

    delete cook_session_path(@cook_session)

    get favorites_path
    assert_select "nav a[title='Home'][href=?]", root_path
  end

  test "finishing a recipe makes the next home page clear the saved picks" do
    delete cook_session_path(@cook_session)

    get root_path
    assert_select "[data-ingredient-search-reset-value='true']"

    get root_path
    assert_select "[data-ingredient-search-reset-value='false']"
  end

  test "the home page asks the browser to clear saved picks after starting over" do
    get root_path(fresh: 1)

    assert_select "[data-ingredient-search-reset-value='true']"
  end
end
