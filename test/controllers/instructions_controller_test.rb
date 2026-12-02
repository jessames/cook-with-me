require "test_helper"

class InstructionsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    sign_in User.create!(email: "cook@example.com", password: "password")
    @recipe = Recipe.create!(name: "Omelette")
    @first = @recipe.instructions.create!(instruction_number: 1, instruction_content: "Whisk the eggs.")
    @second = @recipe.instructions.create!(instruction_number: 2, instruction_content: "Cook them.")
  end

  test "the favorites origin lasts through cooking and back to the recipe page" do
    post recipe_cook_sessions_path(@recipe, from: "favorites")
    assert_includes response.location, "from=favorites"
    follow_redirect!
    assert_select "a[href*='from=favorites']", text: "Next Step →"

    get cook_session_instruction_path(CookSession.last, @second, from: "favorites")
    assert_select "a[href*='from=favorites']", text: "← Previous Step"

    get cook_session_instruction_path(CookSession.last, @first, from: "favorites")
    assert_select "a[href*='from=favorites']", text: "← Back to Recipe Page"
  end
end
