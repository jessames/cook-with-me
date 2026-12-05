require "test_helper"

class IngredientImageFixesTest < ActiveSupport::TestCase
  BASE = "https://www.themealdb.com/images/ingredients/".freeze

  test "points the listed ingredients at the hyphenated photo names" do
    milk = Ingredient.create!(name: "semi-skimmed milk", image_url: "#{BASE}Semi%20Skimmed%20Milk.png")
    eggs = Ingredient.create!(name: "free-range eggs, beaten")

    assert_equal 2, IngredientImageFixes.sync!
    assert_equal "#{BASE}Semi-skimmed%20Milk.png", milk.reload.image_url
    assert_equal "#{BASE}Free-range%20Eggs%2C%20Beaten.png", eggs.reload.image_url
  end

  test "leaves other ingredients alone and is safe to run twice" do
    other = Ingredient.create!(name: "coconut oil", image_url: "#{BASE}Coconut%20Oil.png")
    Ingredient.create!(name: "sun-dried tomatoes")
    IngredientImageFixes.sync!

    assert_equal 0, IngredientImageFixes.sync!
    assert_equal "#{BASE}Coconut%20Oil.png", other.reload.image_url
  end
end
