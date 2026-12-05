require "test_helper"

class RecipesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    sign_in User.create!(email: "cook@example.com", password: "password")
    @chicken = Ingredient.create!(name: "chicken", role: "protein")
    7.times do |i|
      recipe = Recipe.create!(name: "R#{i + 1}", meal_types: %w[dinner], recommendation_eligible: true)
      recipe.measurements.create!(ingredient: @chicken)
      i.times { |j| recipe.measurements.create!(ingredient: Ingredient.create!(name: "extra#{i}-#{j}", role: "produce")) }
    end
  end

  def results(set: nil)
    get results_recipes_path(ingredients: [@chicken.id], meal_type: "dinner", set:)
  end

  test "first set links to the second" do
    results
    assert_select "a[href*='set=2']", text: /Show me other recipes/
    assert_select "a", text: /Start again/, count: 0
  end

  test "last set shows the end message and a way back to the best matches" do
    results(set: 3)
    assert_select "a", text: /Show me other recipes/, count: 0
    assert_select "p", text: "That's all the recipes for these ingredients. Try adding a few more."
    assert_select "a:not([href*='set='])", text: /Start again from the best matches/
  end

  test "recipe cards keep the current set" do
    results(set: 2)
    assert_select ".recipe-card-grid .recipe-card .recipe-card__title a.stretched-link[href*='set=2']", count: 3
  end

  test "a set past the end goes back to the first set" do
    results(set: 9)
    assert_redirected_to results_recipes_path(ingredients: [@chicken.id], meal_type: "dinner")
  end

  test "a huge set goes back to the first set" do
    results(set: "99999999999999999999")
    assert_redirected_to results_recipes_path(ingredients: [@chicken.id], meal_type: "dinner")
  end

  test "a junk set is the first set" do
    results(set: "abc")
    assert_response :success
    assert_select "a[href*='set=2']", text: /Show me other recipes/
  end

  test "exactly three matches shows only the end message" do
    Recipe.where(name: %w[R4 R5 R6 R7]).update_all(recommendation_eligible: false)
    results
    assert_select "a", text: /Show me other recipes|Start again/, count: 0
    assert_select "p", text: /That's all the recipes/
  end

  test "a recipe opened from favorites links back to favorites" do
    get recipe_path(Recipe.first, from: "favorite")
    assert_select "a[href=?]", favorites_path, text: "Back to Favorites"
  end

  test "a recipe opened from recents, or from nowhere known, links back to recent recipes" do
    [{ from: "cooked" }, {}, { from: "junk" }].each do |extra|
      get recipe_path(Recipe.first, **extra)
      assert_select "a[href=?]", recipes_path, text: "Back to Recent Recipes"
    end
  end

  test "a recipe opened from a search still links back to the suggestions" do
    get recipe_path(Recipe.first, ingredients: [@chicken.id], meal_type: "dinner", from: "favorite")
    assert_select "a", text: "Back to Suggestions"
    assert_select "a", text: "Back to Favorites", count: 0
  end

  test "recent recipe cards say they came from recents" do
    Recipe.first.update!(image_url: "recipe-placeholder.svg")
    User.last.cooked_recipes.create!(recipe: Recipe.first)
    get recipes_path
    assert_select ".recipe-row a.stretched-link[href*='from=cooked']"
  end

  test "suggested recipe cards show Cooked only for cooked recipes, with no heart" do
    Recipe.find_by!(name: "R1").update!(cooked: true)
    results
    assert_select ".recipe-card", count: 3
    assert_select ".recipe-card .recipe-status--cooked", count: 1
    assert_select ".recipe-card .favorite-heart-button", count: 0
  end

  test "recent recipe rows show Cooked, the adapted pill when adapted, and a heart" do
    user = User.last
    plain = Recipe.find_by!(name: "R1")
    adapted = Recipe.find_by!(name: "R2")
    user.cooked_recipes.create!(recipe: plain)
    user.cooked_recipes.create!(recipe: adapted, adapted_ingredients: { adapted.id.to_s => ["1 chicken"] })
    get recipes_path
    assert_select ".recipe-row", count: 2
    assert_select ".recipe-row .recipe-status--cooked", count: 2
    assert_select ".recipe-row .recipe-adapted-badge--compact", count: 1
    assert_select ".recipe-row__heart button[aria-label='Add R2 to Favorites']"
  end
end
