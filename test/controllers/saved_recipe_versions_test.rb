require "test_helper"

# Favorites and Recent Recipes keep the version Cooking Cat adapted for the user.
class SavedRecipeVersionsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @egg = Ingredient.create!(name: "egg")
    @recipe = Recipe.create!(name: "Omelette")
    @recipe.measurements.create!(ingredient: @egg, measure_value: "2")
    @first = @recipe.instructions.create!(instruction_number: 1, instruction_content: "Beat the eggs.")
    @recipe.instructions.create!(instruction_number: 2, instruction_content: "Fry them.")
    @user = User.create!(email: "cook@example.com", password: "password")
    sign_in @user
  end

  def edited
    { adapted_instructions: { @first.id.to_s => "Whisk the eggs with water." },
      adapted_ingredients: { @recipe.id.to_s => ["2 eggs", "1 tbsp water"] } }
  end

  def search_chat
    @user.suggestion_chats.create!(ingredient_key: @egg.id.to_s, meal_type: "any", **edited)
  end

  def assert_shows_edited_version
    assert_response :success
    assert_select "#recipe_instructions li", text: "Whisk the eggs with water."
    assert_select "#recipe_ingredients li", text: "1 tbsp water"
    assert_select ".recipe-adapted-badge", count: 1
  end

  test "favoriting from the recipe page keeps the cat's edits" do
    search_chat
    post recipe_favorites_path(@recipe, ingredients: [@egg.id], meal_type: "any")

    favorite = @user.favorites.find_by!(recipe: @recipe)
    assert_equal edited.stringify_keys, favorite.attributes.slice("adapted_instructions", "adapted_ingredients")
  end

  test "an edited favorite opens with its edits" do
    @user.favorites.create!(recipe: @recipe, **edited)
    get favorites_path
    assert_select ".recipe-adapted-badge", count: 1

    get recipe_path(@recipe, from: "favorite")
    assert_shows_edited_version
  end

  test "a recipe without edits shows the original and no badge" do
    @user.cooked_recipes.create!(recipe: @recipe)
    get recipe_path(@recipe, from: "cooked")
    assert_select "#recipe_instructions li", text: "Beat the eggs."
    assert_select "#recipe_ingredients li", text: "2 egg"
    assert_select ".recipe-adapted-badge", count: 0
  end

  test "another user's favorite edits are not shown" do
    other = User.create!(email: "other@example.com", password: "password")
    other.favorites.create!(recipe: @recipe, **edited)
    get recipe_path(@recipe, from: "favorite")
    assert_select "#recipe_instructions li", text: "Beat the eggs."
  end

  test "finishing cooking saves the edited version to this user's recent recipes" do
    cook_session = @user.cook_sessions.create!(recipe: @recipe, **edited)
    delete cook_session_path(cook_session)

    cooked = @user.cooked_recipes.find_by!(recipe: @recipe)
    assert_equal edited.stringify_keys, cooked.attributes.slice("adapted_instructions", "adapted_ingredients")

    assert_redirected_to finished_recipe_path(@recipe)
    follow_redirect!
    assert_select "h1", text: /You have finished cooking/
    assert_select ".alert[data-controller=auto-dismiss]", text: /Recipe added to recent recipes/
    assert_select "button", text: /Add to Favorites/
    assert_select "textarea", count: 0

    # Favoriting from the finished page comes back to it, heart filled, note prompted
    post recipe_favorites_path(@recipe, from: "cooked", back: "finished")
    assert_redirected_to finished_recipe_path(@recipe, add_note: 1)
    follow_redirect!
    assert_select "button", text: /Remove from Favorites/
    assert_select "textarea[name=?]", "favorite[note]"
    favorite = @user.favorites.find_by!(recipe: @recipe)
    assert_equal edited.stringify_keys, favorite.attributes.slice("adapted_instructions", "adapted_ingredients")

    # Saving the note returns to the finished page without the prompt
    patch favorite_path(favorite), params: { favorite: { note: " More garlic " } }
    assert_redirected_to finished_recipe_path(@recipe)
    follow_redirect!
    assert_select "textarea", count: 0
    assert_equal "More garlic", favorite.reload.note

    # The note card sits after Instructions on the recipe page opened from favorites only
    get recipe_path(@recipe, from: "favorite")
    assert_select ".recipe-details-card h2", text: "My Notes"
    assert_select ".recipe-details-card:last-of-type .recipe-favorite-note", text: "More garlic"
    get recipe_path(@recipe, from: "cooked")
    assert_select ".recipe-favorite-note", count: 0

    get recipes_path
    assert_select "a[href=?]", recipe_path(@recipe, from: "cooked")
    get recipe_path(@recipe, from: "cooked")
    assert_shows_edited_version

    sign_in User.create!(email: "other@example.com", password: "password")
    get recipes_path
    assert_select "a[href=?]", recipe_path(@recipe, from: "cooked"), count: 0
    get finished_recipe_path(@recipe)
    assert_response :not_found
  end

  test "favorite notes: blank is nil, too long is rejected, others' favorites are off limits" do
    favorite = @user.favorites.create!(recipe: @recipe, note: "Halve the salt")

    patch favorite_path(favorite), params: { favorite: { note: "x" * 501 } }
    assert_redirected_to finished_recipe_path(@recipe, add_note: 1)
    assert_equal "Halve the salt", favorite.reload.note

    patch favorite_path(favorite), params: { favorite: { note: "   " } }
    assert_nil favorite.reload.note

    other = User.create!(email: "other@example.com", password: "password")
    patch favorite_path(other.favorites.create!(recipe: @recipe)), params: { favorite: { note: "Mine" } }
    assert_response :not_found
  end

  test "finishing a recipe that was already a favorite doesn't prompt for a note" do
    @user.favorites.create!(recipe: @recipe)
    delete cook_session_path(@user.cook_sessions.create!(recipe: @recipe))
    follow_redirect!
    assert_select "button", text: /Remove from Favorites/
    assert_select "textarea", count: 0
  end

  test "a favorite can be removed from the finished page" do
    @user.cooked_recipes.create!(recipe: @recipe)
    favorite = @user.favorites.create!(recipe: @recipe)
    get finished_recipe_path(@recipe)
    assert_select "form[action=?] button", favorite_path(favorite, from: "cooked", back: "finished"),
                  text: /Remove from Favorites/

    delete favorite_path(favorite, from: "cooked", back: "finished")
    assert_not @user.favorites.exists?(recipe: @recipe)
    assert_redirected_to finished_recipe_path(@recipe)
    follow_redirect!
    assert_select "button", text: /Add to Favorites/
    assert_select "textarea", count: 0
  end

  test "cooking a recipe again keeps a single recent entry with the latest version" do
    2.times do |n|
      steps = { @first.id.to_s => "Version #{n}" }
      delete cook_session_path(@user.cook_sessions.create!(recipe: @recipe, adapted_instructions: steps))
    end
    assert_equal [{ @first.id.to_s => "Version 1" }], @user.cooked_recipes.pluck(:adapted_instructions)
  end

  test "cooking a saved favorite starts with its edits" do
    @user.favorites.create!(recipe: @recipe, **edited)
    post recipe_cook_sessions_path(@recipe, from: "favorite")

    assert_equal "Whisk the eggs with water.", CookSession.last.text_for(@first)
    assert_equal ["2 eggs", "1 tbsp water"], CookSession.last.ingredient_lines_for(@recipe)
  end
end
