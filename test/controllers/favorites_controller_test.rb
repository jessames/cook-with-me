require "test_helper"

class FavoritesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(email: "cook@example.com", password: "password")
    sign_in @user
    @egg = Ingredient.create!(name: "egg")
    @recipe = Recipe.create!(name: "Omelette")
  end

  test "adding a favourite returns to the recipe on the same suggestion set" do
    post recipe_favorites_path(@recipe, ingredients: [@egg.id], meal_type: "any", set: 2)
    assert_includes response.location, "set=2"
  end

  test "a junk set is not carried into the redirect" do
    post recipe_favorites_path(@recipe, ingredients: [@egg.id], meal_type: "any", set: "abc")
    assert_not_includes response.location, "set="
  end

  test "removing a favourite returns to the recipe on the same suggestion set" do
    favorite = @user.favorites.create!(recipe: @recipe)
    delete favorite_path(favorite, ingredients: [@egg.id], meal_type: "any", set: 2)
    assert_includes response.location, "set=2"
  end

  test "toggling a favourite keeps the favorites origin" do
    post recipe_favorites_path(@recipe, from: "favorite")
    assert_includes response.location, "from=favorite"

    delete favorite_path(@user.favorites.last, from: "favorite")
    assert_includes response.location, "from=favorite"
  end

  test "the heart on a recent recipe card favorites in place" do
    post recipe_favorites_path(@recipe, from: "cooked", card: 1), as: :turbo_stream

    assert_response :success
    assert @user.favorites.exists?(recipe: @recipe)
    assert_includes response.body, %(action="replace" target="favorite_heart_recipe_#{@recipe.id}")
    assert_includes response.body, "Remove Omelette from Favorites"
  end

  test "unfavoriting a recent recipe card turns its heart back to an outline" do
    favorite = @user.favorites.create!(recipe: @recipe)
    delete favorite_path(favorite, from: "cooked", card: 1), as: :turbo_stream

    assert_response :success
    assert_not @user.favorites.exists?(recipe: @recipe)
    assert_includes response.body, "Add Omelette to Favorites"
  end

  test "unfavoriting on My Favorites removes the card and shows the empty message" do
    favorite = @user.favorites.create!(recipe: @recipe)
    delete favorite_path(favorite, from: "favorite", card: 1), as: :turbo_stream

    assert_includes response.body, %(action="remove" target="favorite_#{favorite.id}")
    assert_includes response.body, "Removed from Favorites."
    assert_includes response.body, "You haven't saved any favorite recipes yet."
  end

  test "the recipe page button still redirects even when Turbo asks for a stream" do
    post recipe_favorites_path(@recipe), as: :turbo_stream
    assert_redirected_to recipe_path(@recipe)
  end

  test "recent recipes and favorites show a heart on each card" do
    @user.cooked_recipes.create!(recipe: @recipe)
    get recipes_path
    assert_select "#favorite_heart_recipe_#{@recipe.id} button[aria-label='Add Omelette to Favorites']"

    @user.favorites.create!(recipe: @recipe)
    get favorites_path
    assert_select "#favorite_heart_recipe_#{@recipe.id} button[aria-label='Remove Omelette from Favorites']"
  end

  test "favorite cards share the recipe card and badge only adapted favorites" do
    other = Recipe.create!(name: "Pancakes")
    favorite = @user.favorites.create!(recipe: @recipe)
    @user.favorites.create!(recipe: other, adapted_ingredients: { other.id.to_s => ["2 eggs"] })
    get favorites_path
    assert_select ".recipe-card-grid .recipe-card", count: 2
    assert_select ".recipe-card#favorite_#{favorite.id} a.stretched-link[href*='from=favorite']", text: "Omelette"
    assert_select ".recipe-card .recipe-adapted-badge--compact", count: 1
    assert_select ".recipe-card__photo button[aria-label='Remove Pancakes from Favorites']"
  end

  test "a junk origin is not carried into the redirect" do
    post recipe_favorites_path(@recipe, from: "evil")
    assert_not_includes response.location, "from="
  end
end
