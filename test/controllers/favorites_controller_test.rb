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
    post recipe_favorites_path(@recipe, from: "favorites")
    assert_includes response.location, "from=favorites"

    delete favorite_path(@user.favorites.last, from: "favorites")
    assert_includes response.location, "from=favorites"
  end

  test "a junk origin is not carried into the redirect" do
    post recipe_favorites_path(@recipe, from: "evil")
    assert_not_includes response.location, "from="
  end
end
