require "test_helper"

class CookSessionTest < ActiveSupport::TestCase
  setup do
    recipe = Recipe.create!(name: "Soup")
    @instruction = recipe.instructions.create!(instruction_number: 1, instruction_content: "Boil")
    user = User.create!(email: "cook@example.com", password: "password")
    @cook_session = CookSession.create!(recipe:, user:)
  end

  test "text_for returns the original text when the step is not adapted" do
    assert_equal "Boil", @cook_session.text_for(@instruction)
  end

  test "text_for returns the adapted text" do
    @cook_session.update!(adapted_instructions: { @instruction.id.to_s => "Simmer" })
    assert_equal "Simmer", @cook_session.reload.text_for(@instruction)
  end
end
